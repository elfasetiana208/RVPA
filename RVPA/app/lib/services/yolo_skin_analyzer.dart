import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../data/models.dart';
import 'skin_analyzer.dart';

/// Pasangan file model hasil notebook Colab. Dicoba berurutan:
/// 1. detector jerawat (RVPA_Training_YOLO26_Acne_Detector.ipynb), dipakai sekarang
/// 2. classifier lama (RVPA_Training_YOLO26_cls.ipynb), kalau masih ada
const List<({String model, String info})> kYoloModelCandidates = [
  (model: 'assets/models/rvpa_acne_det.tflite', info: 'assets/models/rvpa_acne_det.json'),
  (model: 'assets/models/rvpa_acne_cls.tflite', info: 'assets/models/rvpa_acne_cls.json'),
];

enum YoloTask { detect, classify }

/// Isi file .json yang dibuat notebook.
class YoloModelInfo {
  final YoloTask task;
  final String modelVersion;
  final int imgsz;

  /// Detector: kotak dihitung sebagai jerawat kalau keyakinannya >= nilai ini.
  final double confThreshold;

  /// Detector: minimal jumlah jerawat agar foto dianggap "Terindikasi jerawat".
  final int minLesions;

  /// Classifier: urutan label sama dengan urutan output model.
  final List<String> labels;

  const YoloModelInfo({
    required this.task,
    required this.modelVersion,
    required this.imgsz,
    required this.confThreshold,
    required this.minLesions,
    required this.labels,
  });

  factory YoloModelInfo.fromJson(Map<String, dynamic> json) {
    final task = (json['task'] as String?) == 'detect' ? YoloTask.detect : YoloTask.classify;
    final layout = ((json['layout'] as String?) ?? 'NCHW').toUpperCase();
    if (layout != 'NCHW') {
      throw FormatException('Layout model "$layout" belum didukung (harus NCHW).');
    }
    final labels = ((json['labels'] as List?) ?? const []).cast<String>();
    if (task == YoloTask.classify) {
      for (final label in ScanLabel.values) {
        if (!labels.contains(label.db)) {
          throw FormatException('Label "${label.db}" tidak ada di file info model.');
        }
      }
    }
    return YoloModelInfo(
      task: task,
      modelVersion: (json['model_version'] as String?) ?? 'yolo26n',
      imgsz: (json['imgsz'] as num).toInt(),
      confThreshold: ((json['conf_threshold'] as num?) ?? 0.35).toDouble(),
      minLesions: ((json['min_lesions'] as num?) ?? 1).toInt(),
      labels: labels,
    );
  }
}

class _LoadedModel {
  final CompiledModel model;
  final YoloModelInfo info;
  const _LoadedModel(this.model, this.info);
}

/// Analisis kulit memakai model YOLO26 hasil training di Colab.
///
/// Mode detector (dipakai sekarang): model mencari setiap jerawat dan
/// memberi kotak + keyakinan, seperti detector api/asap. Foto dinyatakan
/// "Terindikasi jerawat" kalau ada minimal `min_lesions` kotak dengan
/// keyakinan >= `conf_threshold`.
///
/// Model dijalankan di perangkat (Android/iOS) atau di browser (LiteRT.js).
/// Foto wajah hanya ada di memori selama dianalisis.
class YoloSkinAnalyzer implements SkinAnalyzer {
  YoloSkinAnalyzer({this.candidates = kYoloModelCandidates});

  final List<({String model, String info})> candidates;

  Future<_LoadedModel>? _loading;

  /// Memuat model lebih awal (dipanggil saat layar scan dibuka) supaya
  /// tombol Analisis tidak perlu menunggu model dimuat.
  @override
  Future<void> warmUp() async {
    await _ensureLoaded();
  }

  @override
  Future<AnalysisOutput> analyze(Uint8List imageBytes) async {
    final loaded = await _ensureLoaded();
    final info = loaded.info;
    final stopwatch = Stopwatch()..start();

    final input = await _preprocess(imageBytes, info.imgsz, letterbox: info.task == YoloTask.detect);
    if (input == null) {
      throw const AnalysisException('Foto tidak dapat dibaca. Coba ambil ulang foto.');
    }
    // Beri kesempatan layar menggambar animasi loading sebelum model berjalan.
    await Future<void>.delayed(const Duration(milliseconds: 16));

    final List<Float32List> outputs;
    try {
      outputs = await loaded.model.runAsync([input]);
    } catch (e) {
      throw AnalysisException('Model gagal memproses foto. Coba lagi. ($e)');
    }
    stopwatch.stop();

    final decided = info.task == YoloTask.detect
        ? _decideDetection(outputs.first, info)
        : _decideClassification(outputs.first, info);

    return AnalysisOutput(
      label: decided.label,
      confidence: decided.score.clamp(0.0, 1.0).toDouble(),
      modelVersion: info.modelVersion,
      inferenceMs: stopwatch.elapsedMilliseconds,
      lesionCount: decided.lesions,
    );
  }

  /// Output detector: 300 baris x 6 angka [x1, y1, x2, y2, skor, kelas].
  ///
  /// Skor yang dikembalikan selalu skor kotak jerawat tertinggi, untuk kedua
  /// label. Foto bersih punya skor rendah, foto berjerawat skor tinggi.
  /// (Dulu foto bersih memakai 1 - skor, sehingga gambar apa pun yang bukan
  /// jerawat tampil "yakin 90-100%", padahal itu bukan keyakinan model.)
  ({ScanLabel label, double score, int? lesions}) _decideDetection(Float32List out, YoloModelInfo info) {
    if (out.length % 6 != 0) {
      throw const AnalysisException('Keluaran model tidak sesuai. Periksa file model.');
    }
    var count = 0;
    var maxConf = 0.0;
    for (var i = 0; i + 5 < out.length; i += 6) {
      final conf = out[i + 4].toDouble();
      final w = out[i + 2] - out[i];
      final h = out[i + 3] - out[i + 1];
      if (w <= 0 || h <= 0) {
        continue; // baris kosong
      }
      if (conf > maxConf) {
        maxConf = conf;
      }
      if (conf >= info.confThreshold) {
        count++;
      }
    }
    final label = count >= info.minLesions ? ScanLabel.acneIndicated : ScanLabel.noAcneIndicated;
    return (label: label, score: maxConf, lesions: count);
  }

  ({ScanLabel label, double score, int? lesions}) _decideClassification(Float32List out, YoloModelInfo info) {
    final probs = _toProbabilities(out);
    if (probs.length != info.labels.length) {
      throw const AnalysisException('Keluaran model tidak sesuai. Periksa file model.');
    }
    var best = 0;
    for (var i = 1; i < probs.length; i++) {
      if (probs[i] > probs[best]) {
        best = i;
      }
    }
    // Skor = peluang kelas jerawat, supaya artinya sama dengan mode detector.
    final acneIndex = info.labels.indexOf(ScanLabel.acneIndicated.db);
    return (label: ScanLabel.fromDb(info.labels[best]), score: probs[acneIndex], lesions: null);
  }

  Future<_LoadedModel> _ensureLoaded() async {
    final pending = _loading ??= _load();
    try {
      return await pending;
    } catch (_) {
      if (identical(_loading, pending)) {
        _loading = null; // boleh dicoba lagi pada scan berikutnya
      }
      rethrow;
    }
  }

  Future<_LoadedModel> _load() async {
    ({Uint8List bytes, YoloModelInfo info})? files;
    final errors = <String>[];
    for (final c in candidates) {
      try {
        files = await _readAssets(c.model, c.info);
        break;
      } catch (e) {
        errors.add('${c.model}: $e');
      }
    }
    if (files == null) {
      throw ModelUnavailableException('File model belum ada atau rusak. ${errors.join(' | ')}');
    }

    final CompiledModel model;
    try {
      // CPU: paling stabil di semua HP. Di web otomatis memakai LiteRT.js (WASM).
      model = await CompiledModel.fromBufferWithConfigAsync(
        files.bytes,
        config: const CompiledModelConfig.cpu(),
      );
    } catch (e) {
      throw ModelUnavailableException('Model tidak bisa dimuat: $e');
    }

    final expectedBytes = 3 * files.info.imgsz * files.info.imgsz * 4; // float32 NCHW
    if (model.inputCount != 1 || model.inputByteSizes.first != expectedBytes) {
      model.close();
      throw ModelUnavailableException(
        'Ukuran input model (${model.inputByteSizes}) tidak cocok dengan imgsz ${files.info.imgsz}. '
        'Pastikan .tflite dan .json berasal dari training yang sama.',
      );
    }
    return _LoadedModel(model, files.info);
  }

  Future<({Uint8List bytes, YoloModelInfo info})> _readAssets(String modelAsset, String infoAsset) async {
    final json = jsonDecode(await rootBundle.loadString(infoAsset)) as Map<String, dynamic>;
    final info = YoloModelInfo.fromJson(json);
    final data = await rootBundle.load(modelAsset);
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    return (bytes: bytes, info: info);
  }

  /// Model classifier Ultralytics sudah mengeluarkan softmax; kalau belum,
  /// softmax dihitung di sini.
  static List<double> _toProbabilities(Float32List raw) {
    final values = raw.map((v) => v.toDouble()).toList();
    final sum = values.fold<double>(0, (a, b) => a + b);
    if (values.every((v) => v >= 0 && v <= 1) && (sum - 1).abs() < 0.02) {
      return values;
    }
    final maxV = values.reduce(math.max);
    final exps = values.map((v) => math.exp(v - maxV)).toList();
    final total = exps.fold<double>(0, (a, b) => a + b);
    return exps.map((e) => e / total).toList();
  }
}

/// Praproses yang sama dengan notebook, memakai decoder & canvas bawaan
/// browser / HP (dart:ui) supaya cepat dan tidak membekukan layar:
/// - detector  : perkecil dengan rasio tetap, sisa diisi abu-abu 114 (letterbox)
/// - classifier: perkecil sisi terpendek, potong bagian tengah
/// Output selalu float32 NCHW dengan nilai 0-1.
Future<Float32List?> _preprocess(Uint8List bytes, int size, {required bool letterbox}) async {
  ui.Codec? codec;
  ui.Image? photo;
  ui.Image? canvasImage;
  try {
    // 1. Decode foto (EXIF/rotasi ditangani decoder bawaan).
    codec = await ui.instantiateImageCodec(bytes);
    photo = (await codec.getNextFrame()).image;
    final srcW = photo.width.toDouble();
    final srcH = photo.height.toDouble();
    if (srcW < 8 || srcH < 8) {
      return null;
    }

    // 2. Gambar ke kanvas size x size: letterbox (detector) / potong tengah (classifier).
    final scale = letterbox ? math.min(size / srcW, size / srcH) : size / math.min(srcW, srcH);
    final w = srcW * scale;
    final h = srcH * scale;
    final dst = ui.Rect.fromLTWH((size - w) / 2, (size - h) / 2, w, h);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      ui.Paint()..color = const ui.Color(0xFF727272), // abu-abu 114
    );
    canvas.drawImageRect(
      photo,
      ui.Rect.fromLTWH(0, 0, srcW, srcH),
      dst,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    canvasImage = await picture.toImage(size, size);
    picture.dispose();
    final data = await canvasImage.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      return null;
    }
    final rgba = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

    // 3. RGBA -> float32 NCHW 0-1.
    final plane = size * size;
    final out = Float32List(3 * plane);
    const inv = 1 / 255;
    for (var y = 0; y < size; y++) {
      // Setiap 64 baris, beri jeda singkat supaya animasi loading tetap jalan.
      if (y % 64 == 63) {
        await Future<void>.delayed(Duration.zero);
      }
      final row = y * size;
      for (var x = 0; x < size; x++) {
        final i = row + x;
        final src = i * 4;
        out[i] = rgba[src] * inv;
        out[plane + i] = rgba[src + 1] * inv;
        out[2 * plane + i] = rgba[src + 2] * inv;
      }
    }
    return out;
  } catch (e) {
    debugPrint('[RVPA] Foto gagal diproses: $e');
    return null;
  } finally {
    canvasImage?.dispose();
    photo?.dispose();
    codec?.dispose();
  }
}
