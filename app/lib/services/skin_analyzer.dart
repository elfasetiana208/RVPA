import 'package:flutter/foundation.dart';

import '../data/models.dart';
import 'yolo_skin_analyzer.dart';

/// Keluaran satu kali analisis foto wajah.
class AnalysisOutput {
  final ScanLabel label;

  /// Skor jerawat tertinggi, 0.0 - 1.0 (skor kotak yang paling mirip jerawat).
  /// Dipakai untuk kedua label, jadi foto bersih punya skor rendah.
  final double confidence;
  final String modelVersion;
  final int inferenceMs;

  /// Jumlah jerawat yang lolos ambang (detector). Null jika tidak tersedia.
  final int? lesionCount;

  const AnalysisOutput({
    required this.label,
    required this.confidence,
    required this.modelVersion,
    required this.inferenceMs,
    this.lesionCount,
  });
}

/// Kontrak analisis kulit. Foto diproses di perangkat dan tidak disimpan.
///
/// Implementasi:
/// - [YoloSkinAnalyzer]: model YOLO26 asli (detector jerawat, file di assets/models/).
/// - [SampleSkinAnalyzer]: hasil contoh, dipakai selama file model belum ada.
abstract class SkinAnalyzer {
  Future<AnalysisOutput> analyze(Uint8List imageBytes);

  /// Menyiapkan model lebih awal (dipanggil saat layar scan dibuka),
  /// supaya tombol Analisis tidak perlu menunggu model dimuat.
  Future<void> warmUp();
}

/// Masalah pada foto atau proses analisis; pesannya ditampilkan ke pengguna.
class AnalysisException implements Exception {
  final String message;
  const AnalysisException(this.message);
  @override
  String toString() => message;
}

/// File model belum ada atau tidak bisa dimuat.
class ModelUnavailableException implements Exception {
  final String message;
  const ModelUnavailableException(this.message);
  @override
  String toString() => message;
}

/// Analisis CONTOH selama model belum tersambung.
///
/// Hasilnya dihitung dari isi foto, jadi foto yang sama selalu memberi
/// hasil yang sama. Versi model diawali "sample" sehingga aplikasi
/// menandainya sebagai "Contoh hasil".
class SampleSkinAnalyzer implements SkinAnalyzer {
  @override
  Future<void> warmUp() async {}

  @override
  Future<AnalysisOutput> analyze(Uint8List imageBytes) async {
    if (imageBytes.length < 1024) {
      throw const AnalysisException('Foto tidak dapat dibaca. Coba ambil ulang foto.');
    }
    final started = DateTime.now();
    await Future.delayed(const Duration(milliseconds: 1200));

    var hash = 0;
    final raw = imageBytes.length ~/ 4096;
    final step = raw < 1 ? 1 : raw;
    for (var i = 0; i < imageBytes.length; i += step) {
      hash = (hash * 31 + imageBytes[i]) & 0x7fffffff;
    }
    final acne = hash.isOdd;
    // Skor jerawat: tinggi jika terindikasi, rendah jika tidak.
    final score = acne ? 0.40 + (hash % 5500) / 10000 : (hash % 3000) / 10000;

    return AnalysisOutput(
      label: acne ? ScanLabel.acneIndicated : ScanLabel.noAcneIndicated,
      confidence: score,
      modelVersion: 'sample-v0',
      inferenceMs: DateTime.now().difference(started).inMilliseconds,
    );
  }
}

/// Memakai [primary] (model asli). Kalau file model belum ada atau gagal
/// dimuat, aplikasi tetap jalan dengan [fallback] (hasil contoh). Hasil contoh
/// ditandai "Contoh hasil" di layar karena versinya diawali "sample".
class FallbackSkinAnalyzer implements SkinAnalyzer {
  FallbackSkinAnalyzer({required this.primary, required this.fallback});

  final SkinAnalyzer primary;
  final SkinAnalyzer fallback;
  bool _primaryUnavailable = false;

  @override
  Future<void> warmUp() async {
    if (_primaryUnavailable) return;
    try {
      await primary.warmUp();
    } on ModelUnavailableException catch (e) {
      _primaryUnavailable = true;
      debugPrint('[RVPA] Model YOLO belum bisa dipakai, memakai hasil contoh. Detail: ${e.message}');
    } catch (_) {
      // Gagal sementara (misalnya koneksi); dicoba lagi saat Analisis ditekan.
    }
  }

  @override
  Future<AnalysisOutput> analyze(Uint8List imageBytes) async {
    if (!_primaryUnavailable) {
      try {
        return await primary.analyze(imageBytes);
      } on ModelUnavailableException catch (e) {
        _primaryUnavailable = true;
        debugPrint('[RVPA] Model YOLO belum bisa dipakai, memakai hasil contoh. Detail: ${e.message}');
      }
    }
    return fallback.analyze(imageBytes);
  }
}

/// Ubah ke false kalau aplikasi TIDAK boleh memakai hasil contoh lagi
/// (misalnya saat demo final); scan akan menampilkan pesan error kalau model tidak ada.
const bool kAllowSampleFallback = true;

/// Analyzer yang dipakai aplikasi (layar Analisis memanggil ini).
final SkinAnalyzer skinAnalyzer = kAllowSampleFallback
    ? FallbackSkinAnalyzer(primary: YoloSkinAnalyzer(), fallback: SampleSkinAnalyzer())
    : _StrictAnalyzer(YoloSkinAnalyzer());

class _StrictAnalyzer implements SkinAnalyzer {
  _StrictAnalyzer(this.inner);
  final SkinAnalyzer inner;

  @override
  Future<void> warmUp() async {
    try {
      await inner.warmUp();
    } catch (_) {}
  }

  @override
  Future<AnalysisOutput> analyze(Uint8List imageBytes) async {
    try {
      return await inner.analyze(imageBytes);
    } on ModelUnavailableException {
      throw const AnalysisException('Model analisis belum terpasang di aplikasi.');
    }
  }
}
