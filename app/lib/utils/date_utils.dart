// Fungsi bantu format tanggal berbahasa Indonesia (tanpa package intl).

const List<String> dayNames = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const List<String> shortDayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const List<String> monthNames = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

String _two(int n) => n.toString().padLeft(2, '0');

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime get today => dateOnly(DateTime.now());

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Jumat, 13 November 2026
String formatFullDate(DateTime d) => '${dayNames[d.weekday - 1]}, ${d.day} ${monthNames[d.month - 1]} ${d.year}';

/// 13 November 2026
String formatLongDate(DateTime d) => '${d.day} ${monthNames[d.month - 1]} ${d.year}';

/// 13/11/2026
String formatDdMmYyyy(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';

/// November 2026
String formatMonthYear(DateTime d) => '${monthNames[d.month - 1]} ${d.year}';

/// 06:30
String formatTime(int hour, int minute) => '${_two(hour)}:${_two(minute)}';

/// Kunci unik per tanggal, dipakai untuk menyimpan data harian.
String dateKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Tanggal ISO untuk database: 2026-11-26
String isoDate(DateTime d) => dateKey(d);

/// Membaca tanggal 'yyyy-mm-dd' dari database sebagai tanggal lokal.
DateTime parseIsoDate(String s) {
  final parts = s.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2].substring(0, 2)));
}

/// 26 November 2026, 14.05
String formatDateTime(DateTime d) =>
    '${formatLongDate(d)}, ${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// Hari pertama dan terakhir dalam bulan.
DateTime firstOfMonth(DateTime m) => DateTime(m.year, m.month, 1);
DateTime lastOfMonth(DateTime m) => DateTime(m.year, m.month + 1, 0);
