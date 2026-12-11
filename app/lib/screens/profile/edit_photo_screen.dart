import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// Edit foto profil. Foto disimpan di bucket privat rvpa-avatars.
class EditPhotoScreen extends StatefulWidget {
  const EditPhotoScreen({super.key});

  @override
  State<EditPhotoScreen> createState() => _EditPhotoScreenState();
}

class _EditPhotoScreenState extends State<EditPhotoScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  Uint8List? _newPhoto;
  bool _remove = false;
  bool _saving = false;

  bool get _hasCurrent => store.profile?.avatarPath != null && !_remove;
  bool get _changed => _newPhoto != null || _remove;

  Future<void> _upload() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _newPhoto = bytes;
      _remove = false;
    });
  }

  Future<void> _save() async {
    if (!_changed) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    final ok = await runGuarded(context, () => store.updateAvatar(_newPhoto));
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      showMessage(context, 'Foto profil diperbarui');
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget preview;
    if (_newPhoto != null) {
      preview = ClipOval(child: Image.memory(_newPhoto!, width: 150, height: 150, fit: BoxFit.cover));
    } else if (_hasCurrent) {
      preview = Avatar(photoPath: store.profile!.avatarPath, size: 150, background: AppColors.pinkSoft);
    } else {
      preview = const Avatar(size: 150, background: AppColors.pinkSoft);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Edit foto profil')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            preview,
            const SizedBox(height: 14),
            const Text('Foto profil', style: AppText.caption),
            const SizedBox(height: 24),
            SizedBox(
              width: 200,
              child: RvpaButton(label: 'Unggah foto', outlined: true, height: 44, onPressed: _upload),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: (_newPhoto == null && !_hasCurrent)
                  ? null
                  : () => setState(() {
                        _newPhoto = null;
                        _remove = true;
                      }),
              child: const Text('Hapus foto', style: TextStyle(color: AppColors.pink)),
            ),
            const Spacer(),
            RvpaButton(label: 'Simpan perubahan', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
