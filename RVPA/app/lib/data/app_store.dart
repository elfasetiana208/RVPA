import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../utils/date_utils.dart';
import 'models.dart';
import 'repository.dart';

/// Pusat data aplikasi.
///
/// Layar membaca data dari sini dan mengubah data lewat fungsi di sini.
/// AppStore meneruskan perubahan ke repository (lokal atau Supabase),
/// menyimpan salinan di memori, lalu memanggil [notifyListeners] supaya
/// semua layar yang memakai ListenableBuilder ikut diperbarui.
class AppStore extends ChangeNotifier {
  AppStore(this.repo);

  final RvpaRepository repo;

  bool get isRemote => repo.isRemote;

  Profile? profile;
  String email = '';
  List<Product> products = [];
  List<Reminder> reminders = [];
  List<ScanResult> scans = [];
  int diaryCount = 0;

  final Map<String, List<RoutineLog>> _logs = {};
  final Map<String, DayProgress> _progress = {};
  final Map<String, DiaryEntry> _diary = {};
  final Set<String> _loadedMonths = {};
  final Map<String, Future<ImageProvider?>> _images = {};

  /// Tanggal "hari ini" saat data harian terakhir dimuat.
  DateTime? _loadedDay;

  // ================================================================ akun
  bool get hasSession => repo.hasSession;

  Future<String?> signIn(String email, String password) async {
    final error = await repo.signIn(email, password);
    if (error == null) await loadAll();
    return error;
  }

  Future<SignUpResult> signUp(String name, String email, String password) async {
    final result = await repo.signUp(name, email, password);
    if (result.ok && !result.needsEmailConfirmation && repo.hasSession) await loadAll();
    return result;
  }

  Future<void> signOut() async {
    await repo.signOut();
    profile = null;
    email = '';
    products = [];
    reminders = [];
    scans = [];
    diaryCount = 0;
    _logs.clear();
    _progress.clear();
    _diary.clear();
    _loadedMonths.clear();
    _images.clear();
    _loadedDay = null;
    notifyListeners();
  }

  /// Memuat semua data awal setelah login.
  Future<void> loadAll() async {
    email = repo.currentEmail ?? '';
    final results = await Future.wait([
      repo.fetchProfile(),
      repo.fetchProducts(),
      repo.fetchReminders(),
      repo.fetchScans(),
      repo.countDiary(),
    ]);
    profile = results[0] as Profile;
    products = results[1] as List<Product>;
    reminders = results[2] as List<Reminder>;
    scans = results[3] as List<ScanResult>;
    diaryCount = results[4] as int;
    await loadDay(today);
    await loadMonth(today, force: true);
    _loadedDay = today;
    notifyListeners();
  }

  /// Dipanggil berkala dan saat aplikasi dibuka lagi. Jika tanggal sudah
  /// berganti (lewat tengah malam), tugas hari baru dibuat dan dimuat.
  Future<void> refreshIfNewDay() async {
    final last = _loadedDay;
    if (last == null || !hasSession) return;
    final now = today;
    if (isSameDay(last, now)) return;
    _loadedDay = now; // cegah pemanggilan ganda
    try {
      await loadDay(now);
      await loadMonth(now);
    } catch (e) {
      _loadedDay = last; // dicoba lagi pada pemanggilan berikutnya
      debugPrint('[RVPA] Gagal memuat data hari baru: $e');
    }
  }

  // ============================================================ profil
  Future<String?> updateProfile(Profile updated, {String? newEmail, String? newPassword}) async {
    await repo.updateProfile(updated);
    profile = updated;
    final info = await repo.updateCredentials(email: newEmail, password: newPassword);
    email = repo.currentEmail ?? email;
    notifyListeners();
    return info;
  }

  /// [bytes] null = hapus foto profil.
  Future<void> updateAvatar(Uint8List? bytes) async {
    final current = profile!;
    final oldPath = current.avatarPath;
    String? newPath;
    if (bytes != null) newPath = await repo.uploadImage(ImageBucket.avatars, bytes);
    final updated = bytes == null ? current.copyWith(clearAvatar: true) : current.copyWith(avatarPath: newPath);
    await repo.updateProfile(updated);
    profile = updated;
    if (oldPath != null) {
      _images.remove('${ImageBucket.avatars.id}/$oldPath');
      await repo.removeImage(ImageBucket.avatars, oldPath);
    }
    notifyListeners();
  }

  // ============================================================ produk
  Product? productById(String id) {
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Produk yang kedaluwarsa atau kurang dari 90 hari lagi, terdekat dulu.
  List<Product> get expiringProducts {
    final list = products
        .where((p) => const {ExpiryStatus.expired, ExpiryStatus.red, ExpiryStatus.yellow}.contains(p.expiryStatus))
        .toList()
      ..sort((a, b) => a.daysLeft!.compareTo(b.daysLeft!));
    return list;
  }

  /// [newPhoto] diisi jika user memilih foto baru; [removePhoto] untuk menghapus.
  Future<void> saveProduct(ProductDraft draft, {Uint8List? newPhoto, bool removePhoto = false}) async {
    final oldPath = draft.id == null ? null : productById(draft.id!)?.photoPath;
    var toSave = draft;
    if (newPhoto != null) {
      toSave = draft.withPhoto(await repo.uploadImage(ImageBucket.products, newPhoto));
    } else if (removePhoto) {
      toSave = draft.withPhoto(null);
    }
    await repo.saveProduct(toSave);
    if (oldPath != null && oldPath != toSave.photoPath) {
      _images.remove('${ImageBucket.products.id}/$oldPath');
      await repo.removeImage(ImageBucket.products, oldPath);
    }
    await _afterScheduleChange();
  }

  Future<void> setProductActive(String productId, bool active) async {
    await repo.setProductActive(productId, active);
    await _afterScheduleChange();
  }

  /// Hapus permanen: produk dan jadwalnya hilang, riwayat rutinitas tetap ada.
  /// Foto produk ikut dihapus dari Storage supaya tidak tertinggal.
  Future<void> deleteProduct(String productId) async {
    final photo = productById(productId)?.photoPath;
    await repo.deleteProduct(productId);
    if (photo != null) {
      _images.remove('${ImageBucket.products.id}/$photo');
      try {
        await repo.removeImage(ImageBucket.products, photo);
      } catch (e) {
        debugPrint('[RVPA] Foto produk gagal dihapus: $e');
      }
    }
    await _afterScheduleChange();
  }

  Future<void> _afterScheduleChange() async {
    products = await repo.fetchProducts();
    await loadDay(today);
    notifyListeners();
  }

  // ========================================================= rutinitas
  /// null = belum dimuat.
  List<RoutineLog>? logsFor(DateTime date) => _logs[dateKey(date)];

  List<RoutineLog> sessionLogs(DateTime date, Session session) {
    final list = (logsFor(date) ?? const <RoutineLog>[]).where((l) => l.session == session).toList()
      ..sort((a, b) => a.stepOrder.compareTo(b.stepOrder));
    return list;
  }

  /// Rencana untuk tanggal mendatang (belum ada log).
  List<Product> plannedFor(DateTime date, Session session) {
    final list = products.where((p) => p.scheduleFor(session)?.appliesOn(date) ?? false).toList()
      ..sort((a, b) => a.category.stepOrder.compareTo(b.category.stepOrder));
    return list;
  }

  DayProgress? progressFor(DateTime date) => _progress[dateKey(date)];

  /// Memuat log satu tanggal. Untuk hari ini, log dibuat dulu dari jadwal.
  /// Tanggal lampau hanya dibaca (riwayat), tanggal mendatang tidak dimuat.
  Future<void> loadDay(DateTime date) async {
    final d = dateOnly(date);
    if (d.isAfter(today)) return;
    if (isSameDay(d, today)) await repo.ensureDailyLogs(d);
    final logs = await repo.fetchLogs(d, d);
    _logs[dateKey(d)] = logs;
    _setProgress(d, logs);
    notifyListeners();
  }

  void _setProgress(DateTime d, List<RoutineLog> logs) {
    if (logs.isEmpty) {
      _progress.remove(dateKey(d));
    } else {
      _progress[dateKey(d)] = DayProgress.fromLogs(d, logs);
    }
  }

  Future<void> toggleLog(RoutineLog log) async {
    final key = dateKey(log.date);
    final list = _logs[key];
    if (list == null) return;
    final i = list.indexWhere((l) => l.id == log.id);
    if (i == -1) return;
    final updated = log.withDone(!log.isDone);
    list[i] = updated;
    _setProgress(log.date, list);
    notifyListeners();
    try {
      await repo.setLogDone(log.id, updated.isDone);
    } catch (e) {
      list[i] = log;
      _setProgress(log.date, list);
      notifyListeners();
      rethrow;
    }
  }

  /// Memuat progres dan catatan diary satu bulan (untuk kalender).
  Future<void> loadMonth(DateTime month, {bool force = false}) async {
    final key = '${month.year}-${month.month}';
    if (!force && _loadedMonths.contains(key)) return;
    final from = firstOfMonth(month), to = lastOfMonth(month);
    final results = await Future.wait([repo.fetchProgress(from, to), repo.fetchDiary(from, to)]);
    for (final p in results[0] as List<DayProgress>) {
      // Hari yang log-nya sudah dimuat tetap memakai salinan terbaru.
      if (_logs.containsKey(dateKey(p.date))) continue;
      _progress[dateKey(p.date)] = p;
    }
    for (final e in results[1] as List<DiaryEntry>) {
      _diary[dateKey(e.date)] = e;
    }
    _loadedMonths.add(key);
    notifyListeners();
  }

  // ============================================================= diary
  DiaryEntry? diaryFor(DateTime date) => _diary[dateKey(date)];

  Future<void> saveDiary(DateTime date, String notes) async {
    final isNew = diaryFor(date) == null;
    await repo.upsertDiary(date, notes);
    _diary[dateKey(date)] = DiaryEntry(date: dateOnly(date), notes: notes);
    if (isNew) diaryCount++;
    notifyListeners();
  }

  Future<void> deleteDiary(DateTime date) async {
    if (diaryFor(date) == null) return;
    await repo.deleteDiary(date);
    _diary.remove(dateKey(date));
    diaryCount--;
    notifyListeners();
  }

  // ========================================================== reminder
  Future<void> saveReminder(Reminder reminder) async {
    await repo.saveReminder(reminder);
    reminders = await repo.fetchReminders();
    notifyListeners();
  }

  Future<void> setReminderActive(Reminder reminder, bool active) =>
      saveReminder(reminder.copyWith(isActive: active));

  Future<void> deleteReminder(String id) async {
    await repo.deleteReminder(id);
    reminders = await repo.fetchReminders();
    notifyListeners();
  }

  // ==================================================== hasil analisis
  Future<ScanResult> saveScan(ScanResult result) async {
    final saved = await repo.saveScan(result);
    scans = [saved, ...scans];
    notifyListeners();
    return saved;
  }

  Future<void> deleteScan(String id) async {
    await repo.deleteScan(id);
    scans = scans.where((s) => s.id != id).toList();
    notifyListeners();
  }

  // ============================================================== foto
  Future<ImageProvider?> image(ImageBucket bucket, String path) =>
      _images.putIfAbsent('${bucket.id}/$path', () => repo.imageFor(bucket, path));
}

