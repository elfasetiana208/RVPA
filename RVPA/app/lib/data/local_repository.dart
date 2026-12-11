import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../utils/date_utils.dart';
import 'models.dart';
import 'repository.dart';

/// Data contoh di memori (mode demo, tanpa Supabase).
///
/// Kelas ini meniru aturan database v1.2 supaya aplikasi berperilaku
/// sama dengan saat memakai Supabase:
/// - produk dihapus secara soft delete dan jadwalnya dinonaktifkan,
/// - log rutinitas dibuat per hari dari jadwal aktif (snapshot nama),
/// - log yang belum dicentang hari ini ikut hilang jika jadwal dimatikan,
/// - progres dihitung dari log, foto wajah tidak disimpan.
/// Data kembali ke data contoh setiap aplikasi dimulai ulang.
class LocalRepository implements RvpaRepository {
  LocalRepository() {
    _seed();
  }

  final Random _random = Random();
  String _id() => List.generate(16, (_) => _random.nextInt(16).toRadixString(16)).join();

  final List<_LocalAccount> _accounts = [];
  _LocalAccount? _current;

  _LocalAccount get _me {
    final me = _current;
    if (me == null) throw StateError('Belum login');
    return me;
  }

  final Map<String, Uint8List> _images = {};

  @override
  bool get isRemote => false;

  // ------------------------------------------------------------ akun
  @override
  bool get hasSession => _current != null;

  @override
  String? get currentEmail => _current?.email;

  @override
  Future<String?> signIn(String email, String password) async {
    for (final a in _accounts) {
      if (a.email.toLowerCase() == email.trim().toLowerCase() && a.password == password) {
        _current = a;
        return null;
      }
    }
    return 'Email atau password salah.';
  }

  @override
  Future<SignUpResult> signUp(String fullName, String email, String password) async {
    final exists = _accounts.any((a) => a.email.toLowerCase() == email.trim().toLowerCase());
    if (exists) return const SignUpResult(error: 'Email sudah terdaftar.');
    final id = _id();
    final account = _LocalAccount(
      email: email.trim(),
      password: password,
      profile: Profile(id: id, fullName: fullName),
    );
    _accounts.add(account);
    _current = account;
    return const SignUpResult();
  }

  @override
  Future<void> signOut() async {
    _current = null;
  }

  @override
  Future<String?> updateCredentials({String? email, String? password}) async {
    if (email != null && email.isNotEmpty) _me.email = email;
    if (password != null && password.isNotEmpty) _me.password = password;
    return null;
  }

  // ---------------------------------------------------------- profil
  @override
  Future<Profile> fetchProfile() async => _me.profile;

  @override
  Future<void> updateProfile(Profile profile) async {
    _me.profile = profile;
  }

  // ---------------------------------------------- produk + jadwal
  @override
  Future<List<Product>> fetchProducts() async {
    final list = _me.products.where((p) => p.deletedAt == null).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list.map(_toProduct).toList();
  }

  Product _toProduct(_ProductRow p) => Product(
        id: p.id,
        name: p.name,
        brand: p.brand,
        category: p.category,
        photoPath: p.photoPath,
        openedAt: p.openedAt,
        expiresAt: p.expiresAt,
        schedules: _me.schedules.where((s) => s.productId == p.id).map((s) => s.toModel()).toList(),
      );

  @override
  Future<void> saveProduct(ProductDraft d) async {
    _ProductRow row;
    if (d.id == null) {
      row = _ProductRow(id: _id(), name: d.name, category: d.category, createdAt: DateTime.now());
      _me.products.add(row);
    } else {
      row = _me.products.firstWhere((p) => p.id == d.id);
    }
    row
      ..name = d.name
      ..brand = d.brand
      ..category = d.category
      ..photoPath = d.photoPath
      ..openedAt = d.openedAt
      ..expiresAt = d.expiresAt;

    for (final session in Session.values) {
      final existing = _scheduleOf(row.id, session);
      if (d.sessions.contains(session)) {
        if (existing == null) {
          _me.schedules.add(_ScheduleRow(
            id: _id(),
            productId: row.id,
            session: session,
            repeatDays: {...d.repeatDays},
            stepOrder: d.category.stepOrder,
            isActive: d.isActive,
          ));
        } else {
          existing
            ..repeatDays = {...d.repeatDays}
            ..stepOrder = d.category.stepOrder
            ..isActive = d.isActive;
          _cleanupLogs(existing);
        }
      } else if (existing != null) {
        _deleteSchedule(existing);
      }
    }
  }

  _ScheduleRow? _scheduleOf(String productId, Session session) {
    for (final s in _me.schedules) {
      if (s.productId == productId && s.session == session) return s;
    }
    return null;
  }

  @override
  Future<void> setProductActive(String productId, bool active) async {
    for (final s in _me.schedules.where((s) => s.productId == productId)) {
      s.isActive = active;
      _cleanupLogs(s);
    }
  }

  @override
  Future<void> deleteProduct(String productId) async {
    // Sama dengan ON DELETE CASCADE (jadwal) + ON DELETE SET NULL (log) di database.
    for (final s in _me.schedules.where((s) => s.productId == productId).toList()) {
      _deleteSchedule(s);
    }
    _me.products.removeWhere((p) => p.id == productId);
  }

  /// Sama dengan trigger rvpa_cleanup_routine_logs (update).
  void _cleanupLogs(_ScheduleRow s) {
    _me.logs.removeWhere((l) =>
        l.scheduleId == s.id &&
        !l.isDone &&
        !l.date.isBefore(today) &&
        (!s.isActive || !s.repeatDays.contains(l.date.weekday)));
  }

  /// Sama dengan trigger rvpa_cleanup_routine_logs (delete) + ON DELETE SET NULL.
  void _deleteSchedule(_ScheduleRow s) {
    _me.logs.removeWhere((l) => l.scheduleId == s.id && !l.isDone && !l.date.isBefore(today));
    for (final l in _me.logs.where((l) => l.scheduleId == s.id)) {
      l.scheduleId = null;
    }
    _me.schedules.remove(s);
  }

  // ------------------------------------------------------ rutinitas
  @override
  Future<void> ensureDailyLogs(DateTime date) async => _ensure(_me, dateOnly(date));

  /// Sama dengan fungsi rvpa_ensure_daily_routine_logs.
  void _ensure(_LocalAccount acc, DateTime date) {
    for (final s in acc.schedules) {
      if (!s.isActive || !s.repeatDays.contains(date.weekday)) continue;
      final product = acc.products.firstWhere((p) => p.id == s.productId);
      if (product.deletedAt != null) continue;
      final exists = acc.logs.any((l) => l.scheduleId == s.id && isSameDay(l.date, date));
      if (exists) continue;
      acc.logs.add(_LogRow(
        id: _id(),
        scheduleId: s.id,
        productId: product.id,
        date: date,
        session: s.session,
        productName: product.name,
        brand: product.brand,
        category: product.category,
        stepOrder: s.stepOrder,
      ));
    }
  }

  @override
  Future<List<RoutineLog>> fetchLogs(DateTime from, DateTime to) async {
    final a = dateOnly(from), b = dateOnly(to);
    return _me.logs
        .where((l) => !l.date.isBefore(a) && !l.date.isAfter(b))
        .map((l) => l.toModel())
        .toList();
  }

  @override
  Future<void> setLogDone(String logId, bool done) async {
    _me.logs.firstWhere((l) => l.id == logId).isDone = done;
  }

  @override
  Future<List<DayProgress>> fetchProgress(DateTime from, DateTime to) async {
    final logs = await fetchLogs(from, to);
    final byDate = <String, List<RoutineLog>>{};
    for (final l in logs) {
      byDate.putIfAbsent(dateKey(l.date), () => []).add(l);
    }
    return byDate.values.map((list) => DayProgress.fromLogs(list.first.date, list)).toList();
  }

  // ---------------------------------------------------------- diary
  @override
  Future<List<DiaryEntry>> fetchDiary(DateTime from, DateTime to) async {
    final a = dateOnly(from), b = dateOnly(to);
    return _me.diary.entries
        .map((e) => DiaryEntry(date: parseIsoDate(e.key), notes: e.value))
        .where((e) => !e.date.isBefore(a) && !e.date.isAfter(b))
        .toList();
  }

  @override
  Future<int> countDiary() async => _me.diary.length;

  @override
  Future<void> upsertDiary(DateTime date, String notes) async {
    _me.diary[isoDate(date)] = notes;
  }

  @override
  Future<void> deleteDiary(DateTime date) async {
    _me.diary.remove(isoDate(date));
  }

  // ------------------------------------------------------- reminder
  @override
  Future<List<Reminder>> fetchReminders() async {
    final list = [..._me.reminders]..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
    return list;
  }

  @override
  Future<void> saveReminder(Reminder r) async {
    final i = r.id == null ? -1 : _me.reminders.indexWhere((x) => x.id == r.id);
    if (i == -1) {
      _me.reminders.add(r.copyWith(id: _id()));
    } else {
      _me.reminders[i] = r;
    }
  }

  @override
  Future<void> deleteReminder(String id) async => _me.reminders.removeWhere((r) => r.id == id);

  // ------------------------------------------------- hasil analisis
  @override
  Future<List<ScanResult>> fetchScans() async =>
      [..._me.scans]..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));

  @override
  Future<ScanResult> saveScan(ScanResult result) async {
    final saved = result.withId(_id());
    _me.scans.add(saved);
    return saved;
  }

  @override
  Future<void> deleteScan(String id) async => _me.scans.removeWhere((s) => s.id == id);

  // ----------------------------------------------------------- foto
  @override
  Future<String> uploadImage(ImageBucket bucket, Uint8List bytes) async {
    final path = '${bucket.id}/${_me.profile.id}/${_id()}';
    _images[path] = bytes;
    return path;
  }

  @override
  Future<void> removeImage(ImageBucket bucket, String path) async {
    _images.remove(path);
  }

  @override
  Future<ImageProvider?> imageFor(ImageBucket bucket, String path) async {
    final bytes = _images[path];
    return bytes == null ? null : MemoryImage(bytes);
  }

  // --------------------------------------------------- data contoh
  void _seed() {
    final acc = _LocalAccount(
      email: 'mutiara@email.com',
      password: 'rvpa1234',
      profile: const Profile(
        id: 'demo-user',
        fullName: 'Mutiara',
        age: 21,
        gender: Gender.female,
        skinType: SkinType.combination,
      ),
    );
    _accounts.add(acc);

    final t = today;
    var n = 0;
    void product(
      String name,
      String brand,
      ProductCategory category,
      Set<Session> sessions, {
      int expiresIn = 300,
      int openedAgo = 30,
      Set<int> days = allDays,
      bool active = true,
    }) {
      final id = 'p${++n}';
      acc.products.add(_ProductRow(
        id: id,
        name: name,
        category: category,
        createdAt: DateTime.now().subtract(Duration(minutes: n)),
      )
        ..brand = brand
        ..openedAt = t.subtract(Duration(days: openedAgo))
        ..expiresAt = t.add(Duration(days: expiresIn)));
      for (final s in sessions) {
        acc.schedules.add(_ScheduleRow(
          id: '$id-${s.db}',
          productId: id,
          session: s,
          repeatDays: {...days},
          stepOrder: category.stepOrder,
          isActive: active,
        ));
      }
    }

    const both = {Session.morning, Session.evening};
    product('Gentle Foaming Cleanser', 'Cetaphil', ProductCategory.cleanser, both, expiresIn: 240, openedAgo: 60);
    product('Niacinamide 10% + Zinc 1%', 'The Ordinary', ProductCategory.serum, both, expiresIn: 12, openedAgo: 160);
    product('Daily Moisturizer', 'CeraVe', ProductCategory.moisturizer, {Session.morning});
    product('Sunscreen SPF50', 'Skin Aqua', ProductCategory.sunscreen, {Session.morning}, expiresIn: 45, openedAgo: 90);
    product('Retinol 0.5%', "Paula's Choice", ProductCategory.serum, {Session.evening}, expiresIn: 9, openedAgo: 170);
    product('Gokujyun Hydrating Lotion', 'Hada Labo', ProductCategory.toner, {Session.evening});
    product('Moisturizing Cream', 'CeraVe', ProductCategory.moisturizer, {Session.evening});
    product('Volcanic Clay Mask', 'Innisfree', ProductCategory.other, {Session.evening},
        days: {3, 6}, active: false, expiresIn: 200);

    // Riwayat 20 hari terakhir: log dibuat per hari, sebagian dicentang.
    for (var i = 20; i >= 1; i--) {
      final d = t.subtract(Duration(days: i));
      _ensure(acc, d);
      final pattern = i % 7;
      for (final l in acc.logs.where((l) => isSameDay(l.date, d))) {
        if (pattern == 6) continue; // 0%
        if (l.session == Session.evening && (pattern == 2 || pattern == 4)) continue; // sebagian
        l.isDone = true;
      }
    }
    _ensure(acc, t);
    for (final l in acc.logs.where((l) => isSameDay(l.date, t) && l.session == Session.morning)) {
      if (l.category != ProductCategory.sunscreen) l.isDone = true;
    }

    const notes = [
      'Kulit terasa lembap, ada sedikit kemerahan di pipi setelah retinol.',
      'Muncul satu jerawat kecil di dagu. Tetap rutin pakai niacinamide.',
      'Kulit terasa kencang setelah cuci muka, jangan lupa toner.',
      'Bekas jerawat mulai memudar.',
    ];
    for (var i = 1; i <= 13; i += 2) {
      acc.diary[isoDate(t.subtract(Duration(days: i)))] = notes[(i ~/ 2) % notes.length];
    }

    acc.reminders.addAll([
      const Reminder(id: 'r1', name: 'Pagi', hour: 6, minute: 30, repeatDays: allDays, note: 'Jangan lupa sunscreen sebelum keluar'),
      const Reminder(id: 'r2', name: 'Malam', hour: 21, minute: 0, repeatDays: allDays, note: 'Double cleanse lalu serum'),
      const Reminder(id: 'r3', name: 'Touch-up', hour: 13, minute: 0, repeatDays: {1, 2, 3, 4, 5}, note: 'Reapply sunscreen', isActive: false),
    ]);
  }
}

class _LocalAccount {
  String email;
  String password;
  Profile profile;
  final List<_ProductRow> products = [];
  final List<_ScheduleRow> schedules = [];
  final List<_LogRow> logs = [];
  final Map<String, String> diary = {};
  final List<Reminder> reminders = [];
  final List<ScanResult> scans = [];

  _LocalAccount({required this.email, required this.password, required this.profile});
}

class _ProductRow {
  final String id;
  String name;
  String? brand;
  ProductCategory category;
  String? photoPath;
  DateTime? openedAt;
  DateTime? expiresAt;
  DateTime? deletedAt;
  final DateTime createdAt;

  _ProductRow({required this.id, required this.name, required this.category, required this.createdAt});
}

class _ScheduleRow {
  final String id;
  final String productId;
  final Session session;
  Set<int> repeatDays;
  int stepOrder;
  bool isActive;

  _ScheduleRow({
    required this.id,
    required this.productId,
    required this.session,
    required this.repeatDays,
    required this.stepOrder,
    required this.isActive,
  });

  RoutineSchedule toModel() => RoutineSchedule(
        id: id,
        productId: productId,
        session: session,
        repeatDays: {...repeatDays},
        stepOrder: stepOrder,
        isActive: isActive,
      );
}

class _LogRow {
  final String id;
  String? scheduleId;
  final String? productId;
  final DateTime date;
  final Session session;
  final String productName;
  final String? brand;
  final ProductCategory category;
  final int stepOrder;
  bool isDone = false;

  _LogRow({
    required this.id,
    required this.scheduleId,
    required this.productId,
    required this.date,
    required this.session,
    required this.productName,
    required this.brand,
    required this.category,
    required this.stepOrder,
  });

  RoutineLog toModel() => RoutineLog(
        id: id,
        scheduleId: scheduleId,
        productId: productId,
        date: date,
        session: session,
        productName: productName,
        brand: brand,
        category: category,
        stepOrder: stepOrder,
        isDone: isDone,
      );
}
