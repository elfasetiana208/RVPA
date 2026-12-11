import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'models.dart';

/// Hasil pendaftaran akun.
class SignUpResult {
  final String? error;

  /// true jika Supabase meminta konfirmasi email sebelum bisa login.
  final bool needsEmailConfirmation;

  const SignUpResult({this.error, this.needsEmailConfirmation = false});

  bool get ok => error == null;
}

/// Kontrak akses data RVPA.
///
/// Ada dua implementasi dengan aturan yang sama:
/// - [LocalRepository]: data contoh di memori, untuk demo tanpa internet.
/// - [SupabaseRepository]: data asli di Supabase (Auth, Database, Storage).
///
/// Aturan bisnis utama (soft delete, log rutinitas harian, progres dari
/// log, foto wajah tidak disimpan) dijalankan oleh database. Versi lokal
/// meniru aturan yang sama supaya perilaku aplikasi tidak berbeda.
abstract class RvpaRepository {
  bool get isRemote;

  // ---- akun
  bool get hasSession;
  String? get currentEmail;
  Future<String?> signIn(String email, String password);
  Future<SignUpResult> signUp(String fullName, String email, String password);
  Future<void> signOut();

  /// Mengembalikan pesan info (misalnya "cek email"), atau null.
  Future<String?> updateCredentials({String? email, String? password});

  // ---- profil
  Future<Profile> fetchProfile();
  Future<void> updateProfile(Profile profile);

  // ---- produk + jadwal
  /// Produk yang belum dihapus (deleted_at kosong) beserta jadwalnya.
  Future<List<Product>> fetchProducts();
  Future<void> saveProduct(ProductDraft draft);
  Future<void> setProductActive(String productId, bool active);
  /// Menghapus produk PERMANEN beserta jadwalnya. Riwayat rutinitas tetap ada
  /// (nama produk tersimpan sebagai snapshot di routine_logs).
  Future<void> deleteProduct(String productId);

  // ---- rutinitas
  /// Membuat log hari itu dari jadwal aktif. Hanya dipanggil untuk hari ini.
  Future<void> ensureDailyLogs(DateTime date);
  Future<List<RoutineLog>> fetchLogs(DateTime from, DateTime to);
  Future<void> setLogDone(String logId, bool done);
  Future<List<DayProgress>> fetchProgress(DateTime from, DateTime to);

  // ---- diary
  Future<List<DiaryEntry>> fetchDiary(DateTime from, DateTime to);
  Future<int> countDiary();
  Future<void> upsertDiary(DateTime date, String notes);
  Future<void> deleteDiary(DateTime date);

  // ---- reminder
  Future<List<Reminder>> fetchReminders();
  Future<void> saveReminder(Reminder reminder);
  Future<void> deleteReminder(String id);

  // ---- hasil analisis (metadata saja)
  Future<List<ScanResult>> fetchScans();
  Future<ScanResult> saveScan(ScanResult result);
  Future<void> deleteScan(String id);

  // ---- foto (foto produk dan foto profil saja)
  Future<String> uploadImage(ImageBucket bucket, Uint8List bytes);
  Future<void> removeImage(ImageBucket bucket, String path);
  Future<ImageProvider?> imageFor(ImageBucket bucket, String path);
}
