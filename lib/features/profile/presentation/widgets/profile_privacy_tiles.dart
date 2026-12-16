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
  TimeOfDay _reminderTime = const TimeOfDay(
    hour: NotificationService.defaultReminderHour,
    minute: NotificationService.defaultReminderMinute,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    final enabled = await NotificationService.isDailyReminderEnabled();
    final time = await NotificationService.getReminderTime();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _reminderTime = time;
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

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      helpText: 'Günlük hatırlatma saati',
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    await NotificationService.setReminderTime(picked);
    if (!mounted) return;
    setState(() {
      _reminderTime = picked;
      _busy = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Günlük hatırlatma saati ${_formatTime(picked)} olarak güncellendi.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timeLabel = _formatTime(_reminderTime);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          key: const ValueKey('profile_daily_reminder_switch'),
          secondary: const PhosphorIcon(PhosphorIconsRegular.bell, size: 20),
          title: const Text('Günlük hatırlatma'),
          subtitle: Text(
            _enabled
                ? 'Açık · Her gün $timeLabel, Pazar 11:00 deneme ve akıllı tekrarlar'
                : 'Kapalı',
          ),
          value: _enabled,
          onChanged: _busy ? null : _toggle,
        ),
        if (_enabled)
          ListTile(
            key: const ValueKey('profile_reminder_time_tile'),
            leading: const PhosphorIcon(PhosphorIconsRegular.clock, size: 20),
            title: const Text('Hatırlatma saati'),
            subtitle: const Text('Bugün çalıştıysanız o gün rahatsız etmez'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  timeLabel,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                const PhosphorIcon(PhosphorIconsRegular.caretRight, size: 16),
              ],
            ),
            onTap: _busy ? null : _pickReminderTime,
          ),
      ],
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
