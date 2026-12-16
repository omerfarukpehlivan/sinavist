import 'dart:async' show StreamSubscription, unawaited;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/core/config/supabase_config.dart';
import 'package:sinavist/core/services/ad_policy_notifier.dart';
import 'package:sinavist/core/legal/legal_documents.dart';
import 'package:sinavist/core/services/local_storage_service.dart';
import 'package:sinavist/core/utils/uuid_v4.dart';
import 'package:sinavist/features/auth/data/apple_token_revocation.dart';
import 'package:sinavist/features/flashcards/data/flashcard_review_repository.dart';
import 'package:sinavist/features/mistakes/data/mistake_repository.dart';
import 'package:sinavist/features/planner/data/study_planner_notifier.dart';
import 'package:sinavist/features/profile/data/user_preferences_notifier.dart';
import 'package:sinavist/features/stats/data/cloud_sync_repository.dart';
import 'package:sinavist/features/stats/data/guest_import_payload.dart';
import 'package:sinavist/features/stats/data/models/sync_bundle.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/features/stats/data/sync_bundle_store.dart';
import 'package:sinavist/features/topic_lessons/data/topic_lesson_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Girilen e-posta veya kullanıcı adını Supabase auth ile uyumlu e-posta formatına dönüştürür.
///
/// Web/Angular Karşılığı:
/// Auth normalizer pipe/utility. Eğer aday '@' içermeyen bir rumuz girdiyse
/// arka planda '@kadro.internal' sanal alan adı eklenerek standart Supabase e-postası üretilir.
String _normalizeIdentifier(String identifier) {
  final trimmed = identifier.trim().toLowerCase();
  if (trimmed.contains('@')) {
    return trimmed;
  }
  return '$trimmed@kadro.internal';
}

/// Kullanıcı kimlik doğrulama durumu.
///
/// Web/Angular karşılığı: AuthState (CurrentUser, Tokens, Loading, Error).
class AuthUserState {
  final bool isAuthenticated;
  final String? userId;
  final String? email;
  final String displayName;
  final bool isLoading;

  /// Giriş sonrası bulut tercihleri ve plan senkronizasyonu sürerken true olur.
  ///
  /// Web/Angular karşılığı: Route Guard / App Initializer hydration flag.
  final bool isHydrating;
  final String? errorMessage;

  const AuthUserState({
    this.isAuthenticated = false,
    this.userId,
    this.email,
    this.displayName = 'Memur Adayı',
    this.isLoading = false,
    this.isHydrating = false,
    this.errorMessage,
  });

  AuthUserState copyWith({
    bool? isAuthenticated,
    String? userId,
    String? email,
    String? displayName,
    bool? isLoading,
    bool? isHydrating,
    String? errorMessage,
  }) {
    return AuthUserState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      isLoading: isLoading ?? this.isLoading,
      isHydrating: isHydrating ?? this.isHydrating,
      errorMessage: errorMessage,
    );
  }
}

/// Supabase Auth ve yerel oturum durum yöneticisi.
///
/// Web/Angular karşılığı: AuthService / AuthStore (Supabase Auth Wrapper).
class AuthNotifier extends Notifier<AuthUserState> {
  StreamSubscription<AuthState>? _authSubscription;
  Future<void>? _activeHydration;

  /// Yeni cihazda veya ilk oturum açılışında tüm bulut verilerini (tercihler,
  /// XP/seri, çalışma planı ve yanlış defteri) yerel state ile birleştirir.
  ///
  /// [freshSignIn] `true` ise (kullanıcı az önce giriş yaptı) önce misafir
  /// verisi hesaba aktarılır ve tam paket istenir; uygulama yeniden açıldığında
  /// (`false`) yalnızca son paketten beri değişenler istenir (`TASK-189`).
  Future<void> _hydrateAllFromCloud({bool freshSignIn = false}) {
    final existing = _activeHydration;
    if (existing != null) return existing;

    final future = _runHydrationSequence(freshSignIn: freshSignIn);
    _activeHydration = future;
    return future;
  }

  Future<void> _runHydrationSequence({required bool freshSignIn}) async {
    if (!ref.mounted) return;
    state = state.copyWith(isHydrating: true);
    const store = SyncBundleStore();
    final userId = SupabaseConfig.clientOrNull?.auth.currentUser?.id;
    SyncBundle? bundle;
    try {
      final accountKey = state.email ?? state.userId;

      // 0. Misafirken biriken ilerleme hesaba aktarılır (import_guest_progress),
      // ardından 8–12 sıralı istek yerine tek açılış paketi (get_sync_bundle) çekilir.
      // Paket alınamazsa (RPC yok / ağ hatası) aşağıdaki adımlar eski yoldan,
      // tablo tablo yükler.
      if (userId != null) {
        try {
          await _importGuestProgress(userId, freshSignIn: freshSignIn);
        } catch (e) {
          debugPrint('Misafir aktarımı hatası: $e');
        }
        if (!ref.mounted) return;
        final since = freshSignIn ? null : await store.loadSince(userId);
        bundle = await const CloudSyncRepository().fetchSyncBundle(
          since: since,
        );
        if (!ref.mounted) return;
      }
      CloudSyncRepository.useBundle(bundle);
      final activeBundle = bundle;
      bool changed(List<String> sections) =>
          activeBundle == null || sections.any(activeBundle.has);

      // 1. Önce kullanıcı tercihleri çekilir: hasCompletedOnboarding, targetExam,
      // studyProgramPace ve focusLesson netleşmeden plan üretilmemelidir.
      if (changed(const ['profile'])) {
        try {
          await ref
              .read(userPreferencesProvider.notifier)
              .loadFromCloud(accountKey: accountKey);
        } catch (_) {}
        if (!ref.mounted) return;
      }

      // 1b. Kademeli reklam durumu ve yapılandırması açılış paketinden uygulanır (TASK-193).
      if (activeBundle != null) {
        try {
          ref.read(adPolicyProvider.notifier).applyFromSyncBundle(activeBundle);
        } catch (_) {}
      }

      // 2. İstatistik ve günlük soru kotası bulutla eşitlenir.
      if (changed(const ['profile', 'sessions', 'mastery'])) {
        try {
          await ref
              .read(studyStatsProvider.notifier)
              .loadFromCloud(accountKey: accountKey);
        } catch (_) {}
        if (!ref.mounted) return;
      }

      // 3. Planlayıcı görevleri tercihlerle sıralı ve tutarlı biçimde yüklenir.
      ref.read(studyPlannerProvider.notifier).setAccountKey(accountKey);
      if (changed(const ['planner'])) {
        try {
          await ref
              .read(studyPlannerProvider.notifier)
              .loadTasksFromCloud(accountKey: accountKey);
        } catch (_) {}
        if (!ref.mounted) return;
      } else {
        try {
          await ref
              .read(studyPlannerProvider.notifier)
              .syncAccountKeyAndReloadLocal(accountKey);
        } catch (_) {}
        if (!ref.mounted) return;
      }

      // 4. Hata defteri, bilgi kartı Leitner tekrarları ve konu anlatımı ilerlemesi buluttan eşitlenir.
      try {
        if (changed(const ['mistakes'])) {
          await const MistakeRepository().hydrateFromCloud();
        }
        if (changed(const ['flashcard_reviews'])) {
          final activeScope = ref
              .read(userPreferencesProvider)
              .examSelection
              .scopeKey;
          await const FlashcardReviewRepository().hydrateFromCloud(activeScope);
        }
        if (changed(const ['topic_lesson_progress'])) {
          await const TopicLessonProgressRepository().hydrateFromCloud();
          if (ref.mounted) {
            ref.read(topicLessonProgressProvider.notifier).refresh();
          }
        }
      } catch (_) {}

      // Bir sonraki açılışta yalnızca bu andan beri değişenler istensin.
      if (bundle != null && userId != null) {
        await store.saveSince(userId, bundle.serverTime);
      }
    } finally {
      CloudSyncRepository.useBundle(null);
      _activeHydration = null;
      if (ref.mounted) {
        state = state.copyWith(isHydrating: false);
      }
    }
  }

  /// Misafirken biriken oturum, yanlış, kart tekrarı, konu anlatımı ve XP'yi
  /// `import_guest_progress` RPC'si ile hesaba aktarır (`TASK-189`).
  ///
  /// Paket önce diske yazılır (import_id ile); ağ hatasında bir sonraki açılışta
  /// aynı id ile yeniden gönderilir ve sunucu ikinci kez uygulamaz. Başarıdan
  /// sonra hesap için "aktarıldı" işareti konur; çıkışa kadar tekrar aktarılmaz.
  Future<void> _importGuestProgress(
    String userId, {
    required bool freshSignIn,
  }) async {
    const store = SyncBundleStore();
    var payload = await store.loadPendingImport(userId);
    if (payload == null) {
      if (!freshSignIn || await store.isImportDone(userId)) return;
      final built = _buildGuestImportPayload();
      if (built.isEmpty) {
        await store.markImportDone(userId);
        return;
      }
      payload = built.toJson(generateUuidV4());
      await store.savePendingImport(userId, payload);
    }
    final result = await const CloudSyncRepository().importGuestProgress(
      payload,
    );
    if (result == null) return; // geçici hata → sonra yeniden denenir
    await store.clearPendingImport();
    await store.markImportDone(userId);
  }

  /// Cihazdaki misafir verisinden aktarım paketini kurar.
  GuestImportPayload _buildGuestImportPayload() {
    final stats = ref.read(studyStatsProvider);
    return GuestImportPayload.build(
      xp: stats.totalXp,
      sessions: stats.sessionHistory
          .map(
            (s) => <String, dynamic>{
              'id': s.id.isNotEmpty
                  ? s.id
                  : '${s.title}_${s.completedAt.toIso8601String()}',
              'exam_scope': s.examScope,
              'session_title': s.title,
              'lesson': s.lesson,
              'total_questions': s.totalQuestions,
              'correct_count': s.correctCount,
              'wrong_count': s.wrongCount,
              'empty_count': s.emptyCount,
              'net_score': s.netScore,
              'duration_seconds': s.durationSeconds,
              'completed_at': s.completedAt.toUtc().toIso8601String(),
            },
          )
          .toList(),
      mistakes: const MistakeRepository().exportForGuestImport(),
      adState: ref.read(adPolicyProvider.notifier).exportGuestAdState(),
      flashcardReviews: const FlashcardReviewRepository().allProgress
          .map(
            (p) => <String, dynamic>{
              'card_id': p.cardId,
              'exam_scope': p.examScope,
              'review_box': p.reviewBox,
              'next_review_at': p.nextReviewAt.toUtc().toIso8601String(),
              'last_reviewed_at': p.lastReviewedAt?.toUtc().toIso8601String(),
              'box4_streak': p.box4ConsecutiveCorrect,
              'is_graduated': p.isGraduated,
            },
          )
          .toList(),
      topicLessons: const TopicLessonProgressRepository().allProgress.values
          .map(
            (p) => <String, dynamic>{
              'unit_id': p.unitId,
              'exam_scope': p.examScope,
              'completed_at': p.completedAt?.toUtc().toIso8601String(),
              'last_opened_at': p.lastOpenedAt.toUtc().toIso8601String(),
            },
          )
          .toList(),
    );
  }

  @override
  AuthUserState build() {
    final client = SupabaseConfig.clientOrNull;

    if (client != null && _authSubscription == null) {
      _authSubscription = client.auth.onAuthStateChange.listen((data) {
        if (!ref.mounted) return;
        final user = data.session?.user;
        if (user != null) {
          final shouldHydrate =
              data.event == AuthChangeEvent.signedIn ||
              data.event == AuthChangeEvent.initialSession;
          state = state.copyWith(
            isAuthenticated: true,
            isHydrating: shouldHydrate ? true : state.isHydrating,
            userId: user.id,
            email: user.email,
            displayName:
                user.userMetadata?['display_name'] as String? ??
                user.userMetadata?['full_name'] as String? ??
                (user.email?.split('@').first ?? 'Memur Adayı'),
            isLoading: shouldHydrate ? state.isLoading : false,
            errorMessage: null,
          );
          if (data.event == AuthChangeEvent.signedIn && data.session != null) {
            unawaited(
              AppleTokenRevocation.storeRefreshToken(client, data.session!),
            );
          }
          if (shouldHydrate) {
            unawaited(
              _hydrateAllFromCloud(
                freshSignIn: data.event == AuthChangeEvent.signedIn,
              ),
            );
          }
        } else if (data.event == AuthChangeEvent.signedOut) {
          _activeHydration = null;
          state = const AuthUserState();
          ref.read(studyStatsProvider.notifier).reset();
          ref.read(userPreferencesProvider.notifier).reset();
          ref.read(studyPlannerProvider.notifier).reset();
          const MistakeRepository().clearLocal();
          const FlashcardReviewRepository().clearLocal();
          const TopicLessonProgressRepository().clearLocal();
          ref.read(topicLessonProgressProvider.notifier).refresh();
        }
      });

      ref.onDispose(() {
        _authSubscription?.cancel();
        _authSubscription = null;
      });
    }

    final user = client?.auth.currentUser;
    if (user != null) {
      Future.microtask(() => _hydrateAllFromCloud());
      return AuthUserState(
        isAuthenticated: true,
        isHydrating: true,
        userId: user.id,
        email: user.email,
        displayName:
            user.userMetadata?['display_name'] as String? ??
            user.userMetadata?['full_name'] as String? ??
            'Memur Adayı',
      );
    }
    return const AuthUserState();
  }

  /// E-posta veya kullanıcı adı ve şifre ile giriş yapar.
  ///
  /// Web/Angular Karşılığı:
  /// `authService.login(credentials)` — Kullanıcı adı veya e-posta destekler.
  Future<bool> signIn({
    String? emailOrUsername,
    String? email,
    required String password,
  }) async {
    final rawIdentifier = emailOrUsername ?? email ?? '';
    final effectiveEmail = _normalizeIdentifier(rawIdentifier);

    state = state.copyWith(isLoading: true, errorMessage: null);

    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      if (!SupabaseConfig.isFlutterTest) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
        );
        return false;
      }
      // Yalnızca otomatik test ortamı (FLUTTER_TEST) için yerel oturum stub'ı
      if (rawIdentifier.trim().isNotEmpty && password.length >= 6) {
        final displayName = rawIdentifier.contains('@')
            ? rawIdentifier.trim().split('@').first
            : rawIdentifier.trim();

        state = state.copyWith(
          isAuthenticated: true,
          isHydrating: true,
          userId: 'demo_user',
          email: effectiveEmail,
          displayName: displayName,
        );
        await _hydrateAllFromCloud(freshSignIn: true);
        if (ref.mounted) {
          state = state.copyWith(isLoading: false);
        }
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Geçersiz e-posta/kullanıcı adı veya şifre (en az 6 karakter).',
        );
        return false;
      }
    }

    try {
      final response = await client.auth.signInWithPassword(
        email: effectiveEmail,
        password: password,
      );
      if (!ref.mounted) return false;
      final user = response.user;
      if (user != null) {
        state = state.copyWith(
          isAuthenticated: true,
          isHydrating: true,
          userId: user.id,
          email: user.email,
          displayName:
              user.userMetadata?['display_name'] as String? ??
              (user.email?.split('@').first ?? 'Memur Adayı'),
        );
        await _hydrateAllFromCloud(freshSignIn: true);
        if (ref.mounted) {
          state = state.copyWith(isLoading: false);
        }
        return true;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Giriş yapılamadı, lütfen bilgilerinizi kontrol edin.',
      );
      return false;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Giriş hatası: ${e.toString()}',
      );
      return false;
    }
  }

  /// Yeni kullanıcı kaydı oluşturur (E-posta veya kullanıcı adı ile).
  ///
  /// Web/Angular Karşılığı:
  /// `authService.register(userData)`
  Future<bool> signUp({
    String? emailOrUsername,
    String? email,
    required String password,
    String displayName = '',
  }) async {
    final rawIdentifier = (emailOrUsername ?? email ?? '').trim();
    final effectiveEmail = _normalizeIdentifier(rawIdentifier);
    final effectiveDisplayName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : (rawIdentifier.contains('@')
              ? rawIdentifier.split('@').first
              : rawIdentifier);

    state = state.copyWith(isLoading: true, errorMessage: null);

    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      if (!SupabaseConfig.isFlutterTest) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
        );
        return false;
      }
      state = state.copyWith(
        isAuthenticated: true,
        isHydrating: true,
        userId: 'demo_user',
        email: effectiveEmail,
        displayName: effectiveDisplayName,
      );
      await _hydrateAllFromCloud(freshSignIn: true);
      if (ref.mounted) {
        state = state.copyWith(isLoading: false);
      }
      return true;
    }

    try {
      final response = await client.auth.signUp(
        email: effectiveEmail,
        password: password,
        data: {'display_name': effectiveDisplayName},
      );
      if (!ref.mounted) return false;
      final user = response.user;
      if (user != null) {
        state = state.copyWith(
          isAuthenticated: true,
          isHydrating: true,
          userId: user.id,
          email: user.email,
          displayName: effectiveDisplayName,
        );
        await _hydrateAllFromCloud(freshSignIn: true);
        if (ref.mounted) {
          state = state.copyWith(isLoading: false);
        }
        return true;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Kayıt başarısız oldu.',
      );
      return false;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Kayıt hatası: ${e.toString()}',
      );
      return false;
    }
  }

  /// Google OAuth ile tek tıkla oturum açar.
  ///
  /// Web/Angular Karşılığı:
  /// `authService.loginWithGoogle()` — Supabase OAuth 2.0 flow.
  Future<bool> signInWithGoogle() async {
    // Web istemci kimliği tanımlıysa yerel hesap seçici (uygulamadan çıkmadan);
    // tanımlı değilse (test/demo) eski tarayıcı tabanlı OAuth akışı.
    if (SupabaseConfig.clientOrNull != null && _googleWebClientId.isNotEmpty) {
      return _signInWithGoogleNative();
    }
    return _signInWithOAuth(
      provider: OAuthProvider.google,
      providerLabel: 'Google',
      demoUserId: 'google_demo_user',
      demoEmail: 'demo_kpss@gmail.com',
    );
  }

  /// Google Cloud "Web application" istemci kimliği (`serverClientId`). Google'ın
  /// verdiği kimlik jetonunun hedef kitlesi budur; Supabase aynı kimliği Google
  /// sağlayıcı ayarında "Client ID" olarak tanır. Herkese açık istemci kimliği
  /// olduğu için varsayılan değerle yerel derlemelerde de native seçici açılır.
  static const String _googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '1070960873154-1hkvvhe9i7r5c58ol522jnafrdc3qhsh.apps.googleusercontent.com',
  );

  /// iOS OAuth istemci kimliği (Android'de gerekmez).
  static const String _googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
  );

  static Future<void>? _googleInit;

  /// Yerel Google hesap seçicisi + Supabase `signInWithIdToken`.
  /// Tarayıcıya çıkılmaz, yönlendirme olmaz; kullanıcı uygulamada kalır.
  ///
  /// Web/Angular Karşılığı: Google Identity Services "One Tap" ile alınan
  /// `credential` jetonunu backend'e `signInWithIdToken` olarak vermek.
  Future<bool> _signInWithGoogleNative() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      state = state.copyWith(isLoading: false);
      return false;
    }
    try {
      final signIn = GoogleSignIn.instance;
      _googleInit ??= signIn.initialize(
        serverClientId: _googleWebClientId,
        clientId: _googleIosClientId.isEmpty ? null : _googleIosClientId,
      );
      try {
        await _googleInit;
      } catch (_) {
        // Başarısız başlatma önbellekte kilitli kalmasın; sonraki denemede tekrar denensin.
        _googleInit = null;
        rethrow;
      }
      final account = await signIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthException('Google kimlik jetonu alınamadı.');
      }
      await client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      if (!ref.mounted) return true;
      state = state.copyWith(isLoading: false);
      return true;
    } on GoogleSignInException catch (e, st) {
      if (!ref.mounted) return false;
      // Kullanıcı pencereyi kapattıysa hata göstermeyiz.
      final cancelled =
          e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted;
      if (!cancelled) {
        unawaited(Sentry.captureException(e, stackTrace: st));
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: cancelled
            ? null
            : 'Google ile giriş hatası (${e.code.name}): ${e.description ?? e.code.name}',
      );
      return false;
    } catch (e, st) {
      unawaited(Sentry.captureException(e, stackTrace: st));
      if (!ref.mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Google ile giriş hatası: ${e.toString()}',
      );
      return false;
    }
  }

  /// Apple ile oturum açar (TASK-188).
  ///
  /// App Store kuralı 4.8: Google ile giriş sunan uygulama Apple ile girişi de
  /// sunmalıdır. Android, iOS ve web aynı Supabase OAuth akışını kullanır; böylece
  /// iPhone'da Apple ile açılan hesap Android tablette ve web'de de aynı düğmeyle açılır.
  /// Ad bilgisi Apple'ın ilk girişte verdiği `full_name` alanından okunur.
  ///
  /// Web/Angular Karşılığı: `authService.loginWithApple()`.
  Future<bool> signInWithApple() => _signInWithOAuth(
    provider: OAuthProvider.apple,
    providerLabel: 'Apple',
    demoUserId: 'apple_demo_user',
    demoEmail: 'demo_kpss@privaterelay.appleid.com',
  );

  /// Google ve Apple için ortak Supabase OAuth akışı. İstemci yoksa (test /
  /// demo modu) yerel bir demo oturumu açar.
  Future<bool> _signInWithOAuth({
    required OAuthProvider provider,
    required String providerLabel,
    required String demoUserId,
    required String demoEmail,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      if (!SupabaseConfig.isFlutterTest) {
        state = state.copyWith(
          isLoading: false,
          errorMessage:
              'Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
        );
        return false;
      }
      // Yalnızca otomatik test ortamı (FLUTTER_TEST) için yerel oturum stub'ı
      state = state.copyWith(
        isAuthenticated: true,
        isHydrating: true,
        userId: demoUserId,
        email: demoEmail,
        displayName: '$providerLabel ile Giriş Yapan Aday',
      );
      await _hydrateAllFromCloud(freshSignIn: true);
      if (ref.mounted) {
        state = state.copyWith(isLoading: false);
      }
      return true;
    }
    try {
      final res = await client.auth.signInWithOAuth(
        provider,
        redirectTo: 'com.sinavist.app://login-callback',
        queryParams: provider == OAuthProvider.google
            ? const {'prompt': 'select_account'}
            : null,
      );
      if (!ref.mounted) return res;
      state = state.copyWith(isLoading: false);
      return res;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: '$providerLabel ile giriş hatası: ${e.toString()}',
      );
      return false;
    }
  }

  /// Şifre sıfırlama e-postası gönderir.
  ///
  /// Web/Angular Karşılığı:
  /// `authService.requestPasswordReset(email)`.
  Future<bool> sendPasswordResetEmail(String email) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return true; // Demo fallback
    try {
      await client.auth.resetPasswordForEmail(email.trim());
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        errorMessage:
            'Şifre sıfırlama bağlantısı gönderilemedi: ${e.toString()}',
      );
      return false;
    }
  }

  /// Oturumu kapatır ve yerel state ile kullanıcı cache'ini temizler.
  Future<void> signOut() async {
    _activeHydration = null;
    final accountKey = state.email ?? state.userId;
    try {
      await const SyncBundleStore().clearForSignOut(
        SupabaseConfig.clientOrNull?.auth.currentUser?.id ?? state.userId,
      );
    } catch (_) {}
    if (accountKey != null && accountKey.trim().isNotEmpty) {
      try {
        final plannerNotifier = ref.read(studyPlannerProvider.notifier);
        final snapshot = plannerNotifier.exportSnapshot();
        final currentPrefs = ref.read(userPreferencesProvider);
        final currentStats = ref.read(studyStatsProvider);
        unawaited(
          LocalStorageService().saveAccountStudyStats(accountKey, currentStats),
        );
        unawaited(
          LocalStorageService().savePlannerSnapshot(
            snapshot,
            accountKey: accountKey,
          ),
        );
        unawaited(
          LocalStorageService().saveAccountUserPreferences(
            accountKey,
            currentPrefs,
          ),
        );
      } catch (_) {}
    }

    try {
      await SupabaseConfig.clientOrNull?.auth.signOut();
    } catch (_) {}
    if (!ref.mounted) return;
    state = const AuthUserState();
    ref.read(studyStatsProvider.notifier).reset();
    ref.read(userPreferencesProvider.notifier).reset();
    ref.read(studyPlannerProvider.notifier).reset();
    ref.read(adPolicyProvider.notifier).resetForSignOut();
    const MistakeRepository().clearLocal();
    const FlashcardReviewRepository().clearLocal();
    const TopicLessonProgressRepository().clearLocal();
    ref.read(topicLessonProgressProvider.notifier).refresh();
  }

  /// Google Play Data Safety & KVKK: Hesabı ve ilişkili tüm sınav verilerini kalıcı olarak siler.
  ///
  /// Buluttaki silme (RPC) başarısız olursa işlem "tamamlandı" sayılmaz:
  /// oturum ve cihazdaki veriler korunur, [AuthUserState.errorMessage] dolar
  /// ve `false` döner (TASK-164 Ortak Sözleşme).
  Future<bool> deleteAccountAndData() async {
    _activeHydration = null;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final remoteDelete = ref.read(accountDeletionRemoteProvider);
      if (remoteDelete != null) {
        try {
          await remoteDelete();
        } catch (e) {
          debugPrint('delete_user_account hatası: $e');
          if (!ref.mounted) return false;
          state = state.copyWith(
            isLoading: false,
            errorMessage:
                'Hesabınız silinemedi. İnternet bağlantınızı kontrol edip '
                'tekrar deneyin; sorun sürerse ${LegalDocuments.contactEmail} '
                'adresine yazın.',
          );
          return false;
        }
        try {
          await SupabaseConfig.clientOrNull?.auth.signOut();
        } catch (_) {}
      }
      if (!ref.mounted) return true;

      state = const AuthUserState();
      ref.read(studyStatsProvider.notifier).reset();
      ref.read(userPreferencesProvider.notifier).reset();
      ref.read(studyPlannerProvider.notifier).reset();
      ref.read(adPolicyProvider.notifier).resetForSignOut();
      const MistakeRepository().clearLocal();
      const FlashcardReviewRepository().clearLocal();
      const TopicLessonProgressRepository().clearLocal();
      ref.read(topicLessonProgressProvider.notifier).refresh();

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();
      } catch (_) {}

      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Hesap silinirken bir hata oluştu: ${e.toString()}',
      );
      return false;
    }
  }

  /// Varsa hata mesajını temizler.
  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }
}

/// Global Auth State Provider.
final authProvider = NotifierProvider<AuthNotifier, AuthUserState>(
  AuthNotifier.new,
);

/// Buluttaki hesabı silen işlem (`delete_user_account` RPC'si).
///
/// Oturum açık bir Supabase kullanıcısı yoksa `null` döner; bu durumda yalnızca
/// cihazdaki veriler silinir. Testlerde bu provider override edilerek RPC
/// hatası taklit edilir (Angular'da bir servisi `TestBed` ile sahtesiyle
/// değiştirmeye benzer).
final accountDeletionRemoteProvider = Provider<Future<void> Function()?>((ref) {
  final client = SupabaseConfig.clientOrNull;
  if (client == null || client.auth.currentUser == null) return null;
  return () async {
    // Apple ile giriş yapanlarda yetki, satır silinmeden (CASCADE) önce iptal edilir.
    await AppleTokenRevocation.revokeBeforeDeletion(client);
    await client.rpc('delete_user_account');
  };
});
