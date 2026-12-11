import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/calendar.dart';
import '../../widgets/common.dart';

/// Screen 10 - Skin Diary.
/// Warna kalender = progres rutinitas harian (dari routine_logs).
/// Produk per tanggal = langkah yang dicentang pada tanggal itu.
class SkinDiaryScreen extends StatefulWidget {
  const SkinDiaryScreen({super.key});

  @override
  State<SkinDiaryScreen> createState() => _SkinDiaryScreenState();
}

class _SkinDiaryScreenState extends State<SkinDiaryScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  DateTime _month = DateTime(today.year, today.month);
  DateTime? _selected;
  final _note = TextEditingController();
  bool _editing = false;
  bool _justSaved = false;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _changeMonth(DateTime m) async {
    setState(() => _month = m);
    await runGuarded(context, () => store.loadMonth(m));
  }

  Future<void> _select(DateTime date) async {
    if (date.isAfter(today)) {
      showMessage(context, 'Diary hanya bisa diisi sampai hari ini');
      return;
    }
    final existing = store.diaryFor(date);
    setState(() {
      _selected = date;
      _note.text = existing?.notes ?? '';
      _editing = existing == null;
      _justSaved = false;
    });
    if (store.logsFor(date) == null) {
      await runGuarded(context, () => store.loadDay(date));
    }
  }

  Future<void> _save() async {
    final date = _selected!;
    if (_note.text.trim().isEmpty) {
      showMessage(context, 'Tulis catatan dulu sebelum menyimpan');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final ok = await runGuarded(context, () => store.saveDiary(date, _note.text.trim()));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _editing = false;
        _justSaved = true;
      }
    });
  }

  Future<void> _delete() async {
    final date = _selected!;
    if (store.diaryFor(date) == null) {
      _note.clear();
      return;
    }
    final ok = await confirmDialog(context, title: 'Hapus catatan?', message: 'Catatan diary tanggal ini akan dihapus.');
    if (!ok || !mounted) return;
    final deleted = await runGuarded(context, () => store.deleteDiary(date));
    if (!mounted || !deleted) return;
    setState(() {
      _note.clear();
      _editing = true;
      _justSaved = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Consumer<AppStore>(
          builder: (context, store, _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
              children: [
                Text('Skin Diary', style: AppText.serif(size: 26)),
                const SizedBox(height: 4),
                Text(
                  _justSaved ? 'Diary berhasil disimpan' : 'Catat rutinitas dan kondisi kulitmu.',
                  style: TextStyle(fontSize: 12, color: _justSaved ? AppColors.greenText : AppColors.textGrey),
                ),
                const SizedBox(height: 16),
                _buildCalendar(),
                if (_selected != null) ...[
                  const SizedBox(height: 22),
                  _buildDayDetail(_selected!),
                ],
              ],
            );
          },
        ),
      ),
      floatingActionButton: _selected == null
          ? FloatingActionButton(
              onPressed: () => _select(today),
              backgroundColor: AppColors.pink,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              child: const Icon(Icons.add_rounded, size: 30),
            )
          : null,
    );
  }

  Widget _buildCalendar() {
    return RvpaCard(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
      child: Column(
        children: [
          MonthHeader(month: _month, onChanged: _changeMonth),
          MonthGrid(
            month: _month,
            rowHeight: 42,
            dayBuilder: (date, _) {
              final progress = date.isAfter(today) ? null : store.progressFor(date);
              Color bg = Colors.transparent;
              Color fg = AppColors.textLight;
              if (progress != null) {
                fg = AppColors.text;
                if (progress.ratio >= 1) {
                  bg = AppColors.green;
                } else if (progress.done > 0) {
                  bg = AppColors.yellow;
                } else {
                  bg = AppColors.pinkSoft;
                }
              }
              final selected = _selected != null && isSameDay(date, _selected!);
              final isToday = isSameDay(date, today);
              final hasNote = store.diaryFor(date) != null;
              return GestureDetector(
                onTap: () => _select(date),
                child: SizedBox(
                  width: 36,
                  height: 40,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: bg,
                          border: selected || isToday
                              ? Border.all(color: AppColors.pink, width: selected ? 2 : 1)
                              : null,
                        ),
                        child: Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: progress != null ? FontWeight.w600 : FontWeight.w400,
                            color: fg,
                          ),
                        ),
                      ),
                      if (hasNote)
                        Positioned(
                          bottom: 0,
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: const BoxDecoration(color: AppColors.pink, shape: BoxShape.circle),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Legend(color: AppColors.green, label: '100%'),
              SizedBox(width: 14),
              _Legend(color: AppColors.yellow, label: '1-99%'),
              SizedBox(width: 14),
              _Legend(color: AppColors.pinkSoft, label: '0%'),
              SizedBox(width: 14),
              _Legend(color: AppColors.pink, label: 'ada catatan', dot: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayDetail(DateTime date) {
    final progress = store.progressFor(date);
    final logs = store.logsFor(date);
    List<RoutineLog> used(Session s) => store.sessionLogs(date, s).where((l) => l.isDone).toList();
    final saved = store.diaryFor(date) != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(formatFullDate(date), style: AppText.section)),
            if (progress != null)
              Tag(
                '${(progress.ratio * 100).round()}%',
                background: progress.ratio >= 1 ? AppColors.green : AppColors.yellow,
                foreground: progress.ratio >= 1 ? AppColors.greenText : AppColors.yellowText,
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (logs == null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator(color: AppColors.pink)),
          )
        else ...[
          _UsedProductsCard(session: Session.morning, logs: used(Session.morning)),
          const SizedBox(height: 10),
          _UsedProductsCard(session: Session.evening, logs: used(Session.evening)),
        ],
        const SizedBox(height: 10),
        RvpaCard(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('Catatan diary', style: AppText.label),
                  const Spacer(),
                  IconButton(
                    onPressed: _busy ? null : _delete,
                    tooltip: 'Hapus catatan',
                    icon: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(color: AppColors.pinkSoft, shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded, size: 14, color: AppColors.pink),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _editing
                    ? TextField(
                        controller: _note,
                        maxLines: 5,
                        minLines: 4,
                        style: AppText.body,
                        decoration: const InputDecoration(
                          hintText: 'Bagaimana kondisi kulitmu hari ini?',
                          hintStyle: TextStyle(fontSize: 13, color: AppColors.textLight),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 80),
                        child: Text(store.diaryFor(date)?.notes ?? '', style: AppText.body),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _editing
            ? RvpaButton(label: 'Simpan', icon: Icons.edit_outlined, loading: _busy, onPressed: _save)
            : RvpaButton(
                label: saved ? 'Edit diary' : 'Tulis diary',
                onPressed: () => setState(() => _editing = true),
              ),
      ],
    );
  }
}

class _UsedProductsCard extends StatelessWidget {
  final Session session;
  final List<RoutineLog> logs;
  const _UsedProductsCard({required this.session, required this.logs});

  @override
  Widget build(BuildContext context) {
    return RvpaCard(
      color: AppColors.pinkLight,
      borderColor: AppColors.pinkSoft,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                session == Session.morning ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
                size: 16,
                color: AppColors.pink,
              ),
              const SizedBox(width: 8),
              Text('${session.label} hari', style: AppText.label),
            ],
          ),
          const SizedBox(height: 8),
          if (logs.isEmpty)
            const Text('•  Belum ada produk dipakai', style: AppText.caption)
          else
            ...logs.map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      const Text('•  ', style: TextStyle(color: AppColors.pink)),
                      Expanded(child: Text(l.productName, style: const TextStyle(fontSize: 12.5))),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dot;
  const _Legend({required this.color, required this.label, this.dot = false});

  @override
  Widget build(BuildContext context) {
    final size = dot ? 5.0 : 10.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: AppText.tiny),
      ],
    );
  }
}
