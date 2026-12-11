import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../theme/app_theme.dart';
import '../main_shell.dart';
import 'login_screen.dart';

/// Screen 1 - Splash.
/// Animasi logo, lalu: jika sesi login masih tersimpan, data dimuat dan
/// langsung ke Beranda; jika tidak, ke Login.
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

  late final AnimationController _controller;
  late final Animation<double> _draw;
  late final Animation<double> _letters;
  late final Animation<double> _tagline;
  late final Animation<double> _line;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
    _draw = CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.45, curve: Curves.easeInOut));
    _letters = CurvedAnimation(parent: _controller, curve: const Interval(0.45, 0.70));
    _tagline = CurvedAnimation(parent: _controller, curve: const Interval(0.70, 0.88, curve: Curves.easeIn));
    _line = CurvedAnimation(parent: _controller, curve: const Interval(0.80, 1.0, curve: Curves.easeOut));
    _start();
  }

  Future<void> _start() async {
    // Data dimuat bersamaan dengan animasi supaya tidak menunggu dua kali.
    final loading = _loadSession();
    await _controller.forward();
    final loggedIn = await loading;
    await Future.delayed(const Duration(milliseconds: 400));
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
                  height: 170,
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: _draw.value,
                      child: Image.asset(
                        'assets/images/face_line.jpg',
                        height: 170,
                        color: bg,
                        colorBlendMode: BlendMode.multiply,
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
