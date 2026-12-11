import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/date_utils.dart';

/// Header bulan dengan tombol sebelumnya / berikutnya.
/// Jika [onTitleTap] diisi, judul bulan bisa diklik (misalnya untuk
/// membuka pilihan bulan & tahun).
class MonthHeader extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final VoidCallback? onTitleTap;

  const MonthHeader({super.key, required this.month, required this.onChanged, this.onTitleTap});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
          icon: const Icon(Icons.chevron_left_rounded),
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: onTitleTap == null
              ? Text(
                  formatMonthYear(month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                )
              : Center(
                  child: InkWell(
                    onTap: onTitleTap,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatMonthYear(month),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          const Icon(Icons.arrow_drop_down_rounded, color: AppColors.pink),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
        IconButton(
          onPressed: () => onChanged(DateTime(month.year, month.month + 1)),
          icon: const Icon(Icons.chevron_right_rounded),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

/// Grid tanggal satu bulan (Senin sebagai awal minggu).
///
/// [dayBuilder] menggambar setiap tanggal. Tanggal dari bulan lain
/// dikirim dengan `inMonth = false`.
class MonthGrid extends StatelessWidget {
  final DateTime month;
  final Widget Function(DateTime date, bool inMonth) dayBuilder;
  final bool showOtherMonthDays;
  final double rowHeight;

  const MonthGrid({
    super.key,
    required this.month,
    required this.dayBuilder,
    this.showOtherMonthDays = false,
    this.rowHeight = 40,
  });

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final cells = ((first.weekday - 1 + daysInMonth) / 7).ceil() * 7;

    return Column(
      children: [
        Row(
          children: shortDayNames
              .map((d) => Expanded(
                    child: Center(
                      child: Text(d, style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < cells / 7; row++)
          SizedBox(
            height: rowHeight,
            child: Row(
              children: List.generate(7, (col) {
                final date = DateTime(start.year, start.month, start.day + row * 7 + col);
                final inMonth = date.month == month.month;
                return Expanded(
                  child: Center(
                    child: inMonth || showOtherMonthDays ? dayBuilder(date, inMonth) : const SizedBox.shrink(),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

/// Dialog pemilih tanggal bergaya RVPA (sesuai frame "Kalender terbuka").
Future<DateTime?> showRvpaDatePicker(
  BuildContext context, {
  required String title,
  required DateTime initialDate,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (_) => _DatePickerDialog(title: title, initialDate: initialDate),
  );
}

class _DatePickerDialog extends StatefulWidget {
  final String title;
  final DateTime initialDate;
  const _DatePickerDialog({required this.title, required this.initialDate});

  @override
  State<_DatePickerDialog> createState() => _DatePickerDialogState();
}

class _DatePickerDialogState extends State<_DatePickerDialog> {
  late DateTime _selected = dateOnly(widget.initialDate);
  late DateTime _month = DateTime(widget.initialDate.year, widget.initialDate.month);

  /// true = sedang memilih bulan & tahun (grid 12 bulan), bukan tanggal.
  bool _pickingMonth = false;
  late int _year = widget.initialDate.year;

  void _openMonthPicker() => setState(() {
        _year = _month.year;
        _pickingMonth = true;
      });

  /// Pindah ke bulan terpilih. Tanggal ikut pindah (hari yang sama,
  /// disesuaikan jika bulan itu lebih pendek), jadi bisa langsung disimpan.
  void _selectMonth(int month) {
    final lastDay = DateTime(_year, month + 1, 0).day;
    final day = _selected.day > lastDay ? lastDay : _selected.day;
    setState(() {
      _month = DateTime(_year, month);
      _selected = DateTime(_year, month, day);
      _pickingMonth = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      // Di layar lebar (laptop) dialog tidak melebar memenuhi layar.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: AppText.label),
              const SizedBox(height: 6),
              Text(formatLongDate(_selected), style: AppText.serif(size: 24, color: AppColors.pinkDark)),
              const SizedBox(height: 12),
              if (_pickingMonth)
                _MonthYearPicker(
                  year: _year,
                  selected: _month,
                  onYearChanged: (y) => setState(() => _year = y),
                  onMonthSelected: _selectMonth,
                )
              else ...[
                // Klik judul bulan untuk langsung memilih bulan & tahun.
                MonthHeader(
                  month: _month,
                  onChanged: (m) => setState(() => _month = m),
                  onTitleTap: _openMonthPicker,
                ),
                MonthGrid(
                  month: _month,
                  showOtherMonthDays: true,
                  dayBuilder: (date, inMonth) {
                    final selected = isSameDay(date, _selected);
                    return GestureDetector(
                      onTap: () => setState(() {
                        _selected = date;
                        if (!inMonth) _month = DateTime(date.year, date.month);
                      }),
                      child: Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected ? AppColors.pinkDark : Colors.transparent,
                        ),
                        child: Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                            color: selected
                                ? Colors.white
                                : inMonth
                                    ? AppColors.text
                                    : AppColors.textLight,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        if (_pickingMonth) {
                          setState(() => _pickingMonth = false);
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      child: Text(
                        _pickingMonth ? 'Kembali' : 'Batal',
                        style: const TextStyle(color: AppColors.pinkDark, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, _selected),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.pink,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Pilih tanggal', style: TextStyle(fontWeight: FontWeight.w600)),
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

/// Pilihan cepat bulan & tahun: tahun digeser dengan panah,
/// bulan dipilih dari grid 12 bulan.
class _MonthYearPicker extends StatelessWidget {
  final int year;
  final DateTime selected;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<int> onMonthSelected;

  const _MonthYearPicker({
    required this.year,
    required this.selected,
    required this.onYearChanged,
    required this.onMonthSelected,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => onYearChanged(year - 1),
              icon: const Icon(Icons.chevron_left_rounded),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Text(
                '$year',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            IconButton(
              onPressed: () => onYearChanged(year + 1),
              icon: const Icon(Icons.chevron_right_rounded),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var row = 0; row < 3; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: List.generate(4, (col) {
                final month = row * 4 + col + 1;
                final isSelected = selected.year == year && selected.month == month;
                final isCurrent = now.year == year && now.month == month;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      onTap: () => onMonthSelected(month),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          color: isSelected
                              ? AppColors.pinkDark
                              : isCurrent
                                  ? AppColors.pinkSoft
                                  : Colors.transparent,
                        ),
                        child: Text(
                          monthNames[month - 1].substring(0, 3),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? Colors.white : AppColors.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}
