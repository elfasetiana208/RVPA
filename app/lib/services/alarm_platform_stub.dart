// Versi non-web (Android/iOS/desktop) dari fitur notifikasi + bunyi alarm.
// Di luar web, alarm hanya tampil sebagai popup di dalam aplikasi.
// Notifikasi sistem di HP perlu flutter_local_notifications (belum dipasang).

/// Status izin notifikasi: 'granted', 'denied', 'default', atau 'unsupported'.
String alarmPermissionStatus() => 'unsupported';

Future<bool> requestAlarmPermission() async => false;

void showSystemNotification(String title, String body) {}

void playAlarmSound() {}
