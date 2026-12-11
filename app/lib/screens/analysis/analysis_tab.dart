import 'package:flutter/material.dart';

import '../main_shell.dart';
import 'analysis_history_screen.dart';

/// Tab Analisis (tombol tengah navigasi bawah).
///
/// Halaman pertama adalah Riwayat analisis. Kalau belum ada hasil, tampil
/// "Belum ada hasil tersimpan". Tombol "Scan baru" membuka kamera
/// (webcam di laptop, kamera depan di HP) lewat [AnalysisHistoryView.startScan].
class AnalysisTab extends StatelessWidget {
  const AnalysisTab({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AnalysisHistoryView(onBack: () => MainShell.goTo(context, MainShell.homeTab)),
    );
  }
}
