import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../main_shell.dart';

/// Screen 2 - Registrasi.
/// Di Supabase, profil dibuat otomatis oleh trigger dari nama yang dikirim.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    SignUpResult result;
    try {
      result = await store.signUp(_name.text.trim(), _email.text.trim(), _password.text);
    } catch (e) {
      result = SignUpResult(error: friendlyError(e));
    }
    if (!mounted) return;
    setState(() => _loading = false);

    if (!result.ok) {
      showMessage(context, result.error!);
      return;
    }
    if (result.needsEmailConfirmation) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text('Cek email kamu', style: AppText.serif(size: 20)),
          content: const Text(
            'Kami mengirim link konfirmasi ke email kamu. Klik link tersebut, lalu masuk dari halaman Login.',
            style: AppText.body,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Oke')),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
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
      appBar: AppBar(title: const Text('Registrasi')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: [
            Text('Buat akun RVPA', style: AppText.serif(size: 26)),
            const SizedBox(height: 6),
            const Text('Mulai rutinitas skincare yang lebih teratur.', style: AppText.caption),
            const SizedBox(height: 8),
            const FieldLabel('Nama'),
            RvpaTextField(
              controller: _name,
              hint: 'Nama kamu',
              icon: Icons.person_outline_rounded,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Nama wajib diisi';
                if (v.trim().length > 100) return 'Nama maksimal 100 karakter';
                return null;
              },
            ),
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
              hint: 'Minimal 8 karakter',
              icon: Icons.lock_outline_rounded,
              obscure: true,
              validator: (v) => (v == null || v.length < 8) ? 'Password minimal 8 karakter' : null,
            ),
            const SizedBox(height: 36),
            RvpaButton(label: 'Daftar', loading: _loading, onPressed: _register),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Sudah punya akun?', style: AppText.caption),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Masuk',
                    style: TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
