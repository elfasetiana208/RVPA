import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../main_shell.dart';
import 'register_screen.dart';

/// Screen 3 - Login.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    String? error;
    try {
      error = await store.signIn(_email.text, _password.text);
    } catch (e) {
      error = 'Gagal masuk: ${friendlyError(e)}';
    }
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _loading = false;
        _error = error;
      });
      return;
    }
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const MainShell()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            children: [
              Center(
                child: Image.asset(
                  'assets/images/face_line.jpg',
                  height: 72,
                  color: AppColors.background,
                  colorBlendMode: BlendMode.multiply,
                ),
              ),
              const SizedBox(height: 18),
              Text('Selamat datang kembali', textAlign: TextAlign.center, style: AppText.serif(size: 24)),
              const SizedBox(height: 6),
              const Text(
                'Masuk untuk melanjutkan rutinitasmu.',
                textAlign: TextAlign.center,
                style: AppText.caption,
              ),
              const SizedBox(height: 16),
              const FieldLabel('Email'),
              RvpaTextField(
                controller: _email,
                hint: 'nama@email.com',
                icon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                validator: (v) => (v == null || !v.contains('@')) ? 'Masukkan email yang valid' : null,
              ),
              const FieldLabel('Password'),
              RvpaTextField(
                controller: _password,
                hint: 'Password kamu',
                icon: Icons.lock_outline_rounded,
                obscure: true,
                validator: (v) => (v == null || v.isEmpty) ? 'Password wajib diisi' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 12)),
              ],
              const SizedBox(height: 32),
              RvpaButton(label: 'Masuk', loading: _loading, onPressed: _login),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Belum punya akun?', style: AppText.caption),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const RegisterScreen()),
                    ),
                    child: const Text(
                      'Daftar',
                      style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
