import 'package:flutter/material.dart';
import 'package:sinavist/core/services/ad_service.dart';
import 'package:sinavist/core/services/notification_service.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Profil > Uygulama: "Günlük hatırlatma" anahtarı (TASK-164).
///
/// Anahtar açıldığında bildirim izni istenir; izin reddedilirse anahtar kapalı
/// kalır ve kullanıcıya nedeni söylenir. `StatefulWidget`, Angular'da kendi
/// yerel state'ini (`signal`) tutan bir component'e karşılık gelir.
class DailyReminderTile extends StatefulWidget {
  const DailyReminderTile({super.key});

  @override
  State<DailyReminderTile> createState() => _DailyReminderTileState();
}

class _DailyReminderTileState extends State<DailyReminderTile> {
  bool _enabled = false;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await NotificationService.isDailyReminderEnabled();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _busy = false;
    });
  }

  Future<void> _toggle(bool value) async {
    setState(() => _busy = true);
    var enabled = false;
    if (value) {
      enabled = await NotificationService.enableDailyReminders();
    } else {
      await NotificationService.disableDailyReminders();
    }
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _busy = false;
    });
    if (value && !enabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bildirim izni verilmedi. Hatırlatmaları açmak için cihaz '
            'ayarlarından Sınavist bildirimlerine izin verin.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      key: const ValueKey('profile_daily_reminder_switch'),
      secondary: const PhosphorIcon(PhosphorIconsRegular.bell, size: 20),
      title: const Text('Günlük hatırlatma'),
      subtitle: Text(
        _enabled
            ? 'Açık · Günlük çalışma ve haftalık deneme hatırlatmaları'
            : 'Kapalı',
      ),
      value: _enabled,
      onChanged: _busy ? null : _toggle,
    );
  }
}

/// Profil > Hukuki & Gizlilik: "Reklam tercihlerinizi değiştirin" girişi.
///
/// Google UMP, kullanıcının bölgesinde gizlilik seçenekleri zorunluysa
/// [AdService.privacyOptionsRequired] değerini `true` yapar; yalnızca o
/// durumda görünür (TASK-164).
class AdPrivacyOptionsTile extends StatelessWidget {
  const AdPrivacyOptionsTile({super.key});

  @override
  Widget build(BuildContext context) {
    // `ValueListenableBuilder`, Angular şablonunda bir signal'i okumak gibi
    // değer değişince yalnızca bu parçayı yeniden çizer.
    return ValueListenableBuilder<bool>(
      valueListenable: AdService.privacyOptionsRequired,
      builder: (context, required, _) {
        if (!required) return const SizedBox.shrink();
        return const ListTile(
          key: ValueKey('profile_ad_privacy_options_tile'),
          leading: PhosphorIcon(
            PhosphorIconsRegular.slidersHorizontal,
            size: 20,
          ),
          title: Text('Reklam tercihlerinizi değiştirin'),
          subtitle: Text('Kişiselleştirilmiş reklam rızası'),
          trailing: PhosphorIcon(PhosphorIconsRegular.caretRight, size: 16),
          onTap: AdService.showPrivacyOptionsForm,
        );
      },
    );
  }
}
