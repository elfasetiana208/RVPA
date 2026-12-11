import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/common.dart';

/// Tampilan hasil analisis. Dipakai setelah scan (dengan tombol simpan)
/// dan saat membuka riwayat (tanpa tombol simpan).
class AnalysisResultView extends StatelessWidget {
  final ScanResult result;
  final VoidCallback onBack;
  final Widget? footer;

  const AnalysisResultView({super.key, required this.result, required this.onBack, this.footer});

  static const _acneTips = [
    ('Bersihkan wajah dengan lembut', 'Hindari scrub keras dan memencet jerawat.'),
    ('Jaga kelembapan kulit', 'Pilih pelembap nonkomedogenik.'),
    ('Lindungi dari matahari', 'Gunakan sunscreen sesuai petunjuk.'),
  ];

  static const _clearTips = [
    ('Lanjutkan rutinitas lembut', 'Bersihkan wajah tanpa menggosok berlebihan.'),
    ('Tetap jaga kelembapan', 'Gunakan pelembap sesuai kebutuhan kulit.'),
    ('Jangan lewatkan sunscreen', 'Lindungi kulit dari paparan matahari.'),
  ];

  @override
  Widget build(BuildContext context) {
    final acne = result.label == ScanLabel.acneIndicated;
    final tips = acne ? _acneTips : _clearTips;
    final bg = acne ? AppColors.redSoft : AppColors.green;
    final fg = acne ? AppColors.red : AppColors.greenText;
    final score = result.confidence;
    final lesions = result.lesionCount;
    final String summary;
    if (!acne) {
      summary = 'Tidak tampak tanda jerawat yang jelas pada foto ini.';
    } else if (lesions != null && lesions > 0) {
      summary = 'Ditemukan $lesions titik yang menyerupai jerawat pada foto.';
    } else {
      summary = 'Ada tanda visual yang menyerupai jerawat pada foto.';
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          children: [
            CircleBackButton(onPressed: onBack),
            const SizedBox(width: 12),
            const Text('Hasil analisis', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            if (result.isSample) ...[
              const Tag('Contoh hasil', background: Color(0xFFF2F0F1), foreground: AppColors.text),
              const SizedBox(width: 8),
            ],
            Expanded(child: Text(formatDateTime(result.scannedAt), style: AppText.tiny)),
          ],
        ),
        const SizedBox(height: 6),
        Text('Hasil scan wajahmu', style: AppText.serif(size: 22)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Icon(acne ? Icons.priority_high_rounded : Icons.check_rounded, color: fg, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      result.label.label,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: fg),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(summary, style: const TextStyle(fontSize: 12, color: AppColors.text)),
              if (score != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text('Skor jerawat tertinggi', style: TextStyle(fontSize: 11.5, color: AppColors.text)),
                    const Spacer(),
                    Text(
                      '${(score * 100).round()}%',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: score,
                    minHeight: 6,
                    backgroundColor: Colors.white,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Skor dari titik yang paling mirip jerawat. Makin rendah, makin sedikit tanda jerawat.',
                  style: AppText.tiny,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(acne ? 'Rawat kulitmu dengan lembut' : 'Pertahankan kebiasaan baikmu', style: AppText.section),
        const SizedBox(height: 10),
        for (var i = 0; i < tips.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: RvpaCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.pinkSoft, shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(fontSize: 11, color: AppColors.pink, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tips[i].$1, style: AppText.label),
                        Text(tips[i].$2, style: AppText.tiny),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text('Indikasi visual, bukan diagnosis medis.', style: AppText.label),
        const SizedBox(height: 4),
        Text(
          acne
              ? 'Jika jerawat terasa nyeri atau menetap, konsultasikan dengan dokter kulit.'
              : 'Kualitas foto dapat memengaruhi hasil. Konsultasikan jika ada keluhan kulit.',
          style: AppText.caption,
        ),
        if (result.modelVersion != null) ...[
          const SizedBox(height: 10),
          Text(
            'Model: ${result.modelVersion}${result.inferenceMs == null ? '' : ' · ${result.inferenceMs} ms'}',
            style: AppText.tiny,
          ),
        ],
        if (footer != null) ...[
          const SizedBox(height: 22),
          footer!,
        ],
      ],
    );
  }
}
