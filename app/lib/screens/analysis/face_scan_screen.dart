import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../services/skin_analyzer.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'analysis_result_view.dart';

enum _Step { camera, preview, analyzing, result }

/// Scan wajah, dibuka dari tombol "Scan baru" di Riwayat analisis.
///
/// Alur: kamera langsung (webcam / kamera HP) -> Ambil foto -> Pratinjau
/// (Ambil ulang / Analisis) -> Hasil -> Simpan hasil -> kembali ke riwayat.
///
/// Foto wajah hanya ada di memori selama alur ini. Setelah dianalisis foto
/// dibuang; yang disimpan hanya metadata hasil (tabel scan_results).
class FaceScanScreen extends StatefulWidget {
  const FaceScanScreen({super.key});

  @override
  State<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends State<FaceScanScreen> with WidgetsBindingObserver {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  _Step _step = _Step.camera;

  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _starting = true;
  bool _capturing = false;

  /// Diisi kalau kamera tidak bisa dibuka (tidak ada kamera, izin ditolak,
  /// atau browser di HP yang dibuka lewat http biasa).
  String? _cameraError;

  Uint8List? _photo;
  ScanResult? _result;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
    // Model disiapkan sambil kamera dibuka, supaya Analisis lebih cepat.
    unawaited(skinAnalyzer.warmUp());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  /// Di HP kamera dilepas saat aplikasi ke latar belakang, lalu dibuka lagi.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb) return;
    final controller = _controller;
    if (state == AppLifecycleState.inactive && controller != null) {
      _controller = null;
      controller.dispose();
    } else if (state == AppLifecycleState.resumed && _step == _Step.camera && _controller == null) {
      _openCamera(_cameraIndex);
    }
  }

  // ------------------------------------------------------------ kamera
  Future<void> _startCamera() async {
    setState(() {
      _starting = true;
      _cameraError = null;
    });
    try {
      _cameras = await availableCameras();
    } catch (e) {
      _setCameraError(e);
      return;
    }
    if (_cameras.isEmpty) {
      _setCameraError('Kamera tidak ditemukan di perangkat ini.');
      return;
    }
    // Utamakan kamera depan (selfie); di laptop biasanya hanya ada webcam.
    final front = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
    await _openCamera(front >= 0 ? front : 0);
  }

  Future<void> _openCamera(int index) async {
    final old = _controller;
    _controller = null;
    if (mounted) setState(() => _starting = true);
    await old?.dispose();

    final controller = CameraController(_cameras[index], ResolutionPreset.high, enableAudio: false);
    try {
      await controller.initialize();
    } catch (e) {
      await controller.dispose();
      _setCameraError(e);
      return;
    }
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _cameraIndex = index;
      _starting = false;
      _cameraError = null;
    });
  }

  void _setCameraError(Object error) {
    if (!mounted) return;
    // Detail asli dicetak ke console (F12) untuk memudahkan pengecekan.
    debugPrint('[RVPA] Kamera gagal dibuka: $error');
    var message = 'Kamera tidak bisa dibuka. Pakai tombol Galeri di bawah, atau coba lagi.';
    final text = error.toString().toLowerCase();
    if (text.contains('permission') || text.contains('denied') || text.contains('notallowed')) {
      message = 'Izin kamera ditolak. Izinkan kamera di browser atau pengaturan HP, lalu coba lagi.';
    } else if (text.contains('notreadable') ||
        text.contains('trackstart') ||
        text.contains('in use') ||
        text.contains('could not start')) {
      message = 'Kamera sedang dipakai aplikasi atau tab lain. Tutup dulu (Zoom, Teams, tab RVPA lama), lalu coba lagi.';
    } else if (text.contains('notfound') || text.contains('tidak ditemukan')) {
      message = 'Kamera tidak ditemukan di perangkat ini.';
    } else if (kIsWeb && text.contains('notsupported')) {
      message = 'Browser ini tidak mengizinkan kamera langsung (biasanya karena dibuka lewat http di HP).';
    }
    setState(() {
      _starting = false;
      _cameraError = message;
    });
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _starting) return;
    await _openCamera((_cameraIndex + 1) % _cameras.length);
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _step = _Step.preview;
      });
      unawaited(_safely(controller.pausePreview));
    } catch (_) {
      if (mounted) showMessage(context, 'Foto gagal diambil. Coba lagi.');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  /// Cadangan: pilih dari galeri, atau kamera bawaan HP lewat image_picker.
  Future<void> _pick(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1600,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _step = _Step.preview;
      });
      final controller = _controller;
      if (controller != null) unawaited(_safely(controller.pausePreview));
    } catch (_) {
      if (mounted) showMessage(context, 'Foto tidak bisa dibuka. Coba lagi.');
    }
  }

  Future<void> _retake() async {
    setState(() {
      _photo = null;
      _result = null;
      _step = _Step.camera;
    });
    final controller = _controller;
    if (controller != null) {
      await _safely(controller.resumePreview);
    } else if (_cameraError == null) {
      await _startCamera();
    }
  }

  static Future<void> _safely(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }

  // --------------------------------------------------------- analisis
  Future<void> _analyze() async {
    final photo = _photo;
    if (photo == null) return;
    setState(() => _step = _Step.analyzing);
    // Tunggu layar menggambar animasi loading dulu sebelum proses berat dimulai.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    try {
      final out = await skinAnalyzer.analyze(photo);
      if (!mounted) return;
      setState(() {
        _result = ScanResult(
          scannedAt: DateTime.now(),
          label: out.label,
          confidence: out.confidence,
          modelVersion: out.modelVersion,
          inferenceMs: out.inferenceMs,
          lesionCount: out.lesionCount,
        );
        _photo = null; // foto wajah dibuang setelah dianalisis
        _step = _Step.result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _step = _Step.preview);
      showMessage(context, e is AnalysisException ? e.message : 'Analisis gagal. Coba lagi.');
    }
  }

  Future<void> _save() async {
    final result = _result;
    if (result == null || _saving) return;
    setState(() => _saving = true);
    final ok = await runGuarded(context, () => store.saveScan(result));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      showMessage(context, 'Hasil disimpan ke riwayat');
      Navigator.pop(context); // kembali ke Riwayat analisis
    }
  }

  Future<void> _close() async {
    if (_result != null) {
      final leave = await confirmDialog(
        context,
        title: 'Keluar tanpa menyimpan?',
        message: 'Hasil scan ini belum disimpan ke riwayat.',
      );
      if (!leave || !mounted) return;
    }
    Navigator.pop(context);
  }

  // ------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _result == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        body: SafeArea(
          // Di layar lebar (laptop) isi scan dibatasi selebar ini supaya
          // bingkai kamera tidak membesar memenuhi layar.
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: _step == _Step.result ? _buildResult() : _buildCamera(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResult() {
    return AnalysisResultView(
      result: _result!,
      onBack: _close,
      footer: Column(
        children: [
          RvpaButton(label: 'Simpan hasil', loading: _saving, onPressed: _save),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _saving ? null : _retake,
            icon: const Icon(Icons.photo_camera_outlined, size: 18, color: AppColors.pink),
            label: const Text('Scan ulang', style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _buildCamera() {
    final preview = _step == _Step.preview || _step == _Step.analyzing;
    final analyzing = _step == _Step.analyzing;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          children: [
            CircleBackButton(onPressed: analyzing ? null : (preview ? _retake : _close)),
            const SizedBox(width: 12),
            const Text('Scan wajah', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 18),
        Text(preview ? 'Periksa fotomu' : 'Kenali kulitmu lebih dekat', style: AppText.serif(size: 22)),
        const SizedBox(height: 4),
        Text(
          preview ? 'Pastikan wajah terlihat jelas dan terang.' : 'Posisikan wajah di dalam bingkai.',
          style: AppText.caption,
        ),
        const SizedBox(height: 16),
        AspectRatio(
          aspectRatio: 0.85,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Container(
              color: AppColors.dark,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (preview && _photo != null)
                    Image.memory(_photo!, fit: BoxFit.cover)
                  else
                    _buildLiveArea(),
                  if (!preview && _controller != null) const CustomPaint(painter: _FaceFramePainter()),
                  if (analyzing)
                    Container(
                      color: const Color(0x99000000),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Colors.white),
                          SizedBox(height: 14),
                          Text('Menganalisis kulit...', style: TextStyle(color: Colors.white)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: AppColors.pinkSoft, borderRadius: BorderRadius.circular(12)),
          child: const Row(
            children: [
              Icon(Icons.wb_sunny_outlined, size: 15, color: AppColors.pink),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cahaya alami, tanpa makeup atau filter. Dekatkan wajah ke kamera.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.pinkDark),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (preview)
          Row(
            children: [
              Expanded(
                child: RvpaButton(label: 'Ambil ulang', outlined: true, onPressed: analyzing ? null : _retake),
              ),
              const SizedBox(width: 12),
              Expanded(child: RvpaButton(label: 'Analisis', loading: analyzing, onPressed: _analyze)),
            ],
          )
        else
          _buildCameraControls(),
        const SizedBox(height: 14),
        const Text(
          'Foto hanya diproses di perangkatmu dan tidak disimpan. Hasilnya indikasi visual, bukan diagnosis medis.',
          textAlign: TextAlign.center,
          style: AppText.tiny,
        ),
      ],
    );
  }

  /// Isi bingkai saat belum ada foto: video kamera, loading, atau pesan error.
  Widget _buildLiveArea() {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      // Kamera HP melaporkan rasio landscape; saat HP tegak rasionya dibalik.
      var ratio = controller.value.aspectRatio;
      if (!kIsWeb && MediaQuery.orientationOf(context) == Orientation.portrait) {
        ratio = 1 / ratio;
      }
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: 1000 * ratio, height: 1000, child: CameraPreview(controller)),
      );
    }
    if (_starting) {
      return const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 14),
          Text('Membuka kamera...', style: TextStyle(color: Colors.white70, fontSize: 12)),
          SizedBox(height: 4),
          Text('Izinkan akses kamera jika diminta', style: TextStyle(color: Colors.white38, fontSize: 11)),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.no_photography_outlined, color: Colors.white70, size: 36),
          const SizedBox(height: 12),
          Text(
            _cameraError ?? 'Kamera tidak bisa dibuka.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _startCamera,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white54),
            ),
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraControls() {
    final cameraReady = _controller != null && !_starting;
    // Kalau kamera langsung gagal, tombol tengah memakai kamera bawaan HP / pilih file.
    final VoidCallback? shutter = cameraReady
        ? _capture
        : (_cameraError != null ? () => _pick(ImageSource.camera) : null);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RoundIcon(
          icon: Icons.photo_library_outlined,
          label: 'Galeri',
          onTap: () => _pick(ImageSource.gallery),
        ),
        GestureDetector(
          onTap: _capturing ? null : shutter,
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: shutter == null ? AppColors.border : AppColors.pink, width: 2),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: shutter == null ? AppColors.textLight : AppColors.pink,
                    shape: BoxShape.circle,
                  ),
                  child: _capturing
                      ? const Padding(
                          padding: EdgeInsets.all(18),
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_camera_outlined, color: Colors.white),
                ),
              ),
              const SizedBox(height: 6),
              const Text('Ambil foto', style: AppText.label),
            ],
          ),
        ),
        _RoundIcon(
          icon: Icons.cameraswitch_outlined,
          label: 'Ganti',
          onTap: cameraReady && _cameras.length > 1 ? _switchCamera : null,
        ),
      ],
    );
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _RoundIcon({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          IconButton(
            onPressed: onTap,
            tooltip: label,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.pinkSoft,
              disabledBackgroundColor: const Color(0xFFF4F1F2),
              fixedSize: const Size(48, 48),
            ),
            icon: Icon(icon, color: onTap == null ? AppColors.textLight : AppColors.pink, size: 22),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppText.tiny),
        ],
      ),
    );
  }
}

/// Bingkai wajah: sudut-sudut putih + oval putus-putus.
class _FaceFramePainter extends CustomPainter {
  const _FaceFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    final frame = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * 0.62,
      height: size.height * 0.72,
    );
    const c = 26.0;
    final corners = [
      [frame.topLeft, const Offset(c, 0), const Offset(0, c)],
      [frame.topRight, const Offset(-c, 0), const Offset(0, c)],
      [frame.bottomLeft, const Offset(c, 0), const Offset(0, -c)],
      [frame.bottomRight, const Offset(-c, 0), const Offset(0, -c)],
    ];
    for (final corner in corners) {
      canvas.drawLine(corner[0], corner[0] + corner[1], white);
      canvas.drawLine(corner[0], corner[0] + corner[2], white);
    }

    final dash = Paint()
      ..color = const Color(0xFFF7A8C4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final oval = Path()..addOval(frame.deflate(18));
    for (final metric in oval.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 5), dash);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
