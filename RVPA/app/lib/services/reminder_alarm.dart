import '../data/models.dart';
import '../utils/date_utils.dart';
import 'alarm_platform_stub.dart' if (dart.library.js_interop) 'alarm_platform_web.dart' as platform;

/// Pengecek alarm reminder selama aplikasi terbuka.
///
/// MainShell memanggil [collectDue] setiap beberapa detik. Reminder yang
/// jamnya jatuh di antara pengecekan terakhir dan sekarang dikembalikan
/// satu kali saja, lalu dibunyikan (popup + notifikasi + beep).
///
/// Batasan: alarm hanya berbunyi selama tab / aplikasi RVPA terbuka.
class ReminderAlarm {
  DateTime _lastCheck = DateTime.now();
  final Set<String> _fired = {};

  /// Browser memperlambat timer di tab latar belakang (bisa 1x per menit),
  /// jadi rentang waktu dicek, bukan menit yang persis sama.
  /// Alarm yang terlewat lebih dari 2 menit (misalnya laptop tidur) tidak dibunyikan.
  static const Duration _maxLate = Duration(minutes: 2);

  List<Reminder> collectDue(List<Reminder> reminders, DateTime now) {
    final from = _lastCheck;
    _lastCheck = now;
    final windowStart = now.difference(from) > _maxLate ? now.subtract(_maxLate) : from;

    final due = <Reminder>[];
    for (final r in reminders) {
      if (!r.isActive) continue;
      final at = DateTime(now.year, now.month, now.day, r.hour, r.minute);
      if (!at.isAfter(windowStart) || at.isAfter(now)) continue;
      if (r.isOneTime) {
        final date = r.remindDate;
        if (date == null || !isSameDay(date, now)) continue;
      } else if (!r.repeatDays.contains(now.weekday)) {
        continue;
      }
      final key = '${r.id ?? r.name}-${dateKey(now)}-${r.hour}:${r.minute}';
      if (_fired.add(key)) due.add(r);
    }
    return due;
  }
}

/// 'granted', 'denied', 'default', atau 'unsupported' (bukan web).
String alarmPermissionStatus() => platform.alarmPermissionStatus();

Future<bool> requestAlarmPermission() => platform.requestAlarmPermission();

void showSystemNotification(String title, String body) => platform.showSystemNotification(title, body);

void playAlarmSound() => platform.playAlarmSound();
