import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/common.dart';

/// Screen 8 - Rutinitas Pagi dan Malam.
///
/// - Hari ini: daftar dibuat dari jadwal aktif (routine_logs) dan bisa dicentang.
/// - Tanggal lampau: menampilkan riwayat yang tercatat, tetap bisa dicentang.
/// - Tanggal mendatang: hanya rencana dari jadwal, belum bisa dicentang.
class RoutineScreen extends StatefulWidget {
  final Session initialSession;
  const RoutineScreen({super.key, this.initialSession = Session.morning});

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  late Session _session = widget.initialSession;
  DateTime _date = today;
  bool _loading = false;

  List<DateTime> get _week {
    final monday = _date.subtract(Duration(days: _date.weekday - 1));
    return List.generate(7, (i) => DateTime(monday.year, monday.month, monday.day + i));
  }

  @override
  void initState() {
    super.initState();
    _load(_date);
  }

  Future<void> _load(DateTime date) async {
    if (date.isAfter(today)) return;
    setState(() => _loading = true);
    await runGuarded(context, () => store.loadDay(date));
    if (mounted) setState(() => _loading = false);
  }

  void _select(DateTime date) {
    setState(() => _date = date);
    _load(date);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rutinitas')),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          final isFuture = _date.isAfter(today);
          final isToday = isSameDay(_date, today);
          final logs = store.sessionLogs(_date, _session);
          final planned = isFuture ? store.plannedFor(_date, _session) : const <Product>[];
          final total = isFuture ? planned.length : logs.length;
          final done = isFuture ? 0 : logs.where((l) => l.isDone).length;
          final progress = total == 0 ? 0.0 : done / total;
          final loaded = isFuture || store.logsFor(_date) != null;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              Row(
                children: [
                  Text(formatMonthYear(_date), style: AppText.section),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _select(_date.subtract(const Duration(days: 7))),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _select(_date.add(const Duration(days: 7))),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildWeekStrip(),
              const SizedBox(height: 18),
              _buildSessionSwitch(),
              const SizedBox(height: 16),
              RvpaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          isFuture ? 'Rencana rutinitas ${_session.label.toLowerCase()}' : 'Progress rutinitas ${_session.label.toLowerCase()}',
                          style: AppText.label,
                        ),
                        const Spacer(),
                        if (!isFuture)
                          Text(
                            '${(progress * 100).round()}%',
                            style: const TextStyle(color: AppColors.pink, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: AppColors.pinkSoft,
                        color: AppColors.pink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isFuture ? '$total langkah dijadwalkan' : '$done dari $total langkah selesai',
                      style: AppText.tiny,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                isToday ? 'To-do list hari ini' : 'To-do list ${formatLongDate(_date)}',
                style: AppText.section,
              ),
              const SizedBox(height: 12),
              if (!loaded || _loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: AppColors.pink)),
                )
              else if (isFuture)
                ..._plannedTiles(planned)
              else if (logs.isEmpty)
                RvpaCard(
                  child: Text(
                    isToday
                        ? 'Belum ada produk aktif untuk sesi ini. Tambahkan dari Koleksi.'
                        : 'Tidak ada catatan rutinitas di tanggal ini.',
                    style: AppText.caption,
                  ),
                )
              else
                ...logs.map((l) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _StepTile(
                        title: l.productName,
                        brand: l.brand,
                        category: l.category,
                        done: l.isDone,
                        onTap: () => runGuarded(context, () => store.toggleLog(l)),
                      ),
                    )),
              const SizedBox(height: 8),
              Text(
                isFuture
                    ? 'Rencana dari jadwal produk. Bisa dicentang pada harinya.'
                    : 'Hanya produk aktif dengan jadwal di hari tersebut yang tampil.',
                textAlign: TextAlign.center,
                style: AppText.tiny,
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _plannedTiles(List<Product> planned) {
    if (planned.isEmpty) {
      return [const RvpaCard(child: Text('Tidak ada produk dijadwalkan untuk sesi ini.', style: AppText.caption))];
    }
    return planned
        .map((p) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _StepTile(title: p.name, brand: p.brand, category: p.category, done: false, onTap: null),
            ))
        .toList();
  }

  Widget _buildWeekStrip() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: _week.map((d) {
        final selected = isSameDay(d, _date);
        final progress = store.progressFor(d);
        return GestureDetector(
          onTap: () => _select(d),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 42,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? AppColors.pink : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: selected ? AppColors.pink : AppColors.border),
            ),
            child: Column(
              children: [
                Text(
                  shortDayNames[d.weekday - 1],
                  style: TextStyle(fontSize: 10.5, color: selected ? Colors.white : AppColors.textGrey),
                ),
                const SizedBox(height: 4),
                Text(
                  '${d.day}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: progress != null && progress.ratio >= 1
                        ? (selected ? Colors.white : AppColors.greenText)
                        : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSessionSwitch() {
    Widget option(Session session, IconData icon) {
      final selected = _session == session;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _session = session),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected ? AppColors.pink : Colors.transparent,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: selected ? Colors.white : AppColors.pink),
                const SizedBox(width: 8),
                Text(
                  session.label,
                  style: TextStyle(fontWeight: FontWeight.w600, color: selected ? Colors.white : AppColors.pink),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.pinkSoft, borderRadius: BorderRadius.circular(30)),
      child: Row(
        children: [
          option(Session.morning, Icons.wb_sunny_outlined),
          option(Session.evening, Icons.nightlight_outlined),
        ],
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  final String title;
  final String? brand;
  final ProductCategory category;
  final bool done;
  final VoidCallback? onTap;

  const _StepTile({
    required this.title,
    required this.brand,
    required this.category,
    required this.done,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return RvpaCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? AppColors.pink : Colors.white,
              border: Border.all(color: enabled ? AppColors.pink : AppColors.textLight, width: 1.5),
            ),
            child: done ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (brand != null) Text(brand!, style: const TextStyle(fontSize: 11, color: AppColors.pink)),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: done ? AppColors.textGrey : AppColors.text,
                  ),
                ),
              ],
            ),
          ),
          Tag(category.label, background: const Color(0xFFF4F1F3), foreground: AppColors.textGrey),
        ],
      ),
    );
  }
}
