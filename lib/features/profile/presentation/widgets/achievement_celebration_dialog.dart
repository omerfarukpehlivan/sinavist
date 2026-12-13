import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sinavist/features/auth/data/auth_notifier.dart';
import 'package:sinavist/features/profile/data/achievement_celebration_store.dart';
import 'package:sinavist/features/profile/data/achievement_extras.dart';
import 'package:sinavist/features/profile/data/models/achievement_badge.dart';
import 'package:sinavist/features/stats/data/study_stats_notifier.dart';
import 'package:sinavist/shared/widgets/tactile_card.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Yeni kazanılan rozet(ler) için "Tebrikler" penceresi.
///
/// Birden çok rozet varsa sırayla tek tek gösterilir. Animasyon yalnızca
/// ikonun hafif büyümesidir (tasarım kuralı: sade geçişler).
///
/// Angular/Web Karşılığı: `MatDialog` ile açılan, kuyruktan sırayla
/// gösterilen `AchievementUnlockedDialog`.
class AchievementCelebrationDialog extends StatelessWidget {
  final AchievementBadge badge;
  final int position;
  final int total;

  const AchievementCelebrationDialog({
    super.key,
    required this.badge,
    this.position = 1,
    this.total = 1,
  });

  /// Bir oturum (test, kart, harita, oyun) bitince çağrılır: güncel istatistikten
  /// yeni açılan rozetleri bulur ve varsa pencereyi sırayla gösterir. İlk
  /// çalıştırmada mevcut rozetler sessizce işaretlenir.
  ///
  /// Not: Çağrı sonucu beklenmez; ekran kapanmışsa (`mounted` yoksa) hiçbir şey
  /// göstermez.
  static Future<void> celebrateNew(BuildContext context) async {
    if (!context.mounted) return;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final stats = container.read(studyStatsProvider);
      final scope = container.read(authProvider).userId ?? 'guest';
      final fresh = await AchievementCelebrationStore.takeNewlyUnlocked(
        scope: scope,
        badges: AchievementBadge.calculateBadges(
          stats,
          extras: await loadAchievementExtras(),
        ),
      );
      if (fresh.isEmpty || !context.mounted) return;
      await showSequence(context, fresh);
    } catch (_) {
      // ProviderScope bulunmayan izole test ortamlarında sessizce geç.
    }
  }

  /// [badges] listesini sırayla gösterir. Kullanıcı "Rozetlerim" derse kalan
  /// pencereler atlanır ve Profil sekmesine gidilir.
  static Future<void> showSequence(
    BuildContext context,
    List<AchievementBadge> badges,
  ) async {
    for (var i = 0; i < badges.length; i++) {
      if (!context.mounted) return;
      final goToProfile = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (_) => AchievementCelebrationDialog(
          badge: badges[i],
          position: i + 1,
          total: badges.length,
        ),
      );
      if (goToProfile == true) {
        if (!context.mounted) return;
        GoRouter.maybeOf(context)?.go('/profile');
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: TactileCard(
          key: const ValueKey('achievement_celebration_dialog'),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          borderColor: colorScheme.tertiary,
          lipColor: colorScheme.tertiary,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.85, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 450),
                curve: Curves.easeOutBack,
                builder: (_, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colorScheme.tertiaryContainer,
                    border: Border.all(color: colorScheme.tertiary, width: 2),
                  ),
                  child: Center(
                    child: PhosphorIcon(
                      badge.icon,
                      size: 44,
                      color: colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tebrikler!',
                style: textTheme.headlineSmall?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${badge.displayTitle} rozetini kazandınız.',
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                badge.description,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (total > 1) ...[
                const SizedBox(height: 8),
                Text(
                  '$position / $total yeni rozet',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('achievement_celebration_profile'),
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text('Rozetlerim'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('achievement_celebration_ok'),
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(position < total ? 'Sıradaki' : 'Harika'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
