import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'edit_photo_screen.dart';

/// Screen 12 - Edit Profil.
/// Nama, umur, gender, dan jenis kulit disimpan ke tabel profiles.
/// Email dan password dikelola Supabase Auth (bukan tabel profiles).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  final _formKey = GlobalKey<FormState>();
  late final Profile _initial = store.profile!;
  late final TextEditingController _name = TextEditingController(text: _initial.fullName);
  late final TextEditingController _email = TextEditingController(text: store.email);
  final _password = TextEditingController();
  /// null = umur belum diisi. Roda hanya mengisi umur setelah digeser,
  /// supaya umur kosong tidak tersimpan otomatis sebagai 20.
  late int? _age = _initial.age;
  late Gender? _gender = _initial.gender;
  late SkinType? _skinType = _initial.skinType;
  bool _saving = false;

  static const int _minAge = 10;
  static const int _maxAge = 100;
  late final FixedExtentScrollController _ageController =
      FixedExtentScrollController(
    initialItem: _wheelStart - _minAge,
  );

  /// Posisi awal roda: umur tersimpan, atau 20 jika belum diisi.
  int get _wheelStart {
    final a = _initial.age ?? 20;
    return a < _minAge ? _minAge : (a > _maxAge ? _maxAge : a);
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _ageController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    String? info;
    final current = store.profile!;
    final ok = await runGuarded(context, () async {
      info = await store.updateProfile(
        current.copyWith(fullName: _name.text.trim(), age: _age, gender: _gender, skinType: _skinType),
        newEmail: _email.text.trim(),
        newPassword: _password.text,
      );
    });
    if (!mounted) return;
    if (!ok) {
      setState(() => _saving = false);
      return;
    }
    Navigator.pop(context);
    showMessage(context, info ?? 'Profil diperbarui');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profil')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Center(
              child: GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EditPhotoScreen())),
                child: Consumer<AppStore>(
                  builder: (context, store, _) => Stack(
                    children: [
                      Avatar(photoPath: store.profile?.avatarPath, size: 92, background: AppColors.pinkSoft),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.pink,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.photo_camera_outlined, size: 14, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const FieldLabel('Nama'),
            RvpaTextField(
              controller: _name,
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
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              validator: (v) => (v == null || !v.contains('@')) ? 'Masukkan email yang valid' : null,
            ),
            const FieldLabel('Password baru'),
            RvpaTextField(
              controller: _password,
              hint: 'Kosongkan jika tidak diubah',
              icon: Icons.lock_outline_rounded,
              obscure: true,
              validator: (v) => (v != null && v.isNotEmpty && v.length < 8) ? 'Password minimal 8 karakter' : null,
            ),
            FieldLabel(
              'Umur',
              trailing: Text(
                _age == null ? 'belum diisi · scroll untuk memilih' : 'scroll untuk memilih',
                style: AppText.tiny,
              ),
            ),
            _buildAgeWheel(),
            const FieldLabel('Gender'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: Gender.values
                  .map((g) => SelectChip(label: g.label, selected: _gender == g, onTap: () => setState(() => _gender = g)))
                  .toList(),
            ),
            const FieldLabel('Jenis kulit'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: SkinType.values
                  .map((s) => SelectChip(
                        label: s.label,
                        selected: _skinType == s,
                        onTap: () => setState(() => _skinType = s),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 8),
            const Text('Ditampilkan di kartu profil.', style: AppText.tiny),
            const SizedBox(height: 28),
            RvpaButton(label: 'Simpan perubahan', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }

  Widget _buildAgeWheel() {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: AppColors.pinkSoft, borderRadius: BorderRadius.circular(10)),
          ),
          ListWheelScrollView.useDelegate(
            controller: _ageController,
            itemExtent: 40,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (i) => setState(() => _age = _minAge + i),
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: _maxAge - _minAge + 1,
              builder: (context, i) {
                final value = _minAge + i;
                final selected = value == _age;
                return Center(
                  child: Text(
                    '$value',
                    style: TextStyle(
                      fontSize: selected ? 18 : 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      color: selected ? AppColors.pink : AppColors.textLight,
                    ),
                  ),
                );
              },
            ),
          ),
          const Positioned(
            right: 28,
            child: Text('tahun', style: TextStyle(fontSize: 12, color: AppColors.pink)),
          ),
        ],
      ),
    );
  }
}
