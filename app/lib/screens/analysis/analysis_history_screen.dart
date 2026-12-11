import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/common.dart';
import 'analysis_result_view.dart';
import 'face_scan_screen.dart';

/// Isi halaman "Riwayat analisis" (tabel scan_results).
///
/// Dipakai di dua tempat:
/// - tab Analisis di navigasi bawah (halaman pertama yang muncul),
/// - menu Profil > Riwayat Analisis (dibuka sebagai halaman baru).
class AnalysisHistoryView extends StatelessWidget {
  /// Aksi tombol kembali di kiri atas.
  final VoidCallback onBack;

  const AnalysisHistoryView({super.key, required this.onBack});

  static Future<void> startScan(BuildContext context) {
    return Navigator.push(context, MaterialPageRoute(builder: (_) => const FaceScanScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStore>(
      builder: (context, store, _) {
        final items = store.scans;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleBackButton(onPressed: onBack),
                  const SizedBox(width: 12),
                  const Text('Riwayat analisis', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 18),
              Text('Perjalanan kulitmu', style: AppText.serif(size: 22)),
              const SizedBox(height: 4),
              const Text('Buka kembali hasil scan yang sudah kamu simpan.', style: AppText.caption),
              const SizedBox(height: 16),
              Expanded(
                child: items.isEmpty
                    ? const _EmptyHistory()
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _HistoryTile(
                          result: items[i],
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => ScanDetailScreen(result: items[i])),
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              RvpaButton(
                label: 'Scan baru',
                icon: Icons.photo_camera_outlined,
                onPressed: () => startScan(context),
              ),
              const SizedBox(height: 8),
              const Center(child: Text('Indikasi visual, bukan diagnosis medis.', style: AppText.tiny)),
            ],
          ),
        );
      },
    );
  }
}

/// Riwayat analisis sebagai halaman terpisah (dari menu Profil).
class AnalysisHistoryScreen extends StatelessWidget {
  const AnalysisHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: AnalysisHistoryView(onBack: () => Navigator.pop(context))),
    );
  }
}

/// Detail satu hasil dari riwayat: hasil, saran perawatan, dan tombol hapus.
class ScanDetailScreen extends StatelessWidget {
  final ScanResult result;
  const ScanDetailScreen({super.key, required this.result});

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmDialog(context, title: 'Hapus hasil?', message: 'Hasil scan ini akan dihapus dari riwayat.');
    if (!ok || !context.mounted) return;
    final done = await runGuarded(context, () => context.read<AppStore>().deleteScan(result.id!));
    if (done && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnalysisResultView(
          result: result,
          onBack: () => Navigator.pop(context),
          footer: result.id == null
              ? null
              : Center(
                  child: TextButton.icon(
                    onPressed: () => _delete(context),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.red),
                    label: const Text('Hapus dari riwayat', style: TextStyle(color: AppColors.red)),
                  ),
                ),
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: RvpaCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(color: AppColors.pinkSoft, shape: BoxShape.circle),
                child: const Icon(Icons.history_rounded, color: AppColors.pink, size: 28),
              ),
              const SizedBox(height: 16),
              const Text('Belum ada hasil tersimpan', style: AppText.section),
              const SizedBox(height: 8),
              const Text(
                'Selesai scan? Pilih Simpan hasil agar kamu bisa melihatnya lagi di sini.',
                textAlign: TextAlign.center,
                style: AppText.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final ScanResult result;
  final VoidCallback onTap;
  const _HistoryTile({required this.result, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final acne = result.label == ScanLabel.acneIndicated;
    final fg = acne ? AppColors.red : AppColors.greenText;
    final bg = acne ? AppColors.redSoft : AppColors.green;
    final t = result.scannedAt;
    final subtitle = result.isSample
        ? 'Scan wajah · Contoh hasil'
        : 'Scan wajah · ${formatTime(t.hour, t.minute)}';
    return RvpaCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(acne ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, color: fg, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatLongDate(t), style: AppText.label),
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppText.tiny),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textGrey),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
            child: Text(
              acne ? 'Terindikasi jerawat' : 'Tidak terindikasi jerawat',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Lihat hasil dan saran perawatan', style: AppText.tiny),
        ],
      ),
    );
  }
}
