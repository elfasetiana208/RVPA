import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/calendar.dart';
import '../../widgets/common.dart';
import '../../widgets/stored_image.dart';

/// Screen 7 - Tambah Produk / Edit Produk.
///
/// Satu produk disimpan ke tabel products, lalu jadwalnya ke
/// routine_schedules: satu baris per sesi (pagi/malam) dengan hari yang
/// sama. Urutan langkah mengikuti kategori.
class ProductFormScreen extends StatefulWidget {
  final Product? product;
  const ProductFormScreen({super.key, this.product});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _brand;

  late ProductCategory _category;
  late Set<Session> _sessions;
  late bool _everyDay;
  late Set<int> _days;
  DateTime? _opened;
  DateTime? _expiry;
  late bool _active;

  Uint8List? _newPhoto;
  bool _removePhoto = false;
  bool _saving = false;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _brand = TextEditingController(text: p?.brand ?? '');
    _category = p?.category ?? ProductCategory.cleanser;
    _sessions = p == null || p.sessions.isEmpty ? {Session.morning} : {...p.sessions};
    final days = p?.repeatDays ?? allDays;
    _everyDay = days.length == 7;
    _days = _everyDay ? <int>{} : {...days};
    _opened = p?.openedAt;
    _expiry = p?.expiresAt;
    _active = p == null || p.sessions.isEmpty ? true : p.isActive;
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _newPhoto = bytes;
      _removePhoto = false;
    });
  }

  Future<void> _pickDate({required bool opened}) async {
    final current = opened ? _opened : _expiry;
    final picked = await showRvpaDatePicker(
      context,
      title: opened ? 'Tanggal dibuka' : 'Tanggal kedaluwarsa',
      initialDate: current ?? today,
    );
    if (picked == null) return;
    setState(() {
      if (opened) {
        _opened = picked;
      } else {
        _expiry = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    String? error;
    if (_sessions.isEmpty) {
      error = 'Pilih waktu pemakaian (pagi, malam, atau keduanya)';
    } else if (!_everyDay && _days.isEmpty) {
      error = 'Pilih minimal satu hari pemakaian';
    } else if (_opened != null && _expiry != null && _expiry!.isBefore(_opened!)) {
      error = 'Tanggal kedaluwarsa tidak boleh sebelum tanggal dibuka';
    }
    if (error != null) {
      showMessage(context, error);
      return;
    }

    final brand = _brand.text.trim();
    final draft = ProductDraft(
      id: widget.product?.id,
      name: _name.text.trim(),
      brand: brand.isEmpty ? null : brand,
      category: _category,
      photoPath: widget.product?.photoPath,
      openedAt: _opened,
      expiresAt: _expiry,
      sessions: {..._sessions},
      repeatDays: _everyDay ? allDays : {..._days},
      isActive: _active,
    );

    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => store.saveProduct(draft, newPhoto: _newPhoto, removePhoto: _removePhoto),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      showMessage(context, _isEdit ? 'Perubahan disimpan' : 'Produk ditambahkan');
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final daysLeft = _expiry == null ? null : dateOnly(_expiry!).difference(today).inDays;
    final status = expiryStatusFor(daysLeft);

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Produk' : 'Tambah Produk')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            _buildPhoto(),
            const FieldLabel('Nama produk'),
            RvpaTextField(
              controller: _name,
              hint: 'Contoh: Niacinamide 10% + Zinc 1%',
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Nama produk wajib diisi' : null,
            ),
            const FieldLabel('Merek (opsional)'),
            RvpaTextField(controller: _brand, hint: 'Contoh: The Ordinary'),
            const FieldLabel('Kategori'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ProductCategory.values
                  .map((c) => SelectChip(
                        label: c.label,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 6),
            const Text('Urutan langkah rutinitas mengikuti kategori.', style: AppText.tiny),
            const FieldLabel('Waktu pemakaian'),
            Row(
              children: [
                for (final s in Session.values) ...[
                  SelectChip(
                    label: s.label,
                    icon: s == Session.morning ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
                    selected: _sessions.contains(s),
                    onTap: () => setState(() {
                      if (!_sessions.remove(s)) _sessions.add(s);
                    }),
                  ),
                  const SizedBox(width: 8),
                ],
                const Text('Bisa pilih keduanya', style: AppText.tiny),
              ],
            ),
            const FieldLabel('Jadwal pemakaian (hari)'),
            Row(
              children: [
                SelectChip(label: 'Setiap hari', selected: _everyDay, onTap: () => setState(() => _everyDay = true)),
                const SizedBox(width: 8),
                SelectChip(label: 'Hari tertentu', selected: !_everyDay, onTap: () => setState(() => _everyDay = false)),
              ],
            ),
            if (!_everyDay) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (i) {
                  final day = i + 1;
                  return DayCircle(
                    label: shortDayNames[i],
                    selected: _days.contains(day),
                    onTap: () => setState(() {
                      if (!_days.remove(day)) _days.add(day);
                    }),
                  );
                }),
              ),
            ],
            const FieldLabel('Tanggal dibuka (opsional)'),
            _DateField(date: _opened, onTap: () => _pickDate(opened: true), onClear: () => setState(() => _opened = null)),
            const FieldLabel('Tanggal kedaluwarsa'),
            _DateField(date: _expiry, onTap: () => _pickDate(opened: false), onClear: () => setState(() => _expiry = null)),
            if (_expiry == null) ...[
              const SizedBox(height: 6),
              const Text('Isi tanggal kedaluwarsa agar RVPA bisa mengingatkan.', style: AppText.tiny),
            ],
            if (_isEdit && widget.product!.sessions.isNotEmpty) ...[
              const SizedBox(height: 16),
              RoutineToggleCard(value: _active, onChanged: (v) => setState(() => _active = v)),
            ],
            if (daysLeft != null && status != ExpiryStatus.green) ...[
              const SizedBox(height: 16),
              ExpiryWarning(daysLeft: daysLeft),
              const SizedBox(height: 6),
              const Text('Peringatan muncul otomatis dari tanggal kedaluwarsa.', style: AppText.tiny),
            ],
            const SizedBox(height: 24),
            RvpaButton(label: _isEdit ? 'Simpan perubahan' : 'Simpan', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoto() {
    final existing = _removePhoto ? null : widget.product?.photoPath;
    final hasPhoto = _newPhoto != null || existing != null;
    if (!hasPhoto) {
      return DashedBox(
        height: 130,
        onTap: _pickPhoto,
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.photo_camera_outlined, color: AppColors.pink, size: 28),
            SizedBox(height: 8),
            Text('Tambah foto (opsional)', style: TextStyle(fontSize: 12.5, color: AppColors.pink)),
          ],
        ),
      );
    }
    final placeholder = Container(height: 150, color: AppColors.pinkSoft);
    final image = _newPhoto != null
        ? Image.memory(_newPhoto!, height: 150, width: double.infinity, fit: BoxFit.cover)
        : StoredImage(
            bucket: ImageBucket.products,
            path: existing!,
            height: 150,
            width: double.infinity,
            placeholder: placeholder,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 150,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            Positioned(
              right: 10,
              bottom: 10,
              child: Row(
                children: [
                  _PhotoAction(label: 'Hapus', onTap: () => setState(() {
                        _newPhoto = null;
                        _removePhoto = true;
                      })),
                  const SizedBox(width: 8),
                  _PhotoAction(label: 'Ubah foto', onTap: _pickPhoto),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoAction extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _PhotoAction({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.pink)),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final DateTime? date;
  final VoidCallback onTap;
  final VoidCallback onClear;
  const _DateField({required this.date, required this.onTap, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.pink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                date == null ? 'Pilih tanggal (dd/mm/yyyy)' : formatDdMmYyyy(date!),
                style: TextStyle(fontSize: 14, color: date == null ? AppColors.textLight : AppColors.text),
              ),
            ),
            if (date != null)
              IconButton(
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textGrey),
              )
            else
              const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
