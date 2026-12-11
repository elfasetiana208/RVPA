import '../utils/date_utils.dart';

// =====================================================================
// Model data RVPA. Setiap kelas mengikuti tabel di database Supabase
// (lihat database/rvpa_schema_v1_2.sql). Nilai yang disimpan di database
// memakai kode bahasa Inggris (misalnya 'morning', 'oily'), sedangkan
// tampilan memakai label bahasa Indonesia.
// =====================================================================

/// Sesi rutinitas (kolom `session`).
enum Session {
  morning('morning', 'Pagi'),
  evening('evening', 'Malam');

  const Session(this.db, this.label);
  final String db;
  final String label;

  static Session fromDb(String v) => Session.values.firstWhere((s) => s.db == v);
}

/// Kategori produk (kolom `products.category`). Urutan enum = urutan
/// langkah rutinitas, sehingga `stepOrder` diambil dari posisinya.
enum ProductCategory {
  cleanser('cleanser', 'Cleanser'),
  toner('toner', 'Toner'),
  serum('serum', 'Serum'),
  moisturizer('moisturizer', 'Moisturizer'),
  sunscreen('sunscreen', 'Sunscreen'),
  other('other', 'Lainnya');

  const ProductCategory(this.db, this.label);
  final String db;
  final String label;

  int get stepOrder => index + 1;

  static ProductCategory fromDb(String? v) =>
      ProductCategory.values.firstWhere((c) => c.db == v, orElse: () => ProductCategory.other);
}

/// Gender (kolom `profiles.gender`).
enum Gender {
  female('female', 'Perempuan'),
  male('male', 'Laki-laki');

  const Gender(this.db, this.label);
  final String db;
  final String label;

  static Gender? fromDb(String? v) {
    for (final g in Gender.values) {
      if (g.db == v) return g;
    }
    return null;
  }
}

/// Jenis kulit (kolom `profiles.skin_type`).
enum SkinType {
  oily('oily', 'Berminyak'),
  dry('dry', 'Kering'),
  combination('combination', 'Kombinasi'),
  sensitive('sensitive', 'Sensitif'),
  normal('normal', 'Normal'),
  unknown('unknown', 'Belum tahu');

  const SkinType(this.db, this.label);
  final String db;
  final String label;

  static SkinType? fromDb(String? v) {
    for (final s in SkinType.values) {
      if (s.db == v) return s;
    }
    return null;
  }
}

/// Status kedaluwarsa, sama dengan view `v_products_expiry`:
/// hijau > 90 hari, kuning 16-90 hari, merah 0-15 hari, kedaluwarsa < 0.
enum ExpiryStatus { unknown, expired, red, yellow, green }

ExpiryStatus expiryStatusFor(int? daysLeft) {
  if (daysLeft == null) return ExpiryStatus.unknown;
  if (daysLeft < 0) return ExpiryStatus.expired;
  if (daysLeft <= 15) return ExpiryStatus.red;
  if (daysLeft <= 90) return ExpiryStatus.yellow;
  return ExpiryStatus.green;
}

/// Label hasil analisis (kolom `scan_results.result_label`).
enum ScanLabel {
  acneIndicated('acne_indicated', 'Terindikasi jerawat'),
  noAcneIndicated('no_acne_indicated', 'Tidak terindikasi jerawat');

  const ScanLabel(this.db, this.label);
  final String db;
  final String label;

  static ScanLabel fromDb(String v) => ScanLabel.values.firstWhere((l) => l.db == v);
}

/// Bucket Supabase Storage untuk foto.
enum ImageBucket {
  avatars('rvpa-avatars'),
  products('rvpa-product-images');

  const ImageBucket(this.id);
  final String id;
}

const Set<int> allDays = {1, 2, 3, 4, 5, 6, 7};

String repeatDaysLabel(Set<int> days) {
  if (days.length == 7) return 'Setiap hari';
  final sorted = days.toList()..sort();
  return sorted.map((d) => shortDayNames[d - 1]).join(', ');
}

// ------------------------------------------------------------- profiles
class Profile {
  final String id;
  final String fullName;
  final int? age;
  final Gender? gender;
  final SkinType? skinType;
  final String? avatarPath;

  const Profile({
    required this.id,
    required this.fullName,
    this.age,
    this.gender,
    this.skinType,
    this.avatarPath,
  });

  Profile copyWith({
    String? fullName,
    int? age,
    Gender? gender,
    SkinType? skinType,
    String? avatarPath,
    bool clearAvatar = false,
  }) =>
      Profile(
        id: id,
        fullName: fullName ?? this.fullName,
        age: age ?? this.age,
        gender: gender ?? this.gender,
        skinType: skinType ?? this.skinType,
        avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      );
}

// ------------------------------------------------ products + schedules
class RoutineSchedule {
  final String id;
  final String productId;
  final Session session;
  final Set<int> repeatDays;
  final int stepOrder;
  final bool isActive;

  const RoutineSchedule({
    required this.id,
    required this.productId,
    required this.session,
    required this.repeatDays,
    required this.stepOrder,
    required this.isActive,
  });

  bool appliesOn(DateTime date) => isActive && repeatDays.contains(date.weekday);
}

class Product {
  final String id;
  final String name;
  final String? brand;
  final ProductCategory category;
  final String? photoPath;
  final DateTime? openedAt;
  final DateTime? expiresAt;
  final List<RoutineSchedule> schedules;

  const Product({
    required this.id,
    required this.name,
    this.brand,
    required this.category,
    this.photoPath,
    this.openedAt,
    this.expiresAt,
    this.schedules = const [],
  });

  Set<Session> get sessions => schedules.map((s) => s.session).toSet();

  /// Toggle "Masuk ke rutinitas": aktif jika ada jadwal yang aktif.
  bool get isActive => schedules.any((s) => s.isActive);

  /// Pagi dan malam memakai hari yang sama di aplikasi.
  Set<int> get repeatDays => schedules.isEmpty ? allDays : schedules.first.repeatDays;

  int? get daysLeft => expiresAt == null ? null : dateOnly(expiresAt!).difference(today).inDays;

  ExpiryStatus get expiryStatus => expiryStatusFor(daysLeft);

  String get timeLabel {
    final s = sessions;
    if (s.length == 2) return 'Pagi & Malam';
    if (s.isEmpty) return 'Belum dijadwalkan';
    return s.first.label;
  }

  String get scheduleLabel => repeatDaysLabel(repeatDays);

  RoutineSchedule? scheduleFor(Session session) {
    for (final s in schedules) {
      if (s.session == session) return s;
    }
    return null;
  }
}

/// Isian form Tambah/Edit Produk sebelum disimpan.
class ProductDraft {
  final String? id;
  final String name;
  final String? brand;
  final ProductCategory category;
  final String? photoPath;
  final DateTime? openedAt;
  final DateTime? expiresAt;
  final Set<Session> sessions;
  final Set<int> repeatDays;
  final bool isActive;

  const ProductDraft({
    this.id,
    required this.name,
    this.brand,
    required this.category,
    this.photoPath,
    this.openedAt,
    this.expiresAt,
    required this.sessions,
    required this.repeatDays,
    required this.isActive,
  });

  ProductDraft withPhoto(String? path) => ProductDraft(
        id: id,
        name: name,
        brand: brand,
        category: category,
        photoPath: path,
        openedAt: openedAt,
        expiresAt: expiresAt,
        sessions: sessions,
        repeatDays: repeatDays,
        isActive: isActive,
      );
}

// ------------------------------------------------------- routine logs
class RoutineLog {
  final String id;
  final String? scheduleId;
  final String? productId;
  final DateTime date;
  final Session session;
  final String productName;
  final String? brand;
  final ProductCategory category;
  final int stepOrder;
  final bool isDone;

  const RoutineLog({
    required this.id,
    this.scheduleId,
    this.productId,
    required this.date,
    required this.session,
    required this.productName,
    this.brand,
    required this.category,
    required this.stepOrder,
    required this.isDone,
  });

  RoutineLog withDone(bool done) => RoutineLog(
        id: id,
        scheduleId: scheduleId,
        productId: productId,
        date: date,
        session: session,
        productName: productName,
        brand: brand,
        category: category,
        stepOrder: stepOrder,
        isDone: done,
      );
}

/// Progres harian, sama dengan view `v_routine_daily_progress`.
class DayProgress {
  final DateTime date;
  final int total;
  final int done;
  final int morningTotal;
  final int morningDone;
  final int eveningTotal;
  final int eveningDone;

  const DayProgress({
    required this.date,
    required this.total,
    required this.done,
    required this.morningTotal,
    required this.morningDone,
    required this.eveningTotal,
    required this.eveningDone,
  });

  double get ratio => total == 0 ? 0 : done / total;

  int totalFor(Session s) => s == Session.morning ? morningTotal : eveningTotal;
  int doneFor(Session s) => s == Session.morning ? morningDone : eveningDone;

  factory DayProgress.fromLogs(DateTime date, List<RoutineLog> logs) {
    int count(bool Function(RoutineLog) test) => logs.where(test).length;
    return DayProgress(
      date: dateOnly(date),
      total: logs.length,
      done: count((l) => l.isDone),
      morningTotal: count((l) => l.session == Session.morning),
      morningDone: count((l) => l.session == Session.morning && l.isDone),
      eveningTotal: count((l) => l.session == Session.evening),
      eveningDone: count((l) => l.session == Session.evening && l.isDone),
    );
  }
}

// ------------------------------------------------------------- diary
class DiaryEntry {
  final DateTime date;
  final String notes;
  const DiaryEntry({required this.date, required this.notes});
}

// ---------------------------------------------------------- reminders
class Reminder {
  final String? id;
  final String name;
  final int hour;
  final int minute;
  final String timezone;

  /// Kosong = pengingat sekali jalan pada [remindDate].
  final Set<int> repeatDays;
  final DateTime? remindDate;
  final String note;
  final bool isActive;

  const Reminder({
    this.id,
    required this.name,
    required this.hour,
    required this.minute,
    this.timezone = 'Asia/Jakarta',
    required this.repeatDays,
    this.remindDate,
    this.note = '',
    this.isActive = true,
  });

  bool get isOneTime => repeatDays.isEmpty;
  bool get isNight => hour >= 18 || hour < 4;

  String get scheduleLabel =>
      isOneTime ? 'Sekali · ${formatLongDate(remindDate!)}' : repeatDaysLabel(repeatDays);

  Reminder copyWith({String? id, bool? isActive}) => Reminder(
        id: id ?? this.id,
        name: name,
        hour: hour,
        minute: minute,
        timezone: timezone,
        repeatDays: repeatDays,
        remindDate: remindDate,
        note: note,
        isActive: isActive ?? this.isActive,
      );
}

// ------------------------------------------------------- scan results
/// Metadata hasil scan. Foto wajah tidak pernah ikut disimpan.
class ScanResult {
  final String? id;
  final DateTime scannedAt;
  final ScanLabel label;

  /// Skor jerawat tertinggi (0-1): skor dari titik yang paling mirip jerawat.
  /// Disimpan di kolom `confidence_score`. Bukan peluang kulit bersih.
  final double? confidence;
  final String? modelVersion;
  final int? inferenceMs;

  /// Jumlah titik jerawat yang lolos ambang. Hanya ada sesaat setelah scan
  /// (tidak disimpan ke database), jadi null untuk data riwayat.
  final int? lesionCount;

  const ScanResult({
    this.id,
    required this.scannedAt,
    required this.label,
    this.confidence,
    this.modelVersion,
    this.inferenceMs,
    this.lesionCount,
  });

  /// Hasil dari analisis contoh (file model tidak bisa dimuat).
  bool get isSample => modelVersion?.startsWith('sample') ?? false;

  ScanResult withId(String newId) => ScanResult(
        id: newId,
        scannedAt: scannedAt,
        label: label,
        confidence: confidence,
        modelVersion: modelVersion,
        inferenceMs: inferenceMs,
        lesionCount: lesionCount,
      );
}
