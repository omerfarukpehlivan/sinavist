import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/features/exams/data/mock_difficulty_cap.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/exams/data/models/mock_exam_blueprint.dart';
import 'package:sinavist/features/games/data/models/concept_match_set.dart';
import 'package:sinavist/features/games/data/models/true_false_item.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/lessons/data/pool_test_counts.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestFilterBuilder, PostgrestList;

/// Kapasite sınırlı (Bounded LRU) ve süre sınırlı (TTL) bellek içi önbellek.
///
/// Dart'taki standart `Map` (`LinkedHashMap`) ekleme sırasını koruduğu için
/// okuma isabetlerinde anahtarı sona taşıyarak (MRU) ve taşma durumunda ilk
/// anahtarı atarak (LRU) ekstra paket gerektirmeden O(1) tahliye sağlar.
class _LruTtlCache<K, V> {
  final int maxEntries;
  final Duration ttl;
  final Map<K, (DateTime, V)> _entries = {};

  _LruTtlCache({required this.maxEntries, required this.ttl});

  int get length => _entries.length;

  V? get(K key) {
    final entry = _entries[key];
    if (entry == null) return null;

    if (DateTime.now().difference(entry.$1) >= ttl) {
      _entries.remove(key);
      return null;
    }

    // LRU güncellemesi: erişilen anahtarı en güncel konuma (sona) taşı.
    _entries.remove(key);
    _entries[key] = entry;
    return entry.$2;
  }

  void put(K key, V value) {
    _entries.remove(key);
    while (_entries.length >= maxEntries && _entries.isNotEmpty) {
      _entries.remove(_entries.keys.first);
    }
    _entries[key] = (DateTime.now(), value);
  }

  void clear() => _entries.clear();
}

/// `lessonTopicTestCountsProvider` önbellek anahtarı.
///
/// Aynı ders adının (ör. `'Tarih'`) farklı KPSS sınav kapsamlarında
/// birbirinin test sayısını ezmesini önleyen immutable değer nesnesidir.
@immutable
class TopicCountQueryKey {
  final String scopeKey;
  final String lessonName;

  const TopicCountQueryKey({required this.scopeKey, required this.lessonName});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TopicCountQueryKey &&
        other.scopeKey == scopeKey &&
        other.lessonName == lessonName;
  }

  @override
  int get hashCode => Object.hash(scopeKey, lessonName);

  @override
  String toString() =>
      'TopicCountQueryKey(scopeKey: $scopeKey, lessonName: $lessonName)';
}

/// Soru verilerini yerel JSON dosyasından veya Supabase bulut veritabanından (`public.questions`)
/// okuyan veri erişim katmanı.
///
/// Web/Angular Karşılığı: `QuestionService` / Repository.
/// UI bileşenleri verinin nereden geldiğini (Supabase veya JSON) bilmez; sadece bu katmanı çağırır.
class QuestionRepository {
  final String assetPath;

  /// Testlerde veya özel paket yüklemelerinde `rootBundle` yerine geçirilebilen asset okuyucu.
  final Future<String> Function(String path)? assetLoader;

  /// `FLUTTER_TEST` ortamında sahte/kısa zamanlı widget testlerinde Isolate başlatma
  /// gecikmesini önlerken birim testlerde `compute()` yolunu zorlamak için kullanılır.
  final bool forceIsolateParsing;

  /// Bellek içi (In-Memory) bounded LRU + TTL önbellek deposu (`TASK-129`).
  /// Maksimum 24 kapsam/ders dilimi ve 2 saat TTL ile bellek şişmesini ve egress'i sınırlar.
  static const int maxQuestionCacheEntries = 24;
  static const int isolateParseThresholdBytes = 50 * 1024;
  static const int idBatchLimit = 50;

  static const Duration cacheTtl = Duration(hours: 2);

  static const Set<String> _sharedBGroupGkLessonNames = {
    'Tarih',
    'Coğrafya',
    'Vatandaşlık',
    'Güncel Bilgiler',
  };

  @visibleForTesting
  static const String questionColumns =
      'id, lesson, topic, prompt_text, explanation, distractor_trap, '
      'difficulty, image_url, figure_svg, interaction_data, order_index, '
      'exam_scopes, sub_branch, education_level, disability_variant, '
      'source_variant';
  @visibleForTesting
  static const String poolCountColumns =
      'id, lesson, topic, exam_scopes, sub_branch, education_level, '
      'disability_variant, source_variant';
  @visibleForTesting
  static const String trueFalseColumns =
      'id, lesson, topic, prompt_text, interaction_data, explanation, '
      'exam_scopes';
  @visibleForTesting
  static const String matchingColumns =
      'id, lesson, topic, prompt_text, interaction_data, exam_scopes';

  static final _LruTtlCache<String, List<Question>> _cachedQuestions =
      _LruTtlCache<String, List<Question>>(
        maxEntries: maxQuestionCacheEntries,
        ttl: cacheTtl,
      );
  static final Map<String, Future<List<Question>>> _inFlightQuestionFetches =
      {};
  static final _LruTtlCache<String, List<Question>> _cachedAssetPools =
      _LruTtlCache<String, List<Question>>(maxEntries: 6, ttl: cacheTtl);
  static final Map<String, (DateTime, List<TrueFalseItem>)> _cachedTrueFalse =
      {};
  static final Map<String, (DateTime, List<ConceptMatchSet>)>
  _cachedConceptMatchSets = {};

  const QuestionRepository({
    this.assetPath = 'assets/data/questions/sample_questions.json',
    this.assetLoader,
    this.forceIsolateParsing = false,
  });

  /// Sınav kapsamı için modüler yerel JSON dosya yolunu döner.
  static String scopedAssetPathFor(ExamSelection selection) =>
      'assets/data/scopes/${selection.curriculumNamespace}.json';

  /// JSON metnini saf [Question] listesine dönüştüren top-level/static Isolate fonksiyonu.
  static List<Question> parseQuestionsJsonSync(String jsonString) {
    final dynamic decoded = jsonDecode(jsonString);
    if (decoded is! List) {
      throw const FormatException('Beklenen JSON formatı dizi (Array) olmalı.');
    }
    return decoded
        .map((item) => Question.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<String> _readAssetString(String path) {
    final customLoader = assetLoader;
    if (customLoader != null) {
      return customLoader(path);
    }
    return rootBundle.loadString(path);
  }

  Future<List<Question>> _parseJsonWithIsolateFallback(
    String jsonString,
  ) async {
    final shouldOffload =
        jsonString.length >= isolateParseThresholdBytes &&
        (forceIsolateParsing || !SupabaseConfig.isFlutterTest);
    if (!shouldOffload) {
      return parseQuestionsJsonSync(jsonString);
    }
    try {
      return await compute(parseQuestionsJsonSync, jsonString);
    } catch (_) {
      return parseQuestionsJsonSync(jsonString);
    }
  }

  Future<List<Question>> _loadAndParseAssetFile(String path) async {
    if (assetLoader == null) {
      final cachedPool = _cachedAssetPools.get(path);
      if (cachedPool != null) {
        return cachedPool;
      }
    }

    final jsonString = await _readAssetString(path);
    final parsed = await _parseJsonWithIsolateFallback(jsonString);
    if (assetLoader == null) {
      _cachedAssetPools.put(path, parsed);
    }
    return parsed;
  }

  /// Tüm soruları yerel JSON dosyasından (büyük dosyalarda Isolate üzerinden) yükler.
  Future<List<Question>> loadAllQuestions() async {
    try {
      return await _loadAndParseAssetFile(assetPath);
    } catch (e) {
      throw Exception('Sorular yüklenemedi: $e');
    }
  }

  /// `loadAllQuestions` için alias (geriye dönük uyumluluk).
  Future<List<Question>> loadSampleQuestions() => loadAllQuestions();

  /// Havuzdaki tüm soruları (varsa Supabase, yoksa yerel JSON) yükler.
  Future<List<Question>> fetchAllFromPool() => fetchQuestions();

  /// ÖSYM Çeldirici Avı için `distractorTrap` analizine sahip yüksek çeldiricili
  /// tuzak soruları süzer (`TASK-121`).
  ///
  /// Web/Angular karşılığı: Soru havuzundan çeldirici metadata'sına göre
  /// filtrelenmiş akış döndüren `getDistractorHuntQuestions()` servis metodudur.
  Future<List<Question>> fetchDistractorHuntQuestions({
    String? lesson,
    ExamSelection selection = ExamSelection.initial,
    int limit = 10,
  }) async {
    final pool = await fetchQuestions(lesson: lesson, selection: selection);
    final trapQuestions = pool
        .where(
          (q) =>
              q.distractorTrap != null && q.distractorTrap!.trim().isNotEmpty,
        )
        .toList();

    if (trapQuestions.length >= limit) {
      return trapQuestions.take(limit).toList();
    }

    final trapIds = trapQuestions.map((t) => t.id).toSet();
    final remaining = pool
        .where((q) => !trapIds.contains(q.id))
        .take(limit - trapQuestions.length);
    return [...trapQuestions, ...remaining];
  }

  /// Sabit denemenin `mock_exam_items` satırlarını (`position`, `question`) ÖSYM
  /// sırasıyla [Question] listesine çevirir (`TASK-190`).
  ///
  /// Satırlar `position`a göre sıralanır; sorusu okunamayan (RLS ile gizlenmiş,
  /// şıksız) satırlar atlanır ve `orderIndex` 1..N olarak yeniden yazılır.
  /// Angular/Web karşılığı: API yanıtını DTO'ya eşleyen saf `mapMockExamItems()` fonksiyonu.
  @visibleForTesting
  static List<Question> parseFixedMockExamRows(List<dynamic> rows) {
    final ordered =
        rows.whereType<Map<String, dynamic>>().toList(growable: false)..sort(
          (a, b) => ((a['position'] as num?)?.toInt() ?? 0).compareTo(
            (b['position'] as num?)?.toInt() ?? 0,
          ),
        );
    final questions = <Question>[];
    for (final row in ordered) {
      final raw = row['question'];
      if (raw is! Map<String, dynamic>) continue;
      final question = Question.fromSupabase(raw);
      if (question.id.isEmpty || question.options.isEmpty) continue;
      questions.add(question.copyWith(orderIndex: questions.length + 1));
    }
    return questions;
  }

  /// Sabit bir denemenin sorularını Supabase'den ÖSYM sırasıyla okur (`TASK-190`).
  ///
  /// Sorular havuzdan seçilmez: `mock_exam_items` (exam_id, position) sırası ve
  /// bu sıraya bağlı `questions` satırları (question_type = 'mock_exam') birebir
  /// kullanılır; böylece mobil ve web aynı denemeyi aynı sırayla gösterir.
  /// Bağlantı yoksa boş sonuç döner (çevrimdışı çözüm indirilen paketten yapılır).
  Future<GeneratedBlueprintExam> fetchFixedMockExam(
    MockExamBlueprint blueprint,
  ) async {
    final examId = blueprint.fixedExamId ?? '';
    final cacheKey = 'fixed_mock_exam::$examId';
    var questions = _cachedQuestions.get(cacheKey);
    final client = assetLoader == null ? SupabaseConfig.clientOrNull : null;
    if (questions == null && client != null && examId.isNotEmpty) {
      try {
        final List<dynamic> rows = await client
            .from('mock_exam_items')
            .select(
              'position, section_id, question:questions($questionColumns)',
            )
            .eq('exam_id', examId)
            .order('position', ascending: true);
        questions = parseFixedMockExamRows(rows);
        if (questions.isNotEmpty) _cachedQuestions.put(cacheKey, questions);
      } catch (_) {
        questions = null;
      }
    }
    final resolved = questions ?? const <Question>[];
    final ranges = _inferSectionRanges(blueprint.sections, resolved);
    final present = {for (final r in ranges) r.section.id: r};
    return GeneratedBlueprintExam(
      blueprint: blueprint,
      questions: resolved,
      sectionRanges: resolved.isEmpty ? const [] : ranges,
      missingSections: [
        for (final section in blueprint.sections)
          if (!present.containsKey(section.id)) section.title,
      ],
      partialSections: {
        for (final r in ranges)
          if (r.actualCount < r.section.questionCount)
            r.section.title: r.actualCount,
      },
    );
  }

  static const Map<String, List<(String, int)>> _balancedGkTopicQuotas = {
    'Tarih': [
      ('İslamiyet Öncesi Türk Tarihi', 4),
      ('İlk Türk-İslam Devletleri', 4),
      ('Osmanlı Kültür ve Uygarlığı', 6),
      ('Osmanlı Dağılma Dönemi', 4),
      ('Kurtuluş Savaşı Hazırlık ve Cepheler', 3),
      ('Atatürk İlke ve İnkılapları', 3),
      ('Çağdaş Türk ve Dünya Tarihi', 3),
    ],
    'Coğrafya': [
      ("Türkiye'nin Coğrafi Konumu", 3),
      ("Türkiye'nin Yer Şekilleri ve İklimi", 3),
      ("Türkiye'de Nüfus ve Yerleşme", 3),
      ("Türkiye'de Tarım ve Hayvancılık", 3),
      ('Madenler ve Enerji Kaynakları', 3),
      ('Sanayi, Ticaret ve Ulaşım', 3),
    ],
    'Vatandaşlık': [
      ('Temel Hukuk Kavramları', 2),
      ('1982 Anayasası ve Temel İlkeler', 2),
      ('Temel Hak ve Ödevler', 1),
      ('Yasama, Yürütme ve Yargı', 2),
      ('İdare Hukuku', 1),
      ('Uluslararası Kuruluşlar', 1),
    ],
    'Güncel Bilgiler': [
      ('Türkiye ve Dünya Gündemi', 1),
      ('Kültür, Sanat ve Edebiyat', 1),
      ('Bilim ve Teknoloji Gelişmeleri', 1),
      ('Spor ve Olimpiyatlar', 1),
      ('UNESCO Miras Listesi', 1),
      ('Önemli Günler ve Zirveler', 1),
    ],
    'Türkçe': [
      ('Sözcükte Anlam', 2),
      ('Cümlede Anlam', 4),
      ('Paragrafta Anlam ve Yapı', 13),
      ('Sözcükte Yapı ve Ekler', 1),
      ('Sözcük Türleri (İsim, Sıfat, Zamir, Zarf, Edat, Fiil)', 1),
      ('Ses Bilgisi ve Ses Olayları', 1),
      ('Yazım Kuralları', 1),
      ('Noktalama İşaretleri', 1),
      ('Cümlenin Ögeleri ve Cümle Türleri', 1),
      ('Anlatım Bozuklukları', 1),
      ('Sözel Mantık ve Muhakeme', 4),
    ],
    'Matematik & Geometri': [
      ('Temel Kavramlar ve Sayı Basamakları', 2),
      ('Bölme-Bölünebilme ve EBOB-EKOK', 2),
      ('Rasyonel ve Ondalık Sayılar', 2),
      ('Basit Eşitsizlikler ve Mutlak Değer', 2),
      ('Üslü ve Köklü İfadeler', 3),
      ('Çarpanlara Ayırma ve Oran-Orantı', 2),
      ('Denklem Çözme ve Sayı-Kesir Problemleri', 3),
      ('Yaş, İşçi, Hareket, Yüzde ve Karışım Problemleri', 4),
      ('Kümeler, Bağıntı-Fonksiyon ve Modüler Aritmetik', 2),
      ('Permütasyon, Kombinasyon ve Olasılık', 1),
      ('Sayısal Mantık ve Tablo-Grafik Yorumlama', 3),
      ('Doğruda ve Üçgende Açılar, Üçgenler', 2),
      ('Çokgenler, Dörtgenler ve Çember-Daire', 1),
      ('Analitik Geometri ve Katı Cisimler', 1),
    ],
  };

  /// E-KPSS İşitme-1 ve Zihinsel kitapçıklarında sadeleştirilmiş metin varyantını döndürür.
  static String? preferredSourceVariantFor(ExamSelection selection) =>
      selection.preferredSourceVariant;

  ExamSelection _selectionForBlueprint(
    ExamSelection base,
    MockExamBlueprint blueprint,
  ) {
    if (blueprint.family == KpssExamFamily.bGrubu &&
        blueprint.scopeKey.endsWith('_gk')) {
      return ExamSelection(
        family: KpssExamFamily.bGrubu,
        educationLevel: base.educationLevel,
        bGroupProfile: BGroupProfile.fullGyGk,
        disabilityGroup: base.disabilityGroup,
        examCycleYear: base.examCycleYear,
        includeExtraTime: base.includeExtraTime,
      );
    }
    if (blueprint.id == 'meb_ags_oturum_1' &&
        base.oabtBranch != OabtBranch.none) {
      return base.copyWith(oabtBranch: OabtBranch.none);
    }
    return base;
  }

  /// Verilen [MockExamBlueprint] şablonuna ve aktif [ExamSelection] profiline göre
  /// çok bölümlü deneme sınavı üretir; bölüm sınırlarını ve eksik havuzları raporlar.
  Future<GeneratedBlueprintExam> generateMockExamFromBlueprint(
    MockExamBlueprint blueprint, {
    ExamSelection selection = ExamSelection.initial,
    int? mockNumber,
    String? preferredSourceVariant,
  }) async {
    final effectiveMockNumber = mockNumber ?? blueprint.mockNumber ?? 1;
    final effectiveSelection = _selectionForBlueprint(selection, blueprint);
    final resolvedVariant =
        preferredSourceVariant ?? preferredSourceVariantFor(effectiveSelection);

    if (blueprint.isFixedExam) {
      return fetchFixedMockExam(blueprint);
    }

    final collected = <Question>[];
    final sectionRanges = <BlueprintSectionRange>[];
    final missingSections = <String>[];
    final partialSections = <String, int>{};
    final usedIds = <String>{};

    for (final section in blueprint.sections) {
      // Konu gruplu bölümde her konu ayrı çekilir; sorgu sınırı bir konuyu
      // havuzdan düşürmez.
      final sectionTopics = <String?>[
        if (section.topicGroups.isEmpty)
          section.topicFilter
        else
          for (final group in section.topicGroups) ...group.topics,
      ];
      var sectionPool = <Question>[
        for (final topic in sectionTopics)
          ...await fetchQuestions(
            lesson: section.lesson,
            topic: topic,
            strictTopicFilter: topic != null,
            selection: effectiveSelection,
            preferredSourceVariant: resolvedVariant,
            limit: math.max(section.questionCount * 3, 120),
          ),
      ];

      if (section.subBranch != null && section.subBranch!.isNotEmpty) {
        sectionPool = sectionPool
            .where(
              (q) => q.subBranch == null || q.subBranch == section.subBranch,
            )
            .toList();
      }

      final startIndex = collected.length;
      final maxHardQuestions =
          effectiveSelection.family == KpssExamFamily.bGrubu
          ? maxHardQuestionsForSection(
              effectiveSelection.educationLevel,
              section.questionCount,
            )
          : null;
      final picked = section.topicGroups.isEmpty
          ? _pickSectionQuestions(
              pool: sectionPool,
              section: section,
              mockNumber: effectiveMockNumber,
              alreadyUsedIds: usedIds,
              maxHardQuestions: maxHardQuestions,
            )
          : _pickTopicGroupQuestions(
              pool: sectionPool,
              groups: section.topicGroups,
              mockNumber: effectiveMockNumber,
              alreadyUsedIds: usedIds,
            );

      collected.addAll(picked);
      for (final q in picked) {
        usedIds.add(q.id);
      }
      final endIndex = collected.length;

      if (picked.isEmpty) {
        missingSections.add(section.title);
      } else {
        sectionRanges.add(
          BlueprintSectionRange(
            section: section,
            startIndex: startIndex,
            endIndex: endIndex,
          ),
        );
        if (picked.length < section.questionCount) {
          partialSections[section.title] = picked.length;
        }
      }
    }

    final indexedQuestions = <Question>[
      for (var i = 0; i < collected.length; i++)
        collected[i].copyWith(orderIndex: i + 1),
    ];

    return GeneratedBlueprintExam(
      blueprint: blueprint,
      questions: indexedQuestions,
      sectionRanges: sectionRanges,
      missingSections: missingSections,
      partialSections: partialSections,
    );
  }

  List<BlueprintSectionRange> _inferSectionRanges(
    List<ExamSectionSpec> specs,
    List<Question> questions,
  ) {
    if (questions.isEmpty) return const [];
    final ranges = <BlueprintSectionRange>[];
    var cursor = 0;
    for (final spec in specs) {
      var start = -1;
      var end = -1;
      for (var i = cursor; i < questions.length; i++) {
        if (questions[i].lesson == spec.lesson) {
          if (start == -1) start = i;
          end = i + 1;
        } else if (start != -1) {
          break;
        }
      }
      if (start != -1) {
        ranges.add(
          BlueprintSectionRange(
            section: spec,
            startIndex: start,
            endIndex: end,
          ),
        );
        cursor = end;
      }
    }
    if (ranges.isEmpty) {
      ranges.add(
        BlueprintSectionRange(
          section: specs.first,
          startIndex: 0,
          endIndex: questions.length,
        ),
      );
    }
    return ranges;
  }

  /// Deneme seçiminde zorlukları `1 -> 2 -> 3` yığını yerine
  /// `[Orta(2), Kolay(1), Orta(2), Zor(3)]` (veya tek sıralı konularda
  /// `[Orta(2), Zor(3), Kolay(1), Orta(2)]`) döngüsüyle taraklı sıralar (`TASK-176`).
  static List<Question> _interleaveForMockExam(
    List<Question> items, {
    bool favorHardSlightly = false,
  }) {
    if (items.length <= 1) return items;
    final easy = <Question>[];
    final medium = <Question>[];
    final hard = <Question>[];
    for (final q in items) {
      if (q.difficultyLevel == 1) {
        easy.add(q);
      } else if (q.difficultyLevel == 3) {
        hard.add(q);
      } else {
        medium.add(q);
      }
    }
    final pattern = favorHardSlightly ? const [2, 3, 1, 2] : const [2, 1, 2, 3];
    final result = <Question>[];
    var ei = 0;
    var mi = 0;
    var hi = 0;
    var step = 0;
    while (ei < easy.length || mi < medium.length || hi < hard.length) {
      final tier = pattern[step % pattern.length];
      step += 1;
      if (tier == 2 && mi < medium.length) {
        result.add(medium[mi++]);
      } else if (tier == 1 && ei < easy.length) {
        result.add(easy[ei++]);
      } else if (tier == 3 && hi < hard.length) {
        result.add(hard[hi++]);
      } else if (mi < medium.length) {
        result.add(medium[mi++]);
      } else if (ei < easy.length) {
        result.add(easy[ei++]);
      } else if (hi < hard.length) {
        result.add(hard[hi++]);
      }
    }
    return result;
  }

  /// Ön Lisans / Ortaöğretim denemelerinde kolay+orta havuzunu `[Orta, Kolay]`
  /// dengesiyle tarar; zor tavanı korurken tüm denemenin yalnızca kolaydan oluşmasını önler.
  static List<Question> _interleaveEasyMedium(List<Question> items) {
    if (items.length <= 1) return items;
    final easy = <Question>[];
    final medium = <Question>[];
    for (final q in items) {
      if (q.difficultyLevel == 1) {
        easy.add(q);
      } else if (q.difficultyLevel != 3) {
        medium.add(q);
      }
    }
    final result = <Question>[];
    var ei = 0;
    var mi = 0;
    while (ei < easy.length || mi < medium.length) {
      if (mi < medium.length) result.add(medium[mi++]);
      if (ei < easy.length) result.add(easy[ei++]);
    }
    return result;
  }

  /// Resmî konu grubu kotalarıyla seçim (`TASK-200`): her grup kendi konularından
  /// sırayla doldurulur; eksik kalan grup başka gruptan tamamlanmaz.
  static List<Question> _pickTopicGroupQuestions({
    required List<Question> pool,
    required List<ExamTopicGroup> groups,
    required int mockNumber,
    required Set<String> alreadyUsedIds,
  }) {
    final picked = <Question>[];
    for (final group in groups) {
      final queues = <List<Question>>[];
      for (final topic in group.topics) {
        final items = _interleaveForMockExam(
          pool
              .where((q) => q.topic == topic && !alreadyUsedIds.contains(q.id))
              .toList(),
        );
        if (items.isEmpty) continue;
        final share = (group.count / group.topics.length).ceil();
        final offset = ((mockNumber - 1) * share) % items.length;
        queues.add([...items.skip(offset), ...items.take(offset)]);
      }
      var taken = 0;
      for (var round = 0; taken < group.count; round++) {
        final before = taken;
        for (final queue in queues) {
          if (taken >= group.count) break;
          if (round < queue.length) {
            picked.add(queue[round]);
            taken++;
          }
        }
        if (taken == before) break;
      }
    }
    return picked;
  }

  List<Question> _pickSectionQuestions({
    required List<Question> pool,
    required ExamSectionSpec section,
    required int mockNumber,
    required Set<String> alreadyUsedIds,
    int? maxHardQuestions,
  }) {
    final available = pool
        .where((q) => !alreadyUsedIds.contains(q.id))
        .toList();
    if (available.isEmpty) return const [];

    if (maxHardQuestions != null) {
      return _pickSectionQuestionsWithHardCap(
        available: available,
        section: section,
        mockNumber: mockNumber,
        maxHardQuestions: maxHardQuestions,
      );
    }

    final targetCount = section.questionCount;
    final picked = <Question>[];
    final pickedIds = <String>{};

    final quotas = _balancedGkTopicQuotas[section.lesson];
    final standardQuotaTotal = quotas?.fold<int>(0, (s, q) => s + q.$2);

    if (quotas != null &&
        section.topicFilter == null &&
        standardQuotaTotal == targetCount) {
      for (var qIdx = 0; qIdx < quotas.length; qIdx++) {
        final quota = quotas[qIdx];
        final rawTopicItems = available
            .where((q) => q.topic == quota.$1 && !pickedIds.contains(q.id))
            .toList();
        if (rawTopicItems.isEmpty) continue;
        final topicItems = _interleaveForMockExam(
          rawTopicItems,
          favorHardSlightly: qIdx.isOdd,
        );
        final offset = ((mockNumber - 1) * quota.$2) % topicItems.length;
        final takeCount = math.min(quota.$2, topicItems.length);
        for (var i = 0; i < takeCount; i++) {
          final item = topicItems[(offset + i) % topicItems.length];
          if (pickedIds.add(item.id)) {
            picked.add(item);
          }
        }
      }
    } else {
      // Konular arasında eşit dağılım (round-robin) sağlayarak tekrarsız seçim yap.
      final byTopic = <String, List<Question>>{};
      for (final q in available) {
        byTopic.putIfAbsent(q.topic, () => <Question>[]).add(q);
      }
      final topicEntries = byTopic.values.toList();
      final topicQueues = <List<Question>>[
        for (var i = 0; i < topicEntries.length; i++)
          _interleaveForMockExam(topicEntries[i], favorHardSlightly: i.isOdd),
      ];
      final topicCursors = List<int>.generate(topicQueues.length, (i) {
        final qList = topicQueues[i];
        return ((mockNumber - 1) * 2) % qList.length;
      });
      final topicConsumed = List<int>.filled(topicQueues.length, 0);

      var progressed = true;
      while (picked.length < targetCount && progressed) {
        progressed = false;
        for (var t = 0; t < topicQueues.length; t++) {
          if (picked.length >= targetCount) break;
          final list = topicQueues[t];
          if (topicConsumed[t] >= list.length) {
            continue;
          }
          for (var step = 0; step < list.length; step++) {
            final idx = (topicCursors[t] + step) % list.length;
            topicConsumed[t] += 1;
            final candidate = list[idx];
            if (pickedIds.add(candidate.id)) {
              picked.add(candidate);
              topicCursors[t] = (idx + 1) % list.length;
              progressed = true;
              break;
            }
            if (topicConsumed[t] >= list.length) break;
          }
        }
      }
    }

    // Kotadan eksik kalan olursa dersin diğer konularından karma zorlukla tamamla.
    if (picked.length < targetCount) {
      final interleavedPool = _interleaveForMockExam(available);
      final offset = ((mockNumber - 1) * 3) % interleavedPool.length;
      for (
        var i = 0;
        i < interleavedPool.length && picked.length < targetCount;
        i++
      ) {
        final candidate =
            interleavedPool[(offset + i) % interleavedPool.length];
        if (pickedIds.add(candidate.id)) {
          picked.add(candidate);
        }
      }
    }

    return picked;
  }

  /// Ön Lisans ve Ortaöğretim B Grubu denemelerinde her bölümde zor soru
  /// (`difficultyLevel == 3`) sayısını en fazla [maxHardQuestions] (`floor(count * 0.15)`)
  /// ile sınırlar; önce kolay+orta (`1..2`) soruları seçer, kolay+orta havuzu
  /// yetmezse deneme eksik kalmasın diye kalan yeri zor sorularla doldurur (`TASK-167`).
  List<Question> _pickSectionQuestionsWithHardCap({
    required List<Question> available,
    required ExamSectionSpec section,
    required int mockNumber,
    required int maxHardQuestions,
  }) {
    final targetCount = section.questionCount;
    final picked = <Question>[];
    final pickedIds = <String>{};
    var hardCount = 0;

    bool canAccept(Question q, {required bool enforceHardCap}) {
      if (pickedIds.contains(q.id)) return false;
      if (enforceHardCap && q.difficultyLevel == 3) {
        return hardCount < maxHardQuestions;
      }
      return true;
    }

    void acceptQuestion(Question q) {
      if (pickedIds.add(q.id)) {
        picked.add(q);
        if (q.difficultyLevel == 3) {
          hardCount += 1;
        }
      }
    }

    // Kolay+orta (1..2) soruları `[Orta, Kolay]` dengesiyle öne, zor (3) soruları
    // arkaya alarak tavanı aşmadan doğal konu ve zorluk dağılımıyla seçim sağlar.
    List<Question> prioritizeEasyMedium(List<Question> items) {
      final easyMedium = _interleaveEasyMedium(items);
      final hard = items.where((q) => q.difficultyLevel == 3).toList();
      return [...easyMedium, ...hard];
    }

    final quotas = _balancedGkTopicQuotas[section.lesson];
    final standardQuotaTotal = quotas?.fold<int>(0, (s, q) => s + q.$2);

    if (quotas != null &&
        section.topicFilter == null &&
        standardQuotaTotal == targetCount) {
      for (final quota in quotas) {
        final rawTopicItems = available
            .where((q) => q.topic == quota.$1 && !pickedIds.contains(q.id))
            .toList();
        if (rawTopicItems.isEmpty) continue;

        final easyMediumTopic = _interleaveEasyMedium(rawTopicItems);
        final hardTopic = rawTopicItems
            .where((q) => q.difficultyLevel == 3)
            .toList();

        var takenInTopic = 0;
        if (easyMediumTopic.isNotEmpty) {
          final offset = ((mockNumber - 1) * quota.$2) % easyMediumTopic.length;
          for (
            var i = 0;
            i < easyMediumTopic.length && takenInTopic < quota.$2;
            i++
          ) {
            final item = easyMediumTopic[(offset + i) % easyMediumTopic.length];
            if (canAccept(item, enforceHardCap: true)) {
              acceptQuestion(item);
              takenInTopic += 1;
            }
          }
        }

        if (takenInTopic < quota.$2 && hardTopic.isNotEmpty) {
          final offset = ((mockNumber - 1) * quota.$2) % hardTopic.length;
          for (
            var i = 0;
            i < hardTopic.length && takenInTopic < quota.$2;
            i++
          ) {
            final item = hardTopic[(offset + i) % hardTopic.length];
            if (canAccept(item, enforceHardCap: true)) {
              acceptQuestion(item);
              takenInTopic += 1;
            }
          }
        }
      }
    } else {
      final byTopic = <String, List<Question>>{};
      for (final q in available) {
        byTopic.putIfAbsent(q.topic, () => <Question>[]).add(q);
      }
      final topicQueues = byTopic.values.map(prioritizeEasyMedium).toList();
      final topicCursors = List<int>.generate(topicQueues.length, (i) {
        final qList = topicQueues[i];
        return ((mockNumber - 1) * 2) % qList.length;
      });
      final topicConsumed = List<int>.filled(topicQueues.length, 0);

      var progressed = true;
      while (picked.length < targetCount && progressed) {
        progressed = false;
        for (var t = 0; t < topicQueues.length; t++) {
          if (picked.length >= targetCount) break;
          final list = topicQueues[t];
          if (topicConsumed[t] >= list.length) continue;
          for (var step = 0; step < list.length; step++) {
            final idx = (topicCursors[t] + step) % list.length;
            topicConsumed[t] += 1;
            final candidate = list[idx];
            if (canAccept(candidate, enforceHardCap: true)) {
              acceptQuestion(candidate);
              topicCursors[t] = (idx + 1) % list.length;
              progressed = true;
              break;
            }
            if (topicConsumed[t] >= list.length) break;
          }
        }
      }
    }

    // 1. Tamamlama turu: Önce kalan kolay+orta ve tavan dahilindeki zor sorulardan tamamla.
    if (picked.length < targetCount) {
      final prioritizedPool = prioritizeEasyMedium(available);
      final offset = ((mockNumber - 1) * 3) % prioritizedPool.length;
      for (
        var i = 0;
        i < prioritizedPool.length && picked.length < targetCount;
        i++
      ) {
        final candidate =
            prioritizedPool[(offset + i) % prioritizedPool.length];
        if (canAccept(candidate, enforceHardCap: true)) {
          acceptQuestion(candidate);
        }
      }
    }

    // 2. Fallback turu: Kolay+orta havuzu yetmezse deneme eksik kalmasın diye
    // kalan boşlukları zor sorularla doldur.
    if (picked.length < targetCount) {
      final offset = ((mockNumber - 1) * 3) % available.length;
      for (
        var i = 0;
        i < available.length && picked.length < targetCount;
        i++
      ) {
        final candidate = available[(offset + i) % available.length];
        if (canAccept(candidate, enforceHardCap: false)) {
          acceptQuestion(candidate);
        }
      }
    }

    return picked;
  }

  /// Belirli bir derse (`lessonName`) ait, [selection] kapsamında görünen
  /// soruları yerel dosyadan döner (`TASK-196`).
  Future<List<Question>> getQuestionsByLesson(
    String lessonName, {
    ExamSelection selection = ExamSelection.initial,
  }) async {
    final allQuestions = await loadAllQuestions();
    return allQuestions
        .where(
          (question) =>
              question.lesson == lessonName &&
              question.matchesSelection(selection),
        )
        .toList();
  }

  static String? _resolveSubBranchForSelection(ExamSelection selection) {
    if (selection.family == KpssExamFamily.mebAgs &&
        selection.oabtBranch.isOabtExam) {
      return 'oabt_${selection.oabtBranch.key}';
    }
    if (selection.family == KpssExamFamily.dhbt) {
      return 'dhbt_${selection.educationLevel.key}';
    }
    return null;
  }

  static String _buildFetchCacheKey({
    required ExamSelection selection,
    String? lesson,
    String? topic,
    String? difficulty,
    String? preferredSourceVariant,
    required int limit,
  }) {
    final subBranch =
        _resolveSubBranchForSelection(selection) ??
        selection.curriculumNamespace;
    final disabilityKey = selection.disabilityGroup.key;
    return [
      selection.scopeKey,
      subBranch,
      disabilityKey,
      lesson ?? 'all',
      topic ?? 'all',
      difficulty ?? 'all',
      preferredSourceVariant ?? 'default',
      limit.toString(),
    ].join('|');
  }

  Future<({List<Question> questions, bool isDedicatedScopeAsset})>
  _loadLocalPoolForSelection(ExamSelection selection) async {
    final candidatePaths = <String>[
      scopedAssetPathFor(selection),
      if (selection.family == KpssExamFamily.bGrubu)
        'assets/data/scopes/${selection.educationLevel.key}_gk.json',
    ];
    for (final path in candidatePaths) {
      try {
        final scoped = await _loadAndParseAssetFile(path);
        return (questions: scoped, isDedicatedScopeAsset: true);
      } catch (_) {
        // İlgili kapsam dosyası bulunamadıysa sıradaki adaya veya çekirdek JSON'a geç.
      }
    }
    final pool = await loadSampleQuestions();
    return (questions: pool, isDedicatedScopeAsset: false);
  }

  /// Supabase `public.questions` tablosundan ders, konu ve sınav kapsamı bazında soruları çeker.
  /// Bulut bağlantısı yoksa veya hata alınırsa önce `assets/data/scopes/<ns>.json`,
  /// yoksa `sample_questions.json` yedeğine düşer (Offline Fallback).
  ///
  /// Her yol `exam_scopes` ve `source_variant` süzer (`TASK-196`): [selection]
  /// verilmezse [ExamSelection.initial] (KPSS Lisans) uygulanır, süzgeç boş
  /// dönerse süzülmemiş havuza düşülmez.
  ///
  /// Performans & Maliyet: Bounded LRU + [cacheTtl] önbelleğinden 0ms gecikmeyle döner.
  Future<List<Question>> fetchQuestions({
    String? lesson,
    String? topic,
    ExamSelection? selection,
    String? difficulty,
    String? preferredSourceVariant,
    bool strictTopicFilter = false,
    bool forceRefresh = false,
    int limit = 60,
  }) async {
    final effectiveSelection = selection ?? ExamSelection.initial;
    final effectiveVariant =
        preferredSourceVariant ?? effectiveSelection.preferredSourceVariant;
    final useCache = assetLoader == null;
    final cacheKey = _buildFetchCacheKey(
      selection: effectiveSelection,
      lesson: lesson,
      topic: topic,
      difficulty: difficulty,
      preferredSourceVariant: effectiveVariant,
      limit: limit,
    );
    final client = assetLoader == null ? SupabaseConfig.clientOrNull : null;
    if (useCache && !forceRefresh) {
      final cached = _cachedQuestions.get(cacheKey);
      if (cached != null) {
        return cached;
      }
      if (client != null) {
        final inFlight = _inFlightQuestionFetches[cacheKey];
        if (inFlight != null) {
          return inFlight;
        }
      }
    }

    final future = _fetchQuestionsInternal(
      lesson: lesson,
      topic: topic,
      selection: effectiveSelection,
      difficulty: difficulty,
      preferredSourceVariant: effectiveVariant,
      strictTopicFilter: strictTopicFilter,
      limit: limit,
      useCache: useCache,
      cacheKey: cacheKey,
    );
    if (useCache && !forceRefresh && client != null) {
      _inFlightQuestionFetches[cacheKey] = future;
    }
    try {
      return await future;
    } finally {
      if (identical(_inFlightQuestionFetches[cacheKey], future)) {
        _inFlightQuestionFetches.remove(cacheKey);
      }
    }
  }

  Future<List<Question>> _fetchQuestionsInternal({
    required String? lesson,
    required String? topic,
    required ExamSelection selection,
    required String? difficulty,
    required String? preferredSourceVariant,
    required bool strictTopicFilter,
    required int limit,
    required bool useCache,
    required String cacheKey,
  }) async {
    List<Question>? resolved;
    final client = assetLoader == null ? SupabaseConfig.clientOrNull : null;
    if (client != null) {
      try {
        var filterQuery = client
            .from('questions')
            .select(questionColumns)
            .eq('question_type', 'multiple_choice');

        if (lesson != null && lesson.isNotEmpty) {
          filterQuery = filterQuery.eq('lesson', lesson);
        }
        if (topic != null && topic.isNotEmpty) {
          filterQuery = filterQuery.eq('topic', topic);
        }
        if (difficulty != null && difficulty.isNotEmpty) {
          filterQuery = filterQuery.eq('difficulty', difficulty);
        }
        final cloudScopes = <String>{
          ...selection.acceptedQuestionScopes,
          if (selection.family == KpssExamFamily.mebAgs &&
              selection.oabtBranch != OabtBranch.none)
            'meb_ags',
        };
        filterQuery = filterQuery.overlaps('exam_scopes', cloudScopes.toList());
        final subBranch = _resolveSubBranchForSelection(selection);
        if (subBranch != null) {
          filterQuery = filterQuery.or(
            'sub_branch.is.null,sub_branch.eq.$subBranch',
          );
        }
        filterQuery = filterQuery.or(
          _sourceVariantCloudFilter(preferredSourceVariant),
        );
        if (_excludesVisuals(selection)) {
          filterQuery = filterQuery
              .isFilter('figure_svg', null)
              .isFilter('image_url', null);
        }

        // Deterministik ve sabit sıralama: Önce order_index'e göre artan,
        // Anti-Scraping: Tek seferde en fazla [limit] (varsayılan: 60) soru çekilebilir.
        final List<dynamic> response = await filterQuery
            .order('order_index', ascending: true, nullsFirst: false)
            .limit(limit);
        if (response.isNotEmpty) {
          final cloudQuestions = response
              .map((row) => Question.fromSupabase(row as Map<String, dynamic>))
              .where(
                (q) =>
                    q.options.isNotEmpty &&
                    q.matchesSelection(
                      selection,
                      preferredSourceVariant: preferredSourceVariant,
                    ),
              )
              .toList();

          if (cloudQuestions.isNotEmpty) {
            resolved = cloudQuestions;
          }
        }
      } catch (_) {
        // Bulut sorgusu başarısız olursa yerel yedeğe devam et.
      }
    }

    // Yerel JSON fallback mekanizması
    if (resolved == null) {
      try {
        final localResult = await _loadLocalPoolForSelection(selection);
        var scopedPool = localResult.questions;

        if (difficulty != null && difficulty.isNotEmpty) {
          scopedPool = scopedPool
              .where((q) => q.difficulty == difficulty)
              .toList();
        }

        final matchedScope = scopedPool
            .where(
              (q) => q.matchesSelection(
                selection,
                preferredSourceVariant: preferredSourceVariant,
              ),
            )
            .toList();

        if (matchedScope.isNotEmpty) {
          scopedPool = matchedScope;
        } else if (!localResult.isDedicatedScopeAsset &&
            selection.family == KpssExamFamily.bGrubu &&
            (lesson == null || _sharedBGroupGkLessonNames.contains(lesson))) {
          // Ön Lisans / Ortaöğretim B Grubu GK için ortak GK çekirdek havuzu yedeği
          scopedPool = scopedPool
              .where(
                (q) =>
                    _sharedBGroupGkLessonNames.contains(q.lesson) &&
                    q.examScopes.contains('lisans_gk') &&
                    q.disabilityVariant == null &&
                    q.sourceVariant != 'simplified',
              )
              .toList();
        } else {
          scopedPool = const <Question>[];
        }

        if (lesson != null && lesson.isNotEmpty) {
          final lessonQuestions = scopedPool
              .where((q) => q.lesson == lesson)
              .toList();

          if (topic != null && topic.isNotEmpty) {
            final topicQuestions = lessonQuestions
                .where((q) => q.topic == topic)
                .toList();
            if (topicQuestions.isNotEmpty || strictTopicFilter) {
              resolved = topicQuestions;
            }
          }

          resolved ??= lessonQuestions;
        } else {
          resolved = scopedPool;
        }
      } catch (_) {
        resolved = defaultSampleQuestions
            .where((q) => q.matchesSelection(selection))
            .toList();
      }
    }

    if (useCache) {
      _cachedQuestions.put(cacheKey, resolved);
    }
    return resolved;
  }

  /// PostgREST `source_variant` süzgeci: istenen varyant + etiketsiz satırlar;
  /// varyant istenmiyorsa sade (`simplified`) olmayan her satır.
  static String _sourceVariantCloudFilter(String? preferred) =>
      preferred != null && preferred.isNotEmpty
      ? 'source_variant.is.null,source_variant.eq.$preferred'
      : 'source_variant.is.null,source_variant.neq.simplified';

  static bool _excludesVisuals(ExamSelection selection) =>
      selection.family == KpssExamFamily.ekpss &&
      selection.disabilityGroup.bookletKey == 'gorme';

  /// Etkileşimli içerik (doğru/yanlış, eşleştirme) sorgusuna seçimin kapsam,
  /// varyant ve engel grubu süzgecini ekler (`TASK-196`).
  static PostgrestFilterBuilder<PostgrestList> _applyAudienceFilter(
    PostgrestFilterBuilder<PostgrestList> query,
    ExamSelection selection,
  ) {
    final scoped = query
        .overlaps('exam_scopes', selection.acceptedQuestionScopes.toList())
        .or(_sourceVariantCloudFilter(selection.preferredSourceVariant));
    return selection.family == KpssExamFamily.ekpss
        ? scoped.or(
            'disability_variant.is.null,'
            'disability_variant.eq.${selection.disabilityGroup.bookletKey}',
          )
        : scoped.isFilter('disability_variant', null);
  }

  /// Supabase `public.questions` tablosundan doğru/yanlış önermelerini çeker.
  /// Çevrimdışı veya hata durumunda yerel `sampleTrueFalseItems` havuzuna düşer.
  Future<List<TrueFalseItem>> fetchTrueFalseItems({
    String? lesson,
    ExamSelection selection = ExamSelection.initial,
    bool forceRefresh = false,
  }) async {
    final cacheKey =
        '${selection.scopeKey}|${selection.disabilityGroup.key}|'
        '${lesson ?? 'all'}';
    if (!forceRefresh && _cachedTrueFalse.containsKey(cacheKey)) {
      final cached = _cachedTrueFalse[cacheKey]!;
      if (DateTime.now().difference(cached.$1) < cacheTtl &&
          cached.$2.isNotEmpty) {
        return cached.$2;
      }
    }

    List<TrueFalseItem>? result;
    final client = SupabaseConfig.clientOrNull;
    if (client != null) {
      try {
        var query = _applyAudienceFilter(
          client
              .from('questions')
              .select(trueFalseColumns)
              .eq('question_type', 'true_false'),
          selection,
        );

        if (lesson != null && lesson.isNotEmpty) {
          query = query.eq('lesson', lesson);
        }

        final List<dynamic> response = await query;
        if (response.isNotEmpty) {
          final cloudItems = response
              .map((row) {
                final interaction =
                    row['interaction_data'] is Map<String, dynamic>
                    ? row['interaction_data'] as Map<String, dynamic>
                    : <String, dynamic>{};
                return TrueFalseItem(
                  id: (row['id'] ?? '').toString(),
                  lesson: (row['lesson'] ?? 'Genel Kültür').toString(),
                  topic: (row['topic'] ?? 'Genel').toString(),
                  statement: (row['prompt_text'] ?? row['text'] ?? '')
                      .toString(),
                  isTrue: (interaction['isTrue'] as bool?) ?? true,
                  explanation: (row['explanation'] ?? '').toString(),
                  examScopes: ExamSelection.parseExamScopes(row['exam_scopes']),
                );
              })
              .where((item) => item.statement.isNotEmpty)
              .toList();

          if (cloudItems.isNotEmpty) {
            final existingIds = cloudItems.map((e) => e.id).toSet();
            final merged = [
              ...cloudItems,
              ...sampleTrueFalseItems.where((e) => !existingIds.contains(e.id)),
            ];
            result = lesson != null && lesson.isNotEmpty
                ? merged.where((e) => e.lesson == lesson).toList()
                : merged;
          }
        }
      } catch (_) {
        // Çevrimdışı durumda yerel yedeğe devam et
      }
    }

    if (result == null) {
      if (lesson != null && lesson.isNotEmpty) {
        final filtered = sampleTrueFalseItems
            .where((e) => e.lesson == lesson)
            .toList();
        result = filtered.isNotEmpty ? filtered : sampleTrueFalseItems;
      } else {
        result = sampleTrueFalseItems;
      }
    }

    _cachedTrueFalse[cacheKey] = (DateTime.now(), result);
    return result;
  }

  /// Supabase `public.questions` tablosundan kavram eşleştirme setlerini çeker.
  /// Çevrimdışı veya hata durumunda yerel `sampleConceptMatchSets` havuzuna düşer.
  Future<List<ConceptMatchSet>> fetchConceptMatchSets({
    ExamSelection selection = ExamSelection.initial,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '${selection.scopeKey}|${selection.disabilityGroup.key}';
    final cached = _cachedConceptMatchSets[cacheKey];
    if (!forceRefresh && cached != null) {
      if (DateTime.now().difference(cached.$1) < cacheTtl &&
          cached.$2.isNotEmpty) {
        return cached.$2;
      }
    }

    List<ConceptMatchSet>? result;
    final client = SupabaseConfig.clientOrNull;
    if (client != null) {
      try {
        final List<dynamic> response = await _applyAudienceFilter(
          client
              .from('questions')
              .select(matchingColumns)
              .eq('question_type', 'matching'),
          selection,
        );

        if (response.isNotEmpty) {
          final cloudSets = <ConceptMatchSet>[];
          for (final row in response) {
            final interaction = row['interaction_data'] is Map<String, dynamic>
                ? row['interaction_data'] as Map<String, dynamic>
                : <String, dynamic>{};
            final rawPairs = interaction['pairs'] as List?;
            if (rawPairs != null && rawPairs.isNotEmpty) {
              final pairs = rawPairs.map((p) {
                final pairMap = p as Map<String, dynamic>;
                return ConceptPair(
                  id: (pairMap['id'] ?? '').toString(),
                  leftTerm: (pairMap['leftTerm'] ?? '').toString(),
                  rightMatch: (pairMap['rightMatch'] ?? '').toString(),
                );
              }).toList();

              cloudSets.add(
                ConceptMatchSet(
                  id: (row['id'] ?? '').toString(),
                  title:
                      (row['prompt_text'] ??
                              row['topic'] ??
                              'Kavram Eşleştirme')
                          .toString(),
                  lesson: (row['lesson'] ?? 'Genel Kültür').toString(),
                  pairs: pairs,
                  examScopes: ExamSelection.parseExamScopes(row['exam_scopes']),
                ),
              );
            }
          }

          if (cloudSets.isNotEmpty) {
            final seenTitles = cloudSets.map((s) => s.title).toSet();
            result = [
              ...cloudSets,
              ...sampleConceptMatchSets.where(
                (s) => !seenTitles.contains(s.title),
              ),
            ];
          }
        }
      } catch (_) {
        // Çevrimdışı durumda yerel yedeğe devam et
      }
    }

    result ??= sampleConceptMatchSets;
    _cachedConceptMatchSets[cacheKey] = (DateTime.now(), result);
    return result;
  }

  /// Testler için bellek içi tüm önbellek havuzlarını sıfırlar.
  static void clearCacheForTest() {
    _cachedQuestions.clear();
    _inFlightQuestionFetches.clear();
    _cachedAssetPools.clear();
    _cachedTrueFalse.clear();
    _cachedConceptMatchSets.clear();
  }

  /// Testlerde bounded LRU önbellek doluluk sınırını doğrulamak için kullanılır.
  @visibleForTesting
  static int get questionCacheEntryCountForTest => _cachedQuestions.length;

  /// Belirli kimlik dilimini (`<= 50` ID) Supabase `public.questions` tablosundan nokta atışı çeker.
  ///
  /// Testlerde alt sınıf override'ı ile chunk boyutlarını ve egress tasarrufunu doğrulamak
  /// için ayrılmıştır.
  @visibleForTesting
  Future<List<Question>> fetchQuestionBatchFromCloud(
    List<String> batchIds,
  ) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null || batchIds.isEmpty) return const <Question>[];
    final List<dynamic> response = await client
        .from('questions')
        .select(questionColumns)
        .inFilter('id', batchIds);
    return response
        .map((row) => Question.fromSupabase(row as Map<String, dynamic>))
        .where((q) => q.id.isNotEmpty && q.options.isNotEmpty)
        .toList();
  }

  /// Yanlış Defteri ve hedefli oturumlar için tüm havuzu çekmeden yalnızca verilen
  /// [ids] kimliklerine ait soruları en fazla 50'şer ID'lik chunk'lar halinde getirir.
  ///
  /// Bulutta bulunamayan veya çevrimdışı durumdaki ID'ler yerel JSON havuzundan tamamlanır.
  Future<List<Question>> fetchQuestionsByIds(List<String> ids) async {
    final uniqueIds = <String>[];
    final seen = <String>{};
    for (final rawId in ids) {
      final trimmed = rawId.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        uniqueIds.add(trimmed);
      }
    }
    if (uniqueIds.isEmpty) return const <Question>[];

    final resolvedById = <String, Question>{};
    for (var i = 0; i < uniqueIds.length; i += idBatchLimit) {
      final batch = uniqueIds.sublist(
        i,
        math.min(i + idBatchLimit, uniqueIds.length),
      );
      try {
        final fetchedBatch = await fetchQuestionBatchFromCloud(batch);
        for (final q in fetchedBatch) {
          resolvedById[q.id] = q;
        }
      } catch (_) {
        // Chunk sorgusu başarısız olursa kalan ID'ler yerel yedeğe devredilir.
      }
    }

    final missingIds = uniqueIds
        .where((id) => !resolvedById.containsKey(id))
        .toSet();
    if (missingIds.isNotEmpty) {
      List<Question> localPool;
      try {
        localPool = await loadSampleQuestions();
      } catch (_) {
        localPool = defaultSampleQuestions;
      }
      for (final q in localPool) {
        if (missingIds.contains(q.id)) {
          resolvedById[q.id] = q;
        }
      }
    }

    return [
      for (final id in uniqueIds)
        if (resolvedById.containsKey(id)) resolvedById[id]!,
    ];
  }

  /// Konu sorularını `orderIndex` ve zorluk sırasına göre deterministik sıralar.
  static List<Question> sortTopicQuestions(List<Question> fetched) {
    final sorted = List<Question>.from(fetched);
    sorted.sort((a, b) {
      final aOrder = a.orderIndex;
      final bOrder = b.orderIndex;
      if (aOrder != null && bOrder != null && aOrder > 0 && bOrder > 0) {
        return aOrder.compareTo(bOrder);
      }
      if (aOrder != null && aOrder > 0) return -1;
      if (bOrder != null && bOrder > 0) return 1;
      return a.difficultyLevel.compareTo(b.difficultyLevel);
    });
    return sorted;
  }

  /// Konu sorularını 10'ar soruluk sıralı seviye testlerine böler.
  static List<List<Question>> chunkTopicQuestions(
    List<Question> fetched, {
    int chunkSize = 10,
  }) {
    final sorted = sortTopicQuestions(fetched);
    final chunks = <List<Question>>[];
    for (var i = 0; i < sorted.length; i += chunkSize) {
      final end = (i + chunkSize > sorted.length)
          ? sorted.length
          : i + chunkSize;
      chunks.add(sorted.sublist(i, end));
    }
    return chunks;
  }

  /// [selection] için havuzdaki tüm derslerin konu test sayılarını tek taramada
  /// okur (`TASK-197`). Havuza ulaşılamazsa `null` döner: "boş" ile
  /// "bilinmiyor" karışmaz.
  Future<PoolTestCounts?> fetchPoolTestCounts(ExamSelection selection) async {
    try {
      if (assetLoader != null) {
        final local = await _loadLocalPoolForSelection(selection);
        return buildPoolTestCounts(local.questions, selection);
      }
      final client = SupabaseConfig.clientOrNull;
      if (client == null) return null;
      const pageSize = 1000;
      final questions = <Question>[];
      for (var from = 0; ; from += pageSize) {
        var query = _applyAudienceFilter(
          client
              .from('questions')
              .select(poolCountColumns)
              .eq('question_type', 'multiple_choice'),
          selection,
        );
        if (_excludesVisuals(selection)) {
          query = query
              .isFilter('figure_svg', null)
              .isFilter('image_url', null);
        }
        final List<dynamic> page = await query
            .order('id', ascending: true)
            .range(from, from + pageSize - 1);
        questions.addAll(
          page.map((row) => Question.fromSupabase(row as Map<String, dynamic>)),
        );
        if (page.length < pageSize) break;
      }
      return buildPoolTestCounts(questions, selection);
    } catch (e) {
      debugPrint('[QuestionRepository] havuz sayımı okunamadı: $e');
      return null;
    }
  }

  /// Belirli bir derse ve opsiyonel sınav kapsamına ait soruları çekip her konudaki
  /// mevcut test sayısını (her test 10 soru olacak şekilde `(count / 10).ceil()`) hesaplar.
  Future<Map<String, int>> fetchTopicTestCounts(
    String lessonName, {
    ExamSelection? selection,
  }) async {
    try {
      // Bir derste (örn. Tarih: 620 soru, Coğrafya: 364 soru) 60'tan çok daha fazla
      // soru bulunduğu için varsayılan `limit: 60` yerine yüksek limit (`1000`) ile
      // tüm konuların gerçek test sayısını hesaplıyoruz.
      final questions = await fetchQuestions(
        lesson: lessonName,
        selection: selection,
        limit: 1000,
      );
      final counts = <String, int>{};
      for (final q in questions) {
        if (q.topic.isNotEmpty) {
          counts[q.topic] = (counts[q.topic] ?? 0) + 1;
        }
      }
      return counts.map((topic, count) => MapEntry(topic, (count / 10).ceil()));
    } catch (_) {
      return {};
    }
  }
}

ExamSelection _selectionFromScopeKey(
  String scopeKey,
  ExamSelection activeSelection,
) {
  if (activeSelection.scopeKey == scopeKey ||
      activeSelection.curriculumNamespace == scopeKey) {
    return activeSelection;
  }
  switch (scopeKey) {
    case 'lisans_gk':
    case 'lisans_gygk':
      return ExamSelection.initial;
    case 'onlisans_gk':
    case 'onlisans_gygk':
      return const ExamSelection(educationLevel: EducationLevel.onlisans);
    case 'ortaogretim_gk':
    case 'ortaogretim_gygk':
      return const ExamSelection(educationLevel: EducationLevel.ortaogretim);
    case 'dhbt_lisans':
      return const ExamSelection(
        family: KpssExamFamily.dhbt,
        educationLevel: EducationLevel.lisans,
      );
    case 'dhbt_onlisans':
      return const ExamSelection(
        family: KpssExamFamily.dhbt,
        educationLevel: EducationLevel.onlisans,
      );
    case 'dhbt_ortaogretim':
      return const ExamSelection(
        family: KpssExamFamily.dhbt,
        educationLevel: EducationLevel.ortaogretim,
      );
    case 'ekpss_lisans':
      return const ExamSelection(
        family: KpssExamFamily.ekpss,
        educationLevel: EducationLevel.lisans,
      );
    case 'ekpss_onlisans':
      return const ExamSelection(
        family: KpssExamFamily.ekpss,
        educationLevel: EducationLevel.onlisans,
      );
    case 'ekpss_ortaogretim':
      return const ExamSelection(
        family: KpssExamFamily.ekpss,
        educationLevel: EducationLevel.ortaogretim,
      );
    case 'meb_ags':
      return const ExamSelection(family: KpssExamFamily.mebAgs);
    case 'meb_ags_yds':
      return const ExamSelection(
        family: KpssExamFamily.mebAgs,
        oabtBranch: OabtBranch.ydsDil,
      );
    default:
      if (scopeKey.startsWith('meb_ags_oabt_')) {
        final branchKey = scopeKey.substring('meb_ags_oabt_'.length);
        return ExamSelection(
          family: KpssExamFamily.mebAgs,
          oabtBranch: OabtBranch.fromKey(branchKey),
        );
      }
      if (scopeKey.startsWith('a_grubu')) {
        return const ExamSelection(family: KpssExamFamily.aGrubu);
      }
      return ExamSelection.initial;
  }
}

/// [QuestionRepository] Riverpod sağlayıcısı.
final questionRepositoryProvider = Provider<QuestionRepository>((ref) {
  return const QuestionRepository();
});

/// Belirli bir (kapsam + ders) çiftinin konularındaki test sayılarını (`Map<String, int>`)
/// kapsam bazlı izole şekilde sağlayan provider (`TopicCountQueryKey`).
final lessonTopicTestCountsProvider =
    FutureProvider.family<Map<String, int>, TopicCountQueryKey>((
      ref,
      queryKey,
    ) async {
      final repo = ref.watch(questionRepositoryProvider);
      final activeSelection = ref.watch(activeExamSelectionProvider);
      final selectionForQuery = _selectionFromScopeKey(
        queryKey.scopeKey,
        activeSelection,
      );
      return repo.fetchTopicTestCounts(
        queryKey.lessonName,
        selection: selectionForQuery,
      );
    });
