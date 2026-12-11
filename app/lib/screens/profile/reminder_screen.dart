import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../services/reminder_alarm.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/common.dart';
import 'alarm_form_screen.dart';

/// Screen 11 - Reminder (daftar alarm pengingat rutinitas).
class ReminderScreen extends StatelessWidget {
  const ReminderScreen({super.key});

  void _openForm(BuildContext context, [Reminder? reminder]) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => AlarmFormScreen(reminder: reminder)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reminder')),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              const Text('Alarm rutinitas', style: AppText.section),
              const SizedBox(height: 4),
              const Text('Atur jam dan catatan pengingat skincare.', style: AppText.caption),
              const SizedBox(height: 16),
              if (store.reminders.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: RvpaCard(child: Text('Belum ada alarm.', style: AppText.caption)),
                ),
              ...store.reminders.map((r) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _AlarmCard(reminder: r, onTap: () => _openForm(context, r)),
                  )),
              DashedBox(
                height: 52,
                radius: 26,
                onTap: () => _openForm(context),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_rounded, color: AppColors.pink, size: 20),
                    SizedBox(width: 8),
                    Text('Tambah alarm', style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const _AlarmInfoCard(),
            ],
          );
        },
      ),
    );
  }
}

/// Penjelasan cara kerja alarm + tombol izin notifikasi browser.
class _AlarmInfoCard extends StatefulWidget {
  const _AlarmInfoCard();

  @override
  State<_AlarmInfoCard> createState() => _AlarmInfoCardState();
}

class _AlarmInfoCardState extends State<_AlarmInfoCard> {
  String _status = alarmPermissionStatus();

  Future<void> _enable() async {
    await requestAlarmPermission();
    if (!mounted) return;
    setState(() => _status = alarmPermissionStatus());
    if (_status == 'granted') {
      playAlarmSound();
      showSystemNotification('Notifikasi RVPA aktif', 'Alarm akan muncul di sini saat waktunya tiba.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final String text;
    switch (_status) {
      case 'granted':
        text = 'Notifikasi aktif. Alarm berbunyi dan muncul di pojok layar selama RVPA terbuka '
            '(boleh di tab lain, jangan ditutup).';
      case 'denied':
        text = 'Notifikasi diblokir browser. Klik ikon di kiri alamat situs → Notifications → Allow, '
            'lalu muat ulang halaman. Alarm tetap muncul sebagai popup di aplikasi.';
      case 'unsupported':
        text = 'Alarm muncul sebagai popup selama aplikasi RVPA terbuka.';
      default:
        text = 'Izinkan notifikasi agar alarm muncul di pojok layar dan berbunyi. '
            'Alarm bekerja selama RVPA terbuka (boleh di tab lain).';
    }
    return RvpaCard(
      color: AppColors.pinkSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _status == 'granted' ? Icons.notifications_active_outlined : Icons.notifications_none_rounded,
                color: AppColors.pink,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: AppText.caption)),
            ],
          ),
          if (_status == 'default') ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _enable,
                child: const Text(
                  'Izinkan notifikasi',
                  style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          if (_status == 'granted') ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  playAlarmSound();
                  showSystemNotification('Tes alarm RVPA', 'Bunyi dan notifikasi berfungsi.');
                },
                child: const Text('Tes bunyi', style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AlarmCard extends StatelessWidget {
  final Reminder reminder;
  final VoidCallback onTap;
  const _AlarmCard({required this.reminder, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final on = reminder.isActive;
    final main = on ? AppColors.text : AppColors.textLight;
    return RvpaCard(
      onTap: onTap,
      color: on ? Colors.white : const Color(0xFFF7F5F6),
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatTime(reminder.hour, reminder.minute),
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: main, letterSpacing: 1),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      reminder.isNight ? Icons.nightlight_outlined : Icons.wb_sunny_outlined,
                      size: 15,
                      color: on ? AppColors.pink : AppColors.textLight,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${reminder.name} · ${reminder.scheduleLabel}',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: main),
                      ),
                    ),
                  ],
                ),
                if (reminder.note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(reminder.note, style: AppText.caption),
                ],
              ],
            ),
          ),
          Switch(
            value: on,
            onChanged: (v) => runGuarded(context, () => context.read<AppStore>().setReminderActive(reminder, v)),
          ),
        ],
      ),
    );
  }
}
