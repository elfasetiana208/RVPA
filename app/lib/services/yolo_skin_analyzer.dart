import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:image/image.dart' as img;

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

  /// Jumlah jerawat pada analisis terakhir (mode detector). Bisa ditampilkan
  /// di layar hasil kalau nanti diperlukan; tidak disimpan ke database.
  int? lastLesionCount;

  /// Memuat model lebih awal (opsional) supaya scan pertama lebih cepat.
  Future<void> preload() async {
    await _ensureLoaded();
  }

  @override
  Future<AnalysisOutput> analyze(Uint8List imageBytes) async {
    final loaded = await _ensureLoaded();
    final info = loaded.info;
    final stopwatch = Stopwatch()..start();

    final input = await compute(
      _preprocess,
      _PreprocessRequest(imageBytes, info.imgsz, info.task == YoloTask.detect),
    );
    if (input == null) {
      throw const AnalysisException('Foto tidak dapat dibaca. Coba ambil ulang foto.');
    }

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
      confidence: decided.confidence.clamp(0.0, 1.0).toDouble(),
      modelVersion: info.modelVersion,
      inferenceMs: stopwatch.elapsedMilliseconds,
    );
  }

  /// Output detector: 300 baris x 6 angka [x1, y1, x2, y2, keyakinan, kelas].
  ///
  /// - Terindikasi jerawat: keyakinan = keyakinan kotak jerawat tertinggi.
  /// - Tidak terindikasi: keyakinan = 1 - keyakinan kotak tertinggi
  ///   (makin tidak ada kandidat jerawat, makin yakin kulitnya bersih).
  ({ScanLabel label, double confidence}) _decideDetection(Float32List out, YoloModelInfo info) {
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
    lastLesionCount = count;
    if (count >= info.minLesions) {
      return (label: ScanLabel.acneIndicated, confidence: maxConf);
    }
    return (label: ScanLabel.noAcneIndicated, confidence: 1 - maxConf);
  }

  ({ScanLabel label, double confidence}) _decideClassification(Float32List out, YoloModelInfo info) {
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
    lastLesionCount = null;
    return (label: ScanLabel.fromDb(info.labels[best]), confidence: probs[best]);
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

class _PreprocessRequest {
  final Uint8List bytes;
  final int size;

  /// true = letterbox (detector), false = potong tengah (classifier).
  final bool letterbox;
  const _PreprocessRequest(this.bytes, this.size, this.letterbox);
}

/// Praproses yang sama dengan notebook:
/// - detector  : perkecil dengan rasio tetap, sisa diisi abu-abu 114 (letterbox)
/// - classifier: perkecil sisi terpendek, potong bagian tengah
/// Output selalu float32 NCHW dengan nilai 0-1.
Float32List? _preprocess(_PreprocessRequest req) {
  final decoded = img.decodeImage(req.bytes);
  if (decoded == null || decoded.width < 8 || decoded.height < 8) {
    return null;
  }
  var image = img.bakeOrientation(decoded);
  if (image.hasPalette || image.numChannels < 3) {
    image = image.convert(numChannels: 3);
  }

  final size = req.size;
  final double scale;
  if (req.letterbox) {
    scale = math.min(size / image.width, size / image.height);
  } else {
    scale = size / math.min(image.width, image.height);
  }
  final width = math.max(1, (image.width * scale).round());
  final height = math.max(1, (image.height * scale).round());
  final resized = img.copyResize(
    image,
    width: width,
    height: height,
    interpolation: scale < 1 ? img.Interpolation.average : img.Interpolation.linear,
  );

  final plane = size * size;
  final out = Float32List(3 * plane);
  const pad = 114 / 255;
  final int offX;
  final int offY;
  if (req.letterbox) {
    out.fillRange(0, out.length, pad);
    offX = (size - width) ~/ 2; // posisi gambar di kanvas
    offY = (size - height) ~/ 2;
  } else {
    offX = -((width - size) ~/ 2); // geser = potong tengah
    offY = -((height - size) ~/ 2);
  }

  for (var y = 0; y < height; y++) {
    final ty = y + offY;
    if (ty < 0 || ty >= size) {
      continue;
    }
    for (var x = 0; x < width; x++) {
      final tx = x + offX;
      if (tx < 0 || tx >= size) {
        continue;
      }
      final p = resized.getPixel(x, y);
      final i = ty * size + tx;
      out[i] = p.rNormalized.toDouble();
      out[plane + i] = p.gNormalized.toDouble();
      out[2 * plane + i] = p.bNormalized.toDouble();
    }
  }
  return out;
}
