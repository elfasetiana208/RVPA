import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../theme/app_theme.dart';
import '../main_shell.dart';
import 'login_screen.dart';

/// Screen 1 - Splash.
/// Animasi "satu garis": garis digambar mengikuti kontur ilustrasi wajah,
/// mulai dari pipi dan berakhir di bahu. Setelah itu: jika sesi login masih
/// tersimpan, data dimuat dan langsung ke Beranda; jika tidak, ke Login.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  static const Color bg = Color(0xFFFDE9F0);

  /// Rasio aspek ilustrasi (491x847) supaya wajah tidak terdistorsi.
  static const double _faceAspect = 491 / 847;

  /// Tinggi ilustrasi di splash dan tinggi logo di halaman Login.
  static const double _faceHeight = 230;
  static const double _logoHeight = 72;

  /// Pengukur posisi layout ilustrasi (untuk animasi mengecil ke atas).
  final GlobalKey _faceBoxKey = GlobalKey();

  late final AnimationController _controller;
  late final Animation<double> _letters;
  late final Animation<double> _tagline;
  late final Animation<double> _line;
  late final Animation<double> _lift;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 7000));
    _letters = CurvedAnimation(parent: _controller, curve: const Interval(0.68, 0.75));
    _tagline = CurvedAnimation(parent: _controller, curve: const Interval(0.76, 0.82, curve: Curves.easeIn));
    _line = CurvedAnimation(parent: _controller, curve: const Interval(0.83, 0.87, curve: Curves.easeOut));
    // Setelah semua teks muncul, wajah mengecil dan naik ke posisi logo Login.
    _lift = CurvedAnimation(parent: _controller, curve: const Interval(0.885, 1.0, curve: Curves.easeInOut));
    _start();
  }

  Future<void> _start() async {
    // Data dimuat bersamaan dengan animasi supaya tidak menunggu dua kali.
    final loading = _loadSession();
    await _controller.forward();
    final loggedIn = await loading;
    // Tahan sebentar ilustrasi yang sudah selesai sebelum pindah layar.
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, _, _) => loggedIn ? const MainShell() : const LoginScreen(),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  Future<bool> _loadSession() async {
    if (!store.hasSession) return false;
    try {
      await store.loadAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      body: SizedBox.expand(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  key: _faceBoxKey,
                  height: _faceHeight,
                  child: Transform.translate(
                    offset: Offset(0, _liftOffset(context)),
                    child: Transform.scale(
                      scale: 1 - (1 - _logoHeight / _faceHeight) * _lift.value,
                      child: AspectRatio(
                        aspectRatio: _faceAspect,
                        child: ClipRect(
                          child: CustomPaint(
                            painter: _OneLineFacePainter(
                              t: _controller.value,
                              inkColor: AppColors.dark,
                              accentColor: AppColors.pink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                _buildWordmark(),
                const SizedBox(height: 10),
                Opacity(
                  opacity: _tagline.value,
                  child: const Text(
                    'Bloom into your best skin',
                    style: TextStyle(fontSize: 13, color: AppColors.textGrey, letterSpacing: 0.3),
                  ),
                ),
                const SizedBox(height: 26),
                Container(width: 40 * _line.value, height: 2, color: AppColors.pink),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Geser vertikal wajah supaya berakhir di posisi logo halaman Login
  /// (SafeArea + padding 48 + setengah tinggi logo).
  double _liftOffset(BuildContext context) {
    if (_lift.value == 0) return 0;
    final box = _faceBoxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    final media = MediaQuery.of(context);
    final target = media.padding.top + 48 + _logoHeight / 2;
    final center = box.localToGlobal(Offset.zero) + Offset(box.size.width / 2, box.size.height / 2);
    return (target - center.dy) * _lift.value;
  }

  Widget _buildWordmark() {
    const word = 'RVPA';
    final shown = (_letters.value * word.length).ceil().clamp(0, word.length);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(word.length, (i) {
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: i < shown ? 1 : 0,
          child: Text(word[i], style: AppText.serif(size: 40, color: AppColors.pink)),
        );
      }),
    );
  }
}

/// Animasi "satu garis" untuk ilustrasi wajah.
///
/// Garis digambar progresif mengikuti kontur wajah ([_strokes] adalah hasil
/// trace dari face_line.jpg, koordinat ternormalisasi 0..1, diurutkan sesuai
/// alur menggambar: pipi -> kepala -> mata -> hidung -> bibir -> bahu).
class _OneLineFacePainter extends CustomPainter {
  _OneLineFacePainter({
    required this.t,
    required this.inkColor,
    required this.accentColor,
  });

  /// Progres animasi keseluruhan (0..1).
  final double t;
  final Color inkColor;
  final Color accentColor;

  /// Polyline ternormalisasi (x/W, y/H) hasil trace kontur face_line.jpg,
  /// diurutkan dari goresan terpanjang.
  static const List<List<double>> _strokes = [
    [0.0485, 0.4156, 0.0982, 0.3117, 0.1124, 0.2633, 0.1100, 0.2161, 0.1026, 0.1854, 0.0851, 0.1617, 0.0733, 0.1523],
    [0.0754, 0.1523, 0.0697, 0.1537, 0.0672, 0.1570, 0.0672, 0.1736, 0.0745, 0.1960, 0.1006, 0.2420, 0.1100, 0.2468],
    [0.1120, 0.2645, 0.1214, 0.2671, 0.1418, 0.2857, 0.1792, 0.3129, 0.2424, 0.3483, 0.2953, 0.3745, 0.3829, 0.4125, 0.4481, 0.4366, 0.4868, 0.4468, 0.5234, 0.4522, 0.5418, 0.4534, 0.5723, 0.4489, 0.5866, 0.4434, 0.5996, 0.4345, 0.6122, 0.4191, 0.6171, 0.4073, 0.6171, 0.3825, 0.6077, 0.3627, 0.5764, 0.3365, 0.5519, 0.3223, 0.5336, 0.3148, 0.5092, 0.3074, 0.5010, 0.3081],
    [0.6802, 0.2338, 0.7128, 0.2373, 0.7271, 0.2364, 0.7413, 0.2314, 0.7503, 0.2220, 0.7552, 0.2031, 0.7536, 0.1901, 0.7352, 0.1464, 0.7332, 0.1074, 0.7426, 0.0803, 0.7556, 0.0638, 0.7699, 0.0519, 0.7862, 0.0413, 0.8147, 0.0298, 0.8534, 0.0208, 0.8900, 0.0165, 0.9287, 0.0165, 0.9491, 0.0198, 0.9666, 0.0283, 0.9707, 0.0366, 0.9682, 0.0484, 0.9373, 0.0826, 0.9267, 0.1039, 0.9238, 0.1287, 0.9328, 0.1641, 0.9328, 0.1830, 0.9251, 0.2066, 0.9120, 0.2279, 0.8786, 0.2645, 0.8175, 0.3176, 0.6904, 0.4109],
    [0.4969, 0.2916, 0.5621, 0.2834, 0.6171, 0.2798, 0.6741, 0.2893, 0.7108, 0.2893, 0.7291, 0.2926, 0.7450, 0.3022, 0.7475, 0.3117, 0.7393, 0.3169, 0.7128, 0.3183, 0.6965, 0.3159, 0.6395, 0.3152, 0.5845, 0.3074, 0.5214, 0.3015, 0.5031, 0.2970, 0.4969, 0.2916],
    [0.9226, 0.1299, 0.8839, 0.1346, 0.8595, 0.1346, 0.7902, 0.1211, 0.7597, 0.1190, 0.7560, 0.1157, 0.7739, 0.1015, 0.8004, 0.0911, 0.8513, 0.0826, 0.8921, 0.0876, 0.9267, 0.1027],
    [0.7128, 0.3188, 0.7222, 0.3270, 0.7222, 0.3377, 0.7149, 0.3447, 0.6986, 0.3535, 0.6741, 0.3606, 0.6578, 0.3625, 0.6293, 0.3636, 0.6049, 0.3613],
    [0.6680, 0.2893, 0.6802, 0.2385, 0.6802, 0.2267, 0.6749, 0.2113, 0.6648, 0.1983, 0.6534, 0.1908, 0.6334, 0.1828, 0.6049, 0.1795, 0.5804, 0.1854, 0.5674, 0.1936, 0.5601, 0.2043, 0.5646, 0.2220, 0.5743, 0.2290, 0.5866, 0.2333, 0.6110, 0.2338, 0.6395, 0.2302, 0.6802, 0.2314],
    [0.6721, 0.2893, 0.6758, 0.2999, 0.6945, 0.3152],
    [0.7189, 0.3412, 0.7067, 0.3506, 0.6864, 0.3577],
    [0.6029, 0.3601, 0.5764, 0.3554, 0.5365, 0.3384, 0.5100, 0.3211, 0.5010, 0.3081],
    [0.8391, 0.2999, 0.8656, 0.2763],
    [0.0485, 0.4156, 0.0305, 0.4640, 0.0285, 0.4959, 0.0432, 0.5289, 0.0623, 0.5476, 0.0855, 0.5591, 0.1181, 0.5688, 0.1568, 0.5766, 0.2546, 0.5856, 0.5255, 0.6009, 0.6232, 0.6113, 0.6843, 0.6248, 0.7149, 0.6361, 0.7475, 0.6541, 0.7735, 0.6789, 0.7906, 0.7107, 0.8004, 0.7580, 0.7984, 0.7863, 0.7841, 0.8430, 0.7723, 0.8749, 0.7422, 0.9327, 0.7067, 0.9858],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || _strokes.isEmpty) return;

    // Path tiap goresan, diskalakan ke ukuran widget.
    final metrics = <ui.PathMetric>[];
    for (final s in _strokes) {
      final path = Path()..moveTo(s[0] * size.width, s[1] * size.height);
      for (var i = 2; i < s.length; i += 2) {
        path.lineTo(s[i] * size.width, s[i + 1] * size.height);
      }
      metrics.addAll(path.computeMetrics());
    }
    final total = metrics.fold<double>(0, (sum, m) => sum + m.length);

    // Goresan demi goresan mengikuti kontur wajah.
    final draw = const Interval(0.04, 0.66, curve: Curves.easeInOut).transform(t);

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..color = inkColor;
    var remaining = total * draw;
    Offset? tip;
    for (final m in metrics) {
      if (remaining <= 0) break;
      final len = math.min(remaining, m.length);
      canvas.drawPath(m.extractPath(0, len), linePaint);
      tip = m.getTangentForOffset(len)?.position;
      remaining -= len;
    }

    // Titik ujung pena: muncul dulu di pipi sebelum garis mulai bergerak.
    if (draw < 1) {
      final pen = tip ?? Offset(_strokes.first[0] * size.width, _strokes.first[1] * size.height);
      final dotScale = const Interval(0.0, 0.04, curve: Curves.easeOut).transform(t);
      if (dotScale > 0) {
        canvas.drawCircle(pen, 2.4 * dotScale, Paint()..color = accentColor);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OneLineFacePainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.inkColor != inkColor ||
      oldDelegate.accentColor != accentColor;
}
