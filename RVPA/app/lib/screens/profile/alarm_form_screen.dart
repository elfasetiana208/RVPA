import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/calendar.dart';
import '../../widgets/common.dart';

/// Pengaturan alarm (tambah / edit satu reminder).
/// Bisa berulang di hari tertentu, atau sekali pada satu tanggal,
/// sesuai aturan tabel reminders.
class AlarmFormScreen extends StatefulWidget {
  final Reminder? reminder;
  const AlarmFormScreen({super.key, this.reminder});

  @override
  State<AlarmFormScreen> createState() => _AlarmFormScreenState();
}

class _AlarmFormScreenState extends State<AlarmFormScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  late final TextEditingController _name = TextEditingController(text: widget.reminder?.name ?? '');
  late final TextEditingController _note = TextEditingController(text: widget.reminder?.note ?? '');
  late int _hour = widget.reminder?.hour ?? 6;
  late int _minute = widget.reminder?.minute ?? 30;
  late bool _active = widget.reminder?.isActive ?? true;
  late bool _oneTime = widget.reminder?.isOneTime ?? false;
  late final Set<int> _days = widget.reminder == null || widget.reminder!.isOneTime ? {...allDays} : {...widget.reminder!.repeatDays};
  late DateTime _date = widget.reminder?.remindDate ?? today;
  bool _saving = false;

  bool get _isEdit => widget.reminder != null;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      _hour = picked.hour;
      _minute = picked.minute;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showRvpaDatePicker(context, title: 'Tanggal pengingat', initialDate: _date);
    if (picked == null) return;
    if (picked.isBefore(today)) {
      if (mounted) showMessage(context, 'Pilih hari ini atau tanggal mendatang');
      return;
    }
    setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showMessage(context, 'Nama alarm wajib diisi');
      return;
    }
    if (!_oneTime && _days.isEmpty) {
      showMessage(context, 'Pilih minimal satu hari');
      return;
    }
    final reminder = Reminder(
      id: widget.reminder?.id,
      name: _name.text.trim(),
      hour: _hour,
      minute: _minute,
      repeatDays: _oneTime ? <int>{} : {..._days},
      remindDate: _oneTime ? _date : null,
      note: _note.text.trim(),
      isActive: _active,
    );
    setState(() => _saving = true);
    final ok = await runGuarded(context, () => store.saveReminder(reminder));
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      showMessage(context, 'Alarm disimpan');
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(context, title: 'Hapus alarm?', message: 'Alarm ini akan dihapus.');
    if (!ok || !mounted) return;
    final done = await runGuarded(context, () => store.deleteReminder(widget.reminder!.id!));
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hh = _hour.toString().padLeft(2, '0');
    final mm = _minute.toString().padLeft(2, '0');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan alarm'),
        actions: [
          if (_isEdit)
            IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const FieldLabel('Nama alarm'),
          RvpaTextField(controller: _name, hint: 'Contoh: Skincare pagi'),
          const SizedBox(height: 16),
          RvpaCard(
            onTap: _pickTime,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Waktu pengingat (WIB)', style: AppText.caption),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    '$hh  :  $mm',
                    style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w700, letterSpacing: 1),
                  ),
                ),
                const Center(child: Text('Ketuk untuk ubah waktu', style: AppText.tiny)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          RvpaCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Aktifkan alarm', style: AppText.label),
                          Text('Pengingat menyala sesuai jadwal.', style: AppText.tiny),
                        ],
                      ),
                    ),
                    Switch(value: _active, onChanged: (v) => setState(() => _active = v)),
                  ],
                ),
                const Divider(height: 24, color: AppColors.border),
                Row(
                  children: [
                    SelectChip(label: 'Berulang', selected: !_oneTime, onTap: () => setState(() => _oneTime = false)),
                    const SizedBox(width: 8),
                    SelectChip(label: 'Sekali', selected: _oneTime, onTap: () => setState(() => _oneTime = true)),
                  ],
                ),
                const SizedBox(height: 14),
                if (_oneTime)
                  GestureDetector(
                    onTap: _pickDate,
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.pink),
                        const SizedBox(width: 10),
                        Text(formatFullDate(_date), style: AppText.label),
                        const Spacer(),
                        const Text('Ubah', style: TextStyle(color: AppColors.pink, fontSize: 12)),
                      ],
                    ),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(7, (i) {
                      final day = i + 1;
                      return DayCircle(
                        label: shortDayNames[i],
                        size: 36,
                        selected: _days.contains(day),
                        onTap: () => setState(() {
                          if (!_days.remove(day)) _days.add(day);
                        }),
                      );
                    }),
                  ),
              ],
            ),
          ),
          const FieldLabel('Catatan pengingat'),
          RvpaTextField(controller: _note, hint: 'Contoh: Jangan lupa sunscreen sebelum keluar', maxLines: 3),
          const SizedBox(height: 10),
          const Text(
            'Matikan sakelar untuk menjeda alarm tanpa menghapus waktu dan catatanmu.',
            style: AppText.tiny,
          ),
          const SizedBox(height: 24),
          RvpaButton(label: 'Simpan alarm', loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
