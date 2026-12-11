// Versi web: notifikasi Windows/macOS lewat Notification API browser,
// dan bunyi "beep" lewat Web Audio API (tanpa file suara tambahan).
import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.AudioContext? _audio;

/// Status izin notifikasi: 'granted', 'denied', 'default', atau 'unsupported'.
String alarmPermissionStatus() {
  try {
    return web.Notification.permission;
  } catch (_) {
    return 'unsupported';
  }
}

/// Meminta izin notifikasi. Panggil dari tombol (aksi pengguna),
/// karena browser menolak permintaan yang muncul tiba-tiba.
Future<bool> requestAlarmPermission() async {
  try {
    final current = web.Notification.permission;
    if (current == 'granted') return true;
    if (current == 'denied') return false;
    final result = await web.Notification.requestPermission().toDart;
    return result.toDart == 'granted';
  } catch (_) {
    return false;
  }
}

/// Notifikasi di pojok layar. Tetap tampil sampai ditutup pengguna.
void showSystemNotification(String title, String body) {
  try {
    if (web.Notification.permission != 'granted') return;
    web.Notification(
      title,
      web.NotificationOptions(
        body: body,
        icon: 'icons/Icon-192.png',
        tag: 'rvpa-reminder',
        requireInteraction: true,
      ),
    );
  } catch (_) {}
}

/// Tiga kali bunyi beep pendek.
void playAlarmSound() {
  try {
    final ctx = _audio ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    final start = ctx.currentTime;
    for (var i = 0; i < 3; i++) {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.value = 880;
      gain.gain.value = 0.25;
      osc.connect(gain);
      gain.connect(ctx.destination);
      final t = start + i * 0.6;
      osc.start(t);
      osc.stop(t + 0.35);
    }
  } catch (_) {}
}
