import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../data/models.dart';
import '../services/reminder_alarm.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/bottom_nav.dart';
import 'analysis/analysis_tab.dart';
import 'collection/collection_screen.dart';
import 'diary/skin_diary_screen.dart';
import 'home/home_screen.dart';
import 'profile/profile_screen.dart';

/// Kerangka utama setelah login: 5 tab dengan bottom navigation.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  static const int homeTab = 0;
  static const int collectionTab = 1;
  static const int analysisTab = 2;
  static const int diaryTab = 3;
  static const int profileTab = 4;

  /// Tab yang sedang aktif. Bisa diubah dari halaman mana pun,
  /// termasuk halaman yang dibuka di atas shell.
  static final ValueNotifier<int> currentTab = ValueNotifier<int>(homeTab);

  /// Pindah tab, misalnya `MainShell.goTo(context, MainShell.collectionTab)`.
  /// Halaman yang terbuka di atas shell ditutup dulu.
  static void goTo(BuildContext context, int index) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    currentTab.value = index;
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  /// Mengecek pergantian hari selama aplikasi terbuka (misalnya lewat tengah malam).
  Timer? _dayTimer;

  /// Mengecek alarm reminder setiap 15 detik.
  Timer? _alarmTimer;
  final ReminderAlarm _alarm = ReminderAlarm();

  @override
  void initState() {
    super.initState();
    MainShell.currentTab.value = MainShell.homeTab;
    WidgetsBinding.instance.addObserver(this);
    _dayTimer = Timer.periodic(const Duration(minutes: 1), (_) => store.refreshIfNewDay());
    _alarmTimer = Timer.periodic(const Duration(seconds: 15), (_) => _checkAlarms());
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    _alarmTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Saat aplikasi / tab browser dibuka lagi, muat data hari baru jika perlu.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      store.refreshIfNewDay();
      _checkAlarms();
    }
  }

  Future<void> _checkAlarms() async {
    final due = _alarm.collectDue(store.reminders, DateTime.now());
    for (final r in due) {
      final time = formatTime(r.hour, r.minute);
      playAlarmSound();
      showSystemNotification(
        'Pengingat RVPA · $time',
        r.note.isEmpty ? r.name : '${r.name} — ${r.note}',
      );
      // Pengingat sekali jalan dimatikan setelah berbunyi.
      if (r.isOneTime && r.id != null) {
        try {
          await store.setReminderActive(r, false);
        } catch (_) {}
      }
      if (!mounted) return;
      await _showAlarmDialog(r, time);
    }
  }

  Future<void> _showAlarmDialog(Reminder r, String time) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.alarm_rounded, color: AppColors.pink, size: 36),
        title: Text(time, textAlign: TextAlign.center, style: AppText.serif(size: 30)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(r.name, textAlign: TextAlign.center, style: AppText.section),
            if (r.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(r.note, textAlign: TextAlign.center, style: AppText.caption),
            ],
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Oke', style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: MainShell.currentTab,
      builder: (context, index, _) => Scaffold(
        // IndexedStack menjaga isi tiap tab tetap tersimpan saat berpindah
        body: IndexedStack(
          index: index,
          children: const [
            HomeScreen(),
            CollectionScreen(),
            AnalysisTab(),
            SkinDiaryScreen(),
            ProfileScreen(),
          ],
        ),
        bottomNavigationBar: RvpaBottomNav(
          currentIndex: index,
          onTap: (i) => MainShell.currentTab.value = i,
        ),
      ),
    );
  }
}
