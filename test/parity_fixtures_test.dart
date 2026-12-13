import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/core/services/ad_policy.dart';
import 'package:sinavist/core/utils/leitner_scheduler.dart';
import 'package:sinavist/features/exams/data/branch_mock_exam_generator.dart';
import 'package:sinavist/features/exams/data/mock_difficulty_cap.dart';
import 'package:sinavist/features/mistakes/data/mistake_sync_rules.dart';
import 'package:sinavist/features/stats/data/guest_import_payload.dart';
import 'package:sinavist/features/stats/data/models/sync_bundle.dart';
import 'package:sinavist/features/exams/data/models/exam_selection.dart';
import 'package:sinavist/features/planner/data/services/auto_study_program_generator.dart';
import 'package:sinavist/features/planner/data/models/study_task.dart';
import 'package:sinavist/features/planner/data/models/study_program_pace.dart';
import 'package:sinavist/features/lessons/data/pool_test_counts.dart';
import 'package:sinavist/features/lessons/data/curriculum_registry.dart';
import 'package:sinavist/features/exams/data/models/mock_exam_blueprint.dart';
import 'package:sinavist/features/quiz/data/question_repository.dart';
import 'package:sinavist/features/quiz/data/models/active_attempt.dart';
import 'package:sinavist/features/quiz/data/models/question.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_document.dart';
import 'package:sinavist/features/quiz/data/models/scratchpad_prefs.dart';
import 'package:sinavist/features/quiz/data/scratchpad_rules.dart';
import 'package:sinavist/features/score_calculator/data/kpss_score_calculator.dart';
import 'package:sinavist/features/profile/data/models/achievement_badge.dart';
import 'package:sinavist/features/stats/data/league_tiers.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/stats/data/xp_calculator.dart';
import 'package:sinavist/features/topic_lessons/data/models/topic_lesson_models.dart';

/// Mobil ↔ Web eşleniklik testleri.
///
/// `docs/parity_fixtures/*.json` dosyaları mobil (`kadro`) ve web
/// (`kadro-web`) için ORTAK beklenen çıktılardır. Web deposu aynı dosyaları
/// `../kadro/docs/parity_fixtures` yolundan okuyup kendi motorunu test eder.
/// Böylece iki platformdan biri kuralı değiştirip diğeri unutursa testler
/// kırmızıya döner.
///
/// Angular/Web Karşılığı: İki farklı servisin (`ScoreService`) aynı
/// "golden file" (`*.snapshot.json`) dosyasına karşı test edilmesi.
Map<String, dynamic> _loadFixture(String name) {
  final file = File('docs/parity_fixtures/$name');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  group('Eşleniklik: Yarım test kaydı (active_attempt.json)', () {
    final fixture = _loadFixture('active_attempt.json');
    final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();

    test(
      'Yarım testin sınav ailesi exam_scope önekinden çözülür (TASK-203)',
      () {
        for (final c
            in (fixture['familyCases'] as List).cast<Map<String, dynamic>>()) {
          expect(
            ActiveAttempt.examFamilyKeyForScope(c['scope'] as String),
            c['family'],
            reason: '$c',
          );
        }
        expect(
          KpssExamFamily.values.map((f) => f.key).toSet(),
          (fixture['familyCases'] as List).map((c) => c['family']).toSet(),
        );
      },
    );

    for (final c in cases) {
      test(c['name'] as String, () {
        final parsed = ActiveAttempt.tryParse(
          Map<String, dynamic>.from(c['row'] as Map),
        );
        final expected = c['expected'] as Map<String, dynamic>;
        if (expected['valid'] == false) {
          expect(parsed, isNull);
          return;
        }
        expect(parsed, isNotNull);
        final a = parsed!;
        expect(a.quizMode, expected['quizMode']);
        expect(
          a.answers.map((k, v) => MapEntry('$k', v)),
          Map<String, dynamic>.from(expected['answers'] as Map),
        );
        expect(a.answeredCount, expected['answeredCount']);
        expect(a.confirmed.toList()..sort(), expected['confirmed']);
        expect(a.flagged.toList()..sort(), expected['flagged']);
        expect(a.currentIndex, expected['currentIndex']);
        expect(a.maxReachedIndex, expected['maxReachedIndex']);
        expect(a.remainingSeconds, expected['remainingSeconds']);
        // Yazılan JSON tekrar okununca aynı durumu vermeli (gidiş-dönüş).
        final roundTrip = ActiveAttempt.tryParse(a.toJson());
        expect(roundTrip?.answers, a.answers);
        expect(roundTrip?.currentIndex, a.currentIndex);
      });
    }
  });

  group('Eşleniklik: KPSS B Grubu puan motoru', () {
    final fixture = _loadFixture('score_b_group.json');
    final levels = fixture['levels'] as Map<String, dynamic>;
    final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();

    for (final c in cases) {
      test(c['description'] as String, () {
        final level = levels[c['level']] as Map<String, dynamic>;
        final scoreType = KpssScoreType.values.byName(
          level['mobileScoreType'] as String,
        );
        final input = c['input'] as Map<String, dynamic>;
        final gy = input['gy'] as Map<String, dynamic>;
        final gk = input['gk'] as Map<String, dynamic>;
        final expected = c['expected'] as Map<String, dynamic>;
        final expectedGy = expected['gy'] as Map<String, dynamic>;
        final expectedGk = expected['gk'] as Map<String, dynamic>;

        final summary = KpssScoreCalculator.calculate(
          scoreType: scoreType,
          gyCorrect: gy['correct'] as int,
          gyWrong: gy['wrong'] as int,
          gkCorrect: gk['correct'] as int,
          gkWrong: gk['wrong'] as int,
        );

        expect(summary.gyCorrect, expectedGy['correct']);
        expect(summary.gyWrong, expectedGy['wrong']);
        expect(summary.gyEmpty, expectedGy['empty']);
        expect(summary.gkCorrect, expectedGk['correct']);
        expect(summary.gkWrong, expectedGk['wrong']);
        expect(summary.gkEmpty, expectedGk['empty']);
        expect(summary.gyNet, closeTo(expectedGy['net'] as num, 0.001));
        expect(summary.gkNet, closeTo(expectedGk['net'] as num, 0.001));
        expect(summary.totalNet, closeTo(expected['totalNet'] as num, 0.001));
        expect(summary.isThresholdMet, expected['isThresholdMet']);
        expect(
          summary.primaryScore,
          closeTo(expected['primaryScore'] as num, 0.001),
        );

        final years = (expected['years'] as List).cast<Map<String, dynamic>>();
        expect(summary.historicalResults.length, years.length);
        for (var i = 0; i < years.length; i++) {
          expect(summary.historicalResults[i].year, years[i]['year']);
          expect(
            summary.historicalResults[i].score,
            closeTo(years[i]['score'] as num, 0.001),
          );
        }
      });
    }
  });

  group('Eşleniklik: Leitner aralıklı tekrar', () {
    final fixture = _loadFixture('leitner.json');

    test('Kutu aralıkları ortak sözleşmeyle aynı', () {
      expect(
        LeitnerScheduler.boxIntervalDays,
        (fixture['boxIntervalDays'] as List).cast<int>(),
      );
    });

    final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();
    for (final c in cases) {
      final input = c['input'] as Map<String, dynamic>;
      final expected = c['expected'] as Map<String, dynamic>;
      test('Kutu ${input['currentBox']} · seri ${input['box4Streak']} · '
          '${input['isCorrect'] == true ? 'doğru' : 'yanlış'}', () {
        final now = DateTime.utc(2026, 1, 1, 12);
        final result = LeitnerScheduler.advance(
          currentBox: input['currentBox'] as int,
          currentBox4Streak: input['box4Streak'] as int,
          isCorrect: input['isCorrect'] as bool,
          now: now,
        );

        expect(result.reviewBox, expected['nextBox']);
        expect(result.box4ConsecutiveCorrect, expected['nextBox4Streak']);
        expect(result.isGraduated, expected['graduated']);
        expect(
          result.nextReviewAt.difference(now).inDays,
          expected['intervalDays'],
        );
      });
    }
  });

  group('Eşleniklik: Sınav kapsamları (exam_scopes.json)', () {
    final fixture = _loadFixture('exam_scopes.json');
    final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();

    for (final c in cases) {
      test(c['description'] as String, () {
        final input = c['input'] as Map<String, dynamic>;
        final expected = c['expected'] as Map<String, dynamic>;
        final selection = ExamSelection.fromJson(input);

        expect(selection.bGroupProfile.key, expected['bGroupProfile']);
        expect(selection.scopeKey, expected['scopeKey']);

        final actualScopes = selection.acceptedQuestionScopes.toList()..sort();
        final expectedScopes =
            (expected['acceptedQuestionScopes'] as List).cast<String>().toList()
              ..sort();
        expect(actualScopes, expectedScopes);
      });
    }
  });

  group(
    'Eşleniklik: Soru görünürlüğü (question_visibility.json, TASK-196)',
    () {
      final fixture = _loadFixture('question_visibility.json');
      final selections = (fixture['selections'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(
          key,
          ExamSelection.fromJson(value as Map<String, dynamic>),
        ),
      );

      for (final c
          in (fixture['preferredVariantCases'] as List)
              .cast<Map<String, dynamic>>()) {
        final input = c['selection'] as Map<String, dynamic>;
        test('Varyant tercihi: ${input.values.join(' / ')}', () {
          expect(
            ExamSelection.fromJson(input).preferredSourceVariant,
            c['expected'],
          );
        });
      }

      for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
        test(c['description'] as String, () {
          final raw = c['question'] as Map<String, dynamic>;
          final question = Question(
            id: 'q',
            lesson: 'Tarih',
            topic: 'Konu',
            text: 'Soru',
            options: const ['A', 'B'],
            correctIndex: 0,
            explanation: '',
            examScopes: (raw['examScopes'] as List).cast<String>(),
            sourceVariant: raw['sourceVariant'] as String?,
            disabilityVariant: raw['disabilityVariant'] as String?,
            figureSvg: raw['figureSvg'] as String?,
          );
          final visible = [
            for (final entry in selections.entries)
              if (question.matchesSelection(entry.value)) entry.key,
          ]..sort();
          expect(
            visible,
            (c['visibleTo'] as List).cast<String>().toList()..sort(),
          );
        });
      }
    },
  );

  group(
    'Eşleniklik: Havuz test sayıları (pool_test_counts.json, TASK-197)',
    () {
      final fixture = _loadFixture('pool_test_counts.json');
      final pool = [
        for (final row
            in (fixture['pool'] as List).cast<Map<String, dynamic>>())
          for (var i = 0; i < (row['questions'] as int); i++)
            Question(
              id: '${row['topic']}_$i',
              lesson: row['lesson'] as String,
              topic: row['topic'] as String,
              text: 'Soru',
              options: const ['A', 'B'],
              correctIndex: 0,
              explanation: '',
              examScopes: (row['examScopes'] as List).cast<String>(),
              sourceVariant: row['sourceVariant'] as String?,
            ),
      ];
      tearDown(CurriculumRegistry.clearPoolTestCounts);

      for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
        test(c['description'] as String, () {
          final selection = ExamSelection.fromJson(
            c['selection'] as Map<String, dynamic>,
          );
          final expected = c['expectedTests'] as Map<String, dynamic>;
          expect(buildPoolTestCounts(pool, selection), expected);

          CurriculumRegistry.registerPoolTestCounts(
            selection,
            buildPoolTestCounts(pool, selection),
          );
          final curriculum = CurriculumRegistry.resolve(selection);
          for (final lesson in curriculum.allLessons) {
            for (final topic in lesson.topics) {
              expect(
                lesson.testCountForTopic(topic),
                (expected[lesson.name] as Map?)?[topic] ?? 0,
                reason: '${lesson.name} / $topic',
              );
            }
          }
          expect(
            curriculum.activeLessons.map((l) => l.name).toSet(),
            expected.keys.toSet(),
          );

          // Planlayıcı hiçbir gün boş konuya test görevi yazmaz.
          for (var day = 1; day <= 10; day++) {
            final tasks = AutoStudyProgramGenerator.generateDailyTasks(
              examTarget: selection.toLegacyTarget(),
              pace: StudyProgramPace.dk90,
              cycleDay: day,
              curriculum: curriculum,
              examScope: selection.scopeKey,
            ).where((t) => t.actionType == StudyTaskActionType.quiz);
            expect(tasks, isNotEmpty);
            for (final task in tasks) {
              final tests =
                  (expected[task.lessonTag] as Map?)?[task.targetTopic];
              expect(tests, isNotNull, reason: task.title);
              expect(task.targetTestNumber, lessThanOrEqualTo(tests as int));
            }
          }
        });
      }

      test('Sayım yokken E-KPSS konu testi ve test görevi üretmez', () {
        const selection = ExamSelection.ekpss();
        final curriculum = CurriculumRegistry.resolve(selection);

        expect(curriculum.totalTestCount, 0);
        expect(
          AutoStudyProgramGenerator.generateDailyTasks(
            examTarget: selection.toLegacyTarget(),
            pace: StudyProgramPace.dk60,
            curriculum: curriculum,
            examScope: selection.scopeKey,
          ).where((t) => t.actionType == StudyTaskActionType.quiz),
          isEmpty,
        );
      });
    },
  );

  group(
    'Eşleniklik: E-KPSS grupları ve denemesi (ekpss_exam.json, TASK-200)',
    () {
      final fixture = _loadFixture('ekpss_exam.json');
      final groups = (fixture['groups'] as List).cast<Map<String, dynamic>>();

      test('Engel grubu listesi ortak sözleşmeyle aynı', () {
        expect(
          DisabilityGroup.values.map((g) => g.key).toSet(),
          groups.map((g) => g['key']).toSet(),
        );
      });

      for (final g in groups) {
        test('Grup ${g['key']}: kitapçık, varyant ve ek süre', () {
          final selection = ExamSelection.ekpss(
            disabilityGroup: DisabilityGroup.fromKey(g['key'] as String),
          );
          expect(selection.disabilityGroup.bookletKey, g['booklet']);
          expect(selection.disabilityGroup.isActiveForStudy, g['open']);
          expect(
            selection.normalizeForActiveStudy().disabilityGroup.key,
            g['open'] == true ? g['key'] : 'genel',
          );
          expect(selection.preferredSourceVariant, g['preferredSourceVariant']);

          final exam = ExamBlueprintRegistry.primaryFullExamFor(selection);
          expect(exam.standardDurationMinutes, fixture['durationMinutes']);
          expect(
            exam.extraMinutesFor(selection, applyExtraTime: true),
            g['extraMinutes'],
          );
          expect(
            exam.resolveDuration(selection, applyExtraTime: true).inMinutes,
            g['durationWithExtraTime'],
          );
          expect(exam.extraMinutesFor(selection, applyExtraTime: false), 0);
        });
      }

      test('Kısa denemede ek süre soru sayısıyla orantılı (TASK-203)', () {
        for (final c
            in (fixture['branchExtraMinutes'] as List)
                .cast<Map<String, dynamic>>()) {
          expect(
            MockExamBlueprint.proportionalExtraMinutes(
              c['fullExtraMinutes'] as int,
              c['questions'] as int,
            ),
            c['extraMinutes'],
            reason: '$c',
          );
        }
        const selection = ExamSelection.ekpss(
          disabilityGroup: DisabilityGroup.isitme2,
          includeExtraTime: true,
        );
        final guncel = CurriculumRegistry.resolve(selection).activeLessons
            .firstWhere((l) => l.id == 'guncel');
        final branch = BranchMockExamGenerator.buildBlueprint(
          lesson: guncel,
          selection: selection,
        );
        expect(branch.extraMinutesFor(selection), 2);
        expect(
          branch.badgeLabel,
          endsWith('${branch.standardDurationMinutes + 2} dk'),
        );
      });

      test('Deneme bölümleri resmî ders dağılımıyla aynı', () {
        final exam = ExamBlueprintRegistry.primaryFullExamFor(
          const ExamSelection.ekpss(),
        );
        expect([
          for (final s in exam.sections)
            {
              'lesson': s.lesson,
              'questions': s.questionCount,
              if (s.topicGroups.isNotEmpty)
                'topicGroups': [
                  for (final t in s.topicGroups)
                    {'topics': t.topics, 'questions': t.count},
                ],
            },
        ], fixture['sections']);
      });

      test('Deneme resmî dağılımla eksiksiz üretilir', () async {
        final sections = (fixture['sections'] as List)
            .cast<Map<String, dynamic>>();
        final topics = <(String, String)>[
          for (final s in sections)
            if (s['topicGroups'] == null)
              (s['lesson'] as String, 'Genel')
            else
              for (final t
                  in (s['topicGroups'] as List).cast<Map<String, dynamic>>())
                for (final topic in (t['topics'] as List).cast<String>())
                  (s['lesson'] as String, topic),
        ];
        final pool = jsonEncode([
          for (final (lesson, topic) in topics)
            for (var i = 0; i < 30; i++)
              {
                'id': '$lesson-$topic-$i',
                'lesson': lesson,
                'topic': topic,
                'text': 'Soru',
                'options': ['A', 'B', 'C', 'D', 'E'],
                'correctIndex': 0,
                'explanation': '',
                'exam_scopes': ['ekpss_common'],
              },
        ]);
        QuestionRepository.clearCacheForTest();
        final repository = QuestionRepository(assetLoader: (_) async => pool);
        const selection = ExamSelection.ekpss();
        final exam = await repository.generateMockExamFromBlueprint(
          ExamBlueprintRegistry.primaryFullExamFor(selection),
          selection: selection,
        );

        expect(exam.questions, hasLength(60));
        expect(exam.partialSections, isEmpty);
        expect(exam.missingSections, isEmpty);
        for (final s in sections) {
          expect(
            exam.questions.where((q) => q.lesson == s['lesson']),
            hasLength(s['questions'] as int),
          );
          for (final t
              in (s['topicGroups'] as List? ?? const [])
                  .cast<Map<String, dynamic>>()) {
            expect(
              exam.questions.where(
                (q) => (t['topics'] as List).contains(q.topic),
              ),
              hasLength(t['questions'] as int),
            );
          }
        }
      });
    },
  );

  group('Eşleniklik: Sabit deneme (fixed_mock_exam.json, TASK-190)', () {
    final fixture = _loadFixture('fixed_mock_exam.json');
    final exam = fixture['bGroupFixedExam'] as Map<String, dynamic>;

    test('B Grubu sabit deneme şablonu ortak sözleşmeyle aynı', () {
      for (final levelKey in (exam['educationLevels'] as List).cast<String>()) {
        final blueprint = ExamBlueprintRegistry.primaryFullExamFor(
          ExamSelection(
            family: KpssExamFamily.bGrubu,
            educationLevel: EducationLevel.fromKey(levelKey),
          ),
        );
        expect(blueprint.fixedExamId, equals(exam['id']));
        expect(blueprint.title, equals(exam['title']));
        expect(
          blueprint.standardDurationMinutes,
          equals(exam['durationMinutes']),
        );
        expect(blueprint.totalQuestionCount, equals(exam['totalQuestions']));
        expect(blueprint.isProOnly, equals(exam['isProOnly']));
        expect([
          for (final s in blueprint.sections)
            {'id': s.id, 'lesson': s.lesson, 'questionCount': s.questionCount},
        ], equals(exam['sections']));
      }
    });

    for (final c
        in (fixture['parseCases'] as List).cast<Map<String, dynamic>>()) {
      test(c['description'] as String, () {
        final parsed = QuestionRepository.parseFixedMockExamRows(
          c['rows'] as List<dynamic>,
        );
        expect(parsed.map((q) => q.id).toList(), equals(c['expectedIds']));
        expect(
          parsed.map((q) => q.correctIndex).toList(),
          equals(c['expectedCorrectIndexes']),
        );
      });
    }
  });

  group('Eşleniklik: Deneme zor soru tavanı (mock_difficulty_cap.json)', () {
    final fixture = _loadFixture('mock_difficulty_cap.json');
    final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();

    for (final c in cases) {
      test(c['description'] as String, () {
        final input = c['input'] as Map<String, dynamic>;
        final level = EducationLevel.fromKey(input['level'] as String);
        final sectionQuestionCount = input['sectionQuestionCount'] as int;
        final expectedMaxHard = c['expectedMaxHard'] as int?;

        expect(
          maxHardQuestionsForSection(level, sectionQuestionCount),
          equals(expectedMaxHard),
        );
      });
    }
  });

  group('Eşleniklik: Konu Anlatımı (topic_lesson_units.json)', () {
    final fixture = _loadFixture('topic_lesson_units.json');

    final blockCases = (fixture['blockParsingCases'] as List)
        .cast<Map<String, dynamic>>();
    for (final c in blockCases) {
      test(c['description'] as String, () {
        final rawUnit = c['unit'] as Map<String, dynamic>;
        final expected = c['expected'] as Map<String, dynamic>;
        final unit = TopicLessonUnit.fromJson(rawUnit);

        expect(
          unit.blockTypes,
          equals((expected['blockTypes'] as List).cast<String>()),
        );
        expect(unit.checkQuestionCount, equals(expected['checkQuestionCount']));
        // TASK-172: paragraftaki $...$ matematik korunur; figure alt yazısı okunur.
        if (expected['paragraphText'] != null) {
          final paragraph = unit.blocks
              .whereType<TopicLessonParagraphBlock>()
              .first;
          expect(paragraph.text, equals(expected['paragraphText']));
        }
        if (expected['figureCaption'] != null) {
          final figure = unit.blocks.whereType<TopicLessonFigureBlock>().first;
          expect(figure.caption, equals(expected['figureCaption']));
          expect(figure.svg, startsWith('<svg '));
        }
      });
    }

    final checkQuestionCases = (fixture['autoCheckQuestionCases'] as List)
        .cast<Map<String, dynamic>>();
    for (final c in checkQuestionCases) {
      test(c['description'] as String, () {
        final unitOrder = c['unitOrder'] as int;
        final explicitIds = (c['explicitQuestionIds'] as List).cast<String>();
        final rawQuestions = (c['questions'] as List)
            .cast<Map<String, dynamic>>();
        final questions = rawQuestions
            .map(
              (q) => Question(
                id: q['id'] as String,
                lesson: 'Tarih',
                topic: 'İslamiyet Öncesi Türk Tarihi',
                text: 'Soru ${q['id']}',
                options: const ['A', 'B', 'C', 'D', 'E'],
                correctIndex: 0,
                explanation: 'Açıklama',
                difficulty: q['difficulty'].toString(),
                orderIndex: (q['order_index'] as num?)?.toInt(),
              ),
            )
            .toList();

        final selected = TopicLessonDomain.selectCheckQuestions(
          topicQuestions: questions,
          unitOrder: unitOrder,
          explicitQuestionIds: explicitIds,
        );
        expect(
          selected.map((q) => q.id).toList(),
          equals((c['expectedQuestionIds'] as List).cast<String>()),
        );
      });
    }

    final progressCases = (fixture['progressCases'] as List)
        .cast<Map<String, dynamic>>();
    for (final c in progressCases) {
      test(c['description'] as String, () {
        final completedCount = c['completedCount'] as int;
        final totalPublishedCount = c['totalPublishedCount'] as int;
        final expectedPercent = c['expectedPercent'] as int;

        expect(
          TopicLessonDomain.computeProgressPercent(
            completedCount: completedCount,
            totalPublishedCount: totalPublishedCount,
          ),
          equals(expectedPercent),
        );
      });
    }
  });

  group('Eşleniklik: Haftalık lig kademesi (TASK-184)', () {
    final fixture = _loadFixture('league_tier.json');
    final tiers = (fixture['tiers'] as List).cast<Map<String, dynamic>>();
    final cases = (fixture['cases'] as List).cast<Map<String, dynamic>>();

    test('Kademe adları ve eşikleri fixture ile birebir aynı', () {
      expect(
        LeagueTiers.all.map((t) => {'name': t.name, 'minXp': t.minXp}),
        equals(tiers),
      );
      expect(LeagueTiers.defaultTier.name, fixture['defaultTier']);
    });

    for (final c in cases) {
      final totalXp = c['totalXp'] as int;
      final expected = c['expected'] as Map<String, dynamic>;
      test('$totalXp XP → ${expected['tier']}', () {
        final progress = LeagueTiers.progressFor(totalXp);
        expect(LeagueTiers.resolve(totalXp).name, expected['tier']);
        expect(progress.current.name, expected['tier']);
        expect(progress.next?.name, expected['nextTier']);
        expect(progress.xpToNext, expected['xpToNextTier']);
        expect(progress.progressPercent, expected['progressPercent']);
        expect(
          LeagueTiers.hasReached(totalXp, LeagueTiers.silver),
          expected['silverBadgeUnlocked'],
        );
        expect(
          StudyStatsState(totalXp: totalXp).leagueTier,
          expected['tier'],
          reason: 'StudyStatsState.leagueTier ortak kurala bağlı olmalı',
        );
      });
    }
  });

  group('Eşleniklik: XP ödülü ve profil güncelleme tavanı (TASK-186)', () {
    final fixture = _loadFixture('xp_award.json');
    final awardCases = (fixture['award'] as List).cast<Map<String, dynamic>>();
    final capCases = (fixture['profile_update_cap'] as List)
        .cast<Map<String, dynamic>>();

    test('Sabit eşikler ortak sözleşme ile aynı', () {
      expect(maxXpPerProfileUpdate, equals(1800));
      expect(xpForAnswer(isCorrect: true), equals(15));
      expect(xpForAnswer(isCorrect: false), equals(5));
      expect(xpForAnswer(isCorrect: false, isEmpty: true), equals(0));
    });

    for (final c in awardCases) {
      final correct = c['correct'] as int;
      final wrong = c['wrong'] as int;
      final expectedXp = c['xp'] as int;
      test(c['description'] as String, () {
        expect(xpForResult(correct: correct, wrong: wrong), equals(expectedXp));
      });
    }

    for (final c in capCases) {
      final rawXp = c['rawXp'] as int;
      final expectedCapped = c['capped'] as int;
      test(c['description'] as String, () {
        expect(capXpForProfileUpdate(rawXp), equals(expectedCapped));
      });
    }
  });

  group('Eşleniklik: Açılış paketi (sync_bundle.json, TASK-189)', () {
    final fixture = _loadFixture('sync_bundle.json');

    test('Bölüm adları sözleşmeyle aynı', () {
      expect(SyncBundle.sectionNames, fixture['sections']);
    });

    for (final c in (fixture['parse'] as List).cast<Map<String, dynamic>>()) {
      test('Paket · ${c['description']}', () {
        final bundle = SyncBundle.tryParse(c['bundle']);
        final expected = c['expected'] as Map<String, dynamic>?;
        if (expected == null) {
          expect(bundle, isNull);
          return;
        }
        expect(bundle, isNotNull);
        expect(bundle!.presentSections, expected['present']);
        expect(
          bundle.serverTime.toUtc().toIso8601String(),
          expected['serverTime'],
        );
        expect(bundle.activeAttempt != null, expected['hasActiveAttempt']);
      });
    }

    DateTime? dt(Object? v) => v is String ? DateTime.parse(v) : null;

    for (final c
        in (fixture['mistake_merge'] as List).cast<Map<String, dynamic>>()) {
      test('Yanlış birleştirme · ${c['description']}', () {
        final local = c['local'] as Map<String, dynamic>?;
        final cloud = c['cloud'] as Map<String, dynamic>;
        final result = MistakeSyncRules.resolveMistakeMerge(
          local: local == null
              ? null
              : MistakeLeitnerState(
                  box: local['box'] as int,
                  nextReviewAt: dt(local['nextReviewAt'])!,
                  streak: local['streak'] as int,
                ),
          localChangedAt: local == null ? null : dt(local['changedAt']),
          cloud: MistakeLeitnerState(
            box: cloud['review_box'] as int,
            nextReviewAt: dt(cloud['next_review_at'])!,
            streak: cloud['box4_streak'] as int,
          ),
          cloudUpdatedAt: dt(cloud['updated_at']),
        );
        final expected = c['expected'] as Map<String, dynamic>;
        expect(result.source, expected['source']);
        expect(result.state.box, expected['box']);
        expect(
          result.state.nextReviewAt.toUtc().toIso8601String(),
          expected['nextReviewAt'],
        );
        expect(result.state.streak, expected['streak']);
      });
    }

    for (final c
        in (fixture['resolved_removal'] as List).cast<Map<String, dynamic>>()) {
      test('Çözülen yanlış · ${c['description']}', () {
        expect(
          MistakeSyncRules.shouldRemoveResolved(
            localChangedAt: dt(c['localChangedAt']),
            resolvedAt: dt(c['resolvedAt'])!,
          ),
          c['expectedRemove'],
        );
      });
    }
  });

  group('Eşleniklik: Misafir aktarımı (guest_import.json, TASK-189)', () {
    final fixture = _loadFixture('guest_import.json');

    test('Sınırlar sözleşmeyle aynı', () {
      final limits = fixture['limits'] as Map<String, dynamic>;
      expect(GuestImportLimits.sessions, limits['sessions']);
      expect(GuestImportLimits.mistakes, limits['mistakes']);
      expect(GuestImportLimits.flashcardReviews, limits['flashcard_reviews']);
      expect(GuestImportLimits.topicLessons, limits['topic_lessons']);
      expect(GuestImportLimits.xpPer24h, limits['xp_per_24h']);
    });

    List<Map<String, dynamic>> rows(Object? spec, String field) {
      if (spec is! Map) return const [];
      final start = DateTime.parse(spec['start'] as String);
      final step = spec['stepMinutes'] as int;
      return List.generate(
        spec['count'] as int,
        (i) => {
          field: start
              .add(Duration(minutes: step * i))
              .toUtc()
              .toIso8601String(),
        },
      );
    }

    for (final c in (fixture['payload'] as List).cast<Map<String, dynamic>>()) {
      test('Paket · ${c['description']}', () {
        final input = c['input'] as Map<String, dynamic>;
        final payload = GuestImportPayload.build(
          xp: input['xp'] as int,
          sessions: rows(input['sessionDates'], 'completed_at'),
          mistakes: rows(input['mistakeDates'], 'last_wrong_at'),
        );
        final expected = c['expected'] as Map<String, dynamic>;
        expect(payload.xp, expected['xp']);
        expect(payload.sessions.length, expected['sessionCount']);
        expect(payload.mistakes.length, expected['mistakeCount']);
        expect(payload.isEmpty, expected['isEmpty']);
        if (expected['newestSessionAt'] != null) {
          expect(
            DateTime.parse(payload.sessions.first['completed_at'] as String)
                .toUtc()
                .toIso8601String(),
            expected['newestSessionAt'],
          );
          expect(
            DateTime.parse(payload.sessions.last['completed_at'] as String)
                .toUtc()
                .toIso8601String(),
            expected['oldestKeptSessionAt'],
          );
        }
      });
    }
  });

  group('Eşleniklik: Karalama kâğıdı (scratchpad.json)', () {
    final fixture = _loadFixture('scratchpad.json');

    test('Sabitler (ScratchpadSpec)', () {
      final c = fixture['constants'] as Map<String, dynamic>;
      expect(
        ScratchpadSpec.phoneMaxWidth,
        (c['phoneMaxWidth'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.sideBySidePanelRatio,
        (c['sideBySidePanelRatio'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.sideBySidePanelMin,
        (c['sideBySidePanelMin'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.sideBySidePanelMax,
        (c['sideBySidePanelMax'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.stackedPanelRatio,
        (c['stackedPanelRatio'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.stackedPanelMin,
        (c['stackedPanelMin'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.stackedPanelMax,
        (c['stackedPanelMax'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.phoneOverlayRatio,
        (c['phoneOverlayRatio'] as num).toDouble(),
      );
      final penWidths = c['penWidths'] as Map<String, dynamic>;
      expect(ScratchpadSpec.penThin, (penWidths['thin'] as num).toDouble());
      expect(ScratchpadSpec.penMedium, (penWidths['medium'] as num).toDouble());
      expect(ScratchpadSpec.penThick, (penWidths['thick'] as num).toDouble());
      expect(
        ScratchpadSpec.highlighterWidth,
        (c['highlighterWidth'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.highlighterOpacity,
        (c['highlighterOpacity'] as num).toDouble(),
      );
      final eraserSizes = c['eraserSizes'] as Map<String, dynamic>;
      expect(
        ScratchpadSpec.eraserSmall,
        (eraserSizes['small'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.eraserLarge,
        (eraserSizes['large'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.strokeEraserRadius,
        (c['strokeEraserRadius'] as num).toDouble(),
      );
      expect(ScratchpadSpec.maxPagesPerQuestion, c['maxPagesPerQuestion']);
      expect(ScratchpadSpec.maxUndoPerPage, c['maxUndoPerPage']);
      expect(
        ScratchpadSpec.minPointDistance,
        (c['minPointDistance'] as num).toDouble(),
      );
      expect(ScratchpadSpec.gridSpacing, (c['gridSpacing'] as num).toDouble());
      expect(
        ScratchpadSpec.ruledSpacing,
        (c['ruledSpacing'] as num).toDouble(),
      );
      expect(
        ScratchpadSpec.eligibleLessons,
        (c['eligibleLessons'] as List).cast<String>(),
      );
    });

    for (final c in (fixture['layout'] as List).cast<Map<String, dynamic>>()) {
      test('Düzen · ${c['width']}x${c['height']} → ${c['expected']}', () {
        final actual = ScratchpadRules.resolveLayout(
          (c['width'] as num).toDouble(),
          (c['height'] as num).toDouble(),
        );
        expect(actual.name, c['expected']);
      });
    }

    for (final c
        in (fixture['panelSizes'] as List).cast<Map<String, dynamic>>()) {
      test('Panel ölçüsü · ${c['fn']}(${c['input']})', () {
        final input = (c['input'] as num).toDouble();
        final actual = switch (c['fn'] as String) {
          'sideBySidePanelWidth' => ScratchpadRules.sideBySidePanelWidth(input),
          'stackedPanelHeight' => ScratchpadRules.stackedPanelHeight(input),
          'phoneOverlayMaxHeight' => ScratchpadRules.phoneOverlayMaxHeight(
            input,
          ),
          final other => throw ArgumentError(
            'Bilinmeyen panelSizes fn: $other',
          ),
        };
        expect(actual, (c['expected'] as num).toDouble());
      });
    }

    for (final c
        in (fixture['eligibility'] as List).cast<Map<String, dynamic>>()) {
      test(
        'Uygunluk · "${c['lesson']}" (figure=${c['hasFigure']}) → ${c['expected']}',
        () {
          final actual = ScratchpadRules.isEligible(
            lesson: c['lesson'] as String,
            hasFigure: c['hasFigure'] as bool,
          );
          expect(actual, c['expected']);
        },
      );
    }

    for (final c
        in (fixture['visibility'] as List).cast<Map<String, dynamic>>()) {
      test(
        'Görünürlük · intent=${c['intent']}, auto=${c['autoOpen']}, eligible=${c['eligible']}, layout=${c['layout']}',
        () {
          final actual = ScratchpadRules.shouldShow(
            intent: ScratchpadIntent.values.byName(c['intent'] as String),
            autoOpen: c['autoOpen'] as bool,
            eligible: c['eligible'] as bool,
            layout: ScratchpadLayout.values.byName(c['layout'] as String),
          );
          expect(actual, c['expected']);
        },
      );
    }

    for (final c
        in (fixture['eraserHit'] as List).cast<Map<String, dynamic>>()) {
      test('Silgi isabet · ${c['name']}', () {
        final points = [
          for (final p in (c['points'] as List))
            Offset(
              ((p as List)[0] as num).toDouble(),
              (p[1] as num).toDouble(),
            ),
        ];
        final centerList = c['center'] as List;
        final center = Offset(
          (centerList[0] as num).toDouble(),
          (centerList[1] as num).toDouble(),
        );
        final actual = ScratchpadRules.strokeHitByEraser(
          points: points,
          strokeWidth: (c['strokeWidth'] as num).toDouble(),
          center: center,
          radius: (c['radius'] as num).toDouble(),
        );
        expect(actual, c['expected']);
      });
    }

    for (final c
        in (fixture['appendPoint'] as List).cast<Map<String, dynamic>>()) {
      test('Nokta filtresi · ${c['last']} → ${c['next']}', () {
        final lastList = c['last'] as List;
        final nextList = c['next'] as List;
        final actual = ScratchpadRules.shouldAppendPoint(
          Offset(
            (lastList[0] as num).toDouble(),
            (lastList[1] as num).toDouble(),
          ),
          Offset(
            (nextList[0] as num).toDouble(),
            (nextList[1] as num).toDouble(),
          ),
        );
        expect(actual, c['expected']);
      });
    }

    for (final c in (fixture['prefs'] as List).cast<Map<String, dynamic>>()) {
      test('Tercih · ${c['name']}', () {
        final parsed = ScratchpadPrefs.parse(c['raw'] as String?);
        expect(parsed.toJson(), c['expected']);
      });
    }

    for (final c
        in (fixture['documentSequences'] as List)
            .cast<Map<String, dynamic>>()) {
      test('Belge dizisi · ${c['name']}', () {
        final doc = ScratchpadDocument('q');
        ScratchStroke makeStroke(String id) => ScratchStroke(
          id: id,
          tool: ScratchTool.pen,
          ink: ScratchInk.ink,
          width: ScratchpadSpec.penMedium,
          points: const [Offset.zero, Offset(10, 10)],
        );

        for (final op in (c['ops'] as List).cast<Map<String, dynamic>>()) {
          switch (op['op'] as String) {
            case 'add':
              doc.currentPage.addStroke(makeStroke(op['id'] as String));
            case 'addMany':
              final prefix = op['prefix'] as String;
              final count = op['count'] as int;
              for (var i = 1; i <= count; i++) {
                doc.currentPage.addStroke(makeStroke('$prefix$i'));
              }
            case 'undo':
              doc.currentPage.undo();
            case 'undoMany':
              final count = op['count'] as int;
              for (var i = 0; i < count; i++) {
                doc.currentPage.undo();
              }
            case 'redo':
              doc.currentPage.redo();
            case 'clear':
              doc.currentPage.clear();
            case 'erase':
              doc.currentPage.removeStrokes(
                (op['ids'] as List).cast<String>().toSet(),
              );
            case 'addPage':
              doc.addPage();
            case 'goToPage':
              doc.goToPage(op['index'] as int);
            default:
              throw ArgumentError('Bilinmeyen op: ${op['op']}');
          }
        }

        final expected = c['expected'] as Map<String, dynamic>;
        expect([
          for (final s in doc.currentPage.strokes) s.id,
        ], expected['strokeIds']);
        expect(doc.currentPage.canUndo, expected['canUndo']);
        expect(doc.currentPage.canRedo, expected['canRedo']);
        expect(doc.pages.length, expected['pageCount']);
        expect(doc.currentPageIndex, expected['currentPageIndex']);
        expect(doc.canAddPage, expected['canAddPage']);
      });
    }
  });

  group('Eşleniklik: Kademeli reklam politikası (ad_policy.json)', () {
    final fixture = _loadFixture('ad_policy.json');
    final defaultConfigMap = Map<String, dynamic>.from(
      fixture['default_config'] as Map,
    );
    final fixtureConfigMap = Map<String, dynamic>.from(
      fixture['fixture_config'] as Map,
    );
    final baseInputMap = Map<String, dynamic>.from(
      fixture['base_input'] as Map,
    );

    test('Varsayılan sabit (AdPolicyConfig.defaults) == default_config', () {
      expect(AdPolicyConfig.defaults.toJson(), equals(defaultConfigMap));
    });

    Map<String, dynamic> deepMerge(
      Map<String, dynamic> base,
      Map<String, dynamic>? override,
    ) {
      if (override == null) return Map<String, dynamic>.from(base);
      final merged = Map<String, dynamic>.from(base);
      for (final entry in override.entries) {
        final existing = merged[entry.key];
        if (existing is Map && entry.value is Map) {
          merged[entry.key] = deepMerge(
            Map<String, dynamic>.from(existing),
            Map<String, dynamic>.from(entry.value as Map),
          );
        } else {
          merged[entry.key] = entry.value;
        }
      }
      return merged;
    }

    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'] as String, () {
        final useDefaultConfig = c['useDefaultConfig'] == true;
        final caseConfig = c['config'] is Map
            ? Map<String, dynamic>.from(c['config'] as Map)
            : null;
        final effectiveConfigMap = useDefaultConfig
            ? deepMerge(defaultConfigMap, caseConfig)
            : deepMerge(
                deepMerge(defaultConfigMap, fixtureConfigMap),
                caseConfig,
              );

        final caseInput = c['input'] is Map
            ? Map<String, dynamic>.from(c['input'] as Map)
            : null;
        final effectiveInputMap = Map<String, dynamic>.from(baseInputMap);
        if (caseInput != null) {
          effectiveInputMap.addAll(caseInput);
        }

        final config = AdPolicyConfig.fromJson(effectiveConfigMap);
        final input = AdPolicyInput.fromJson(effectiveInputMap);
        final decision = resolveAdPolicy(input, config);
        final expected = c['expected'] as Map<String, dynamic>;

        expect(decision.phase.wireName, expected['phase']);
        expect(decision.quotaExhausted, expected['quotaExhausted']);
        expect(decision.quotaOffer.wireName, expected['quotaOffer']);
        expect(decision.rewardedRemaining, expected['rewardedRemaining']);
        expect(decision.interstitialShow, expected['interstitialShow']);
        expect(decision.interstitialReason, expected['interstitialReason']);
      });
    }
  });

  group('Eşleniklik: Başarım rozetleri (achievements.json)', () {
    final fx = _loadFixture('achievements.json');
    final catalog = (fx['catalog'] as List).cast<Map<String, dynamic>>();
    final cases = (fx['cases'] as List).cast<Map<String, dynamic>>();

    test('katalog kimlikleri, sırası ve kademeleri ortak sözleşmeyle aynı', () {
      final badges = AchievementBadge.evaluate(const AchievementInput());
      expect(badges.map((b) => b.id).toList(), [
        for (final c in catalog) c['id'] as String,
      ]);
      expect(badges.map((b) => b.tier?.name).toList(), [
        for (final c in catalog) c['tier'] as String?,
      ]);
    });

    for (final c in cases) {
      test(c['name'] as String, () {
        final i = c['input'] as Map<String, dynamic>;
        final input = AchievementInput(
          totalSolved: i['totalSolved'] as int,
          totalCorrect: i['totalCorrect'] as int,
          streakDays: i['streakDays'] as int,
          lessonSolved: (i['lessonSolved'] as Map<String, dynamic>).map(
            (k, v) => MapEntry(k, v as int),
          ),
          totalXp: i['totalXp'] as int,
          hasNightStudy: i['hasNightStudy'] as bool,
          hasEarlyStudy: i['hasEarlyStudy'] as bool,
          hasAnySession: i['hasAnySession'] as bool,
          mockExamCount: i['mockExamCount'] as int,
          flashcardsReviewed: i['flashcardsReviewed'] as int,
          mistakesResolved: i['mistakesResolved'] as int,
        );
        final unlocked = AchievementBadge.evaluate(input)
            .where((b) => b.isUnlocked)
            .map((b) => b.id)
            .toList();
        expect(unlocked, (c['expectedUnlocked'] as List).cast<String>());
      });
    }
  });

  group('Eşleniklik: Ders ustalık etiketi (lesson_mastery.json)', () {
    final fx = _loadFixture('lesson_mastery.json');
    for (final c in (fx['cases'] as List).cast<Map<String, dynamic>>()) {
      final solved = c['solved'] as int;
      final correct = c['correct'] as int;
      test('$solved soru / $correct doğru → ${c['expected']}', () {
        final summary = ScopedStatsSummary(
          examScope: null,
          totalSolved: solved,
          totalCorrect: correct,
          totalWrong: solved - correct,
          wrongByLesson: const {},
          solvedByLesson: {'Tarih': solved},
          correctByLesson: {'Tarih': correct},
          sessions: const [],
        );
        expect(summary.lessonMasteryLabel('Tarih'), c['expected']);
      });
    }
  });
}
