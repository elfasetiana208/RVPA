import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../utils/date_utils.dart';
import 'models.dart';
import 'repository.dart';

/// Akses data ke Supabase sesuai skema database/rvpa_schema_v1_2.sql.
///
/// Semua query memakai sesi user yang sedang login, sehingga Row Level
/// Security di database memastikan user hanya membaca datanya sendiri.
class SupabaseRepository implements RvpaRepository {
  SupabaseRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;
  String get _uid {
    final id = _auth.currentUser?.id;
    if (id == null) throw StateError('Belum login');
    return id;
  }

  @override
  bool get isRemote => true;

  /// Supabase TIDAK memberi error kalau UPDATE/DELETE ditolak Row Level
  /// Security atau barisnya tidak ditemukan: hasilnya hanya "0 baris berubah".
  /// Karena itu setiap perubahan meminta kembali id baris (.select('id')) lalu
  /// dicek di sini, supaya aplikasi tidak menganggap berhasil padahal
  /// database tidak berubah.
  void _ensureChanged(List<Map<String, dynamic>> rows, String what) {
    if (rows.isEmpty) {
      throw Exception('$what tidak tersimpan di database. Muat ulang halaman, lalu coba lagi.');
    }
  }

  // ------------------------------------------------------------ akun
  @override
  bool get hasSession => _auth.currentSession != null;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  Future<String?> signIn(String email, String password) async {
    try {
      await _auth.signInWithPassword(email: email.trim(), password: password);
      return null;
    } on AuthException catch (e) {
      return _authMessage(e.message);
    }
  }

  @override
  Future<SignUpResult> signUp(String fullName, String email, String password) async {
    try {
      final res = await _auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName},
      );
      // Jika "Confirm email" aktif di Supabase, sesi baru ada setelah
      // user mengeklik link konfirmasi di email.
      return SignUpResult(needsEmailConfirmation: res.session == null);
    } on AuthException catch (e) {
      return SignUpResult(error: _authMessage(e.message));
    }
  }

  String _authMessage(String raw) {
    final m = raw.toLowerCase();
    if (m.contains('invalid login')) return 'Email atau password salah.';
    if (m.contains('already registered')) return 'Email sudah terdaftar.';
    if (m.contains('email not confirmed')) return 'Email belum dikonfirmasi. Cek kotak masuk email kamu.';
    return raw;
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<String?> updateCredentials({String? email, String? password}) async {
    final changeEmail = email != null && email.isNotEmpty && email != currentEmail;
    final changePassword = password != null && password.isNotEmpty;
    if (!changeEmail && !changePassword) return null;
    try {
      await _auth.updateUser(UserAttributes(
        email: changeEmail ? email : null,
        password: changePassword ? password : null,
      ));
    } on AuthException catch (e) {
      return _authMessage(e.message);
    }
    return changeEmail ? 'Cek email baru kamu untuk mengonfirmasi perubahan email.' : null;
  }

  // ---------------------------------------------------------- profil
  @override
  Future<Profile> fetchProfile() async {
    final row = await _client.from('profiles').select().eq('id', _uid).single();
    return Profile(
      id: row['id'] as String,
      fullName: (row['full_name'] as String?) ?? '',
      age: row['age'] as int?,
      gender: Gender.fromDb(row['gender'] as String?),
      skinType: SkinType.fromDb(row['skin_type'] as String?),
      avatarPath: row['avatar_path'] as String?,
    );
  }

  @override
  Future<void> updateProfile(Profile p) async {
    final rows = await _client.from('profiles').update({
      'full_name': p.fullName,
      'age': p.age,
      'gender': p.gender?.db,
      'skin_type': p.skinType?.db,
      'avatar_path': p.avatarPath,
    }).eq('id', _uid).select('id');
    _ensureChanged(rows, 'Profil');
  }

  // ---------------------------------------------- produk + jadwal
  @override
  Future<List<Product>> fetchProducts() async {
    final rows = await _client
        .from('products')
        .select('*, routine_schedules(*)')
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false);
    return rows.map(_product).toList();
  }

  Product _product(Map<String, dynamic> r) {
    final schedules = (r['routine_schedules'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map((s) => RoutineSchedule(
              id: s['id'] as String,
              productId: s['product_id'] as String,
              session: Session.fromDb(s['session'] as String),
              repeatDays: _days(s['repeat_days']),
              stepOrder: s['step_order'] as int,
              isActive: s['is_active'] as bool,
            ))
        .toList();
    return Product(
      id: r['id'] as String,
      name: r['name'] as String,
      brand: r['brand'] as String?,
      category: ProductCategory.fromDb(r['category'] as String?),
      photoPath: r['photo_path'] as String?,
      openedAt: _date(r['opened_at']),
      expiresAt: _date(r['expires_at']),
      schedules: schedules,
    );
  }

  Set<int> _days(dynamic v) => (v as List? ?? const []).map((e) => (e as num).toInt()).toSet();

  DateTime? _date(dynamic v) => v == null ? null : parseIsoDate(v as String);

  @override
  Future<void> saveProduct(ProductDraft d) async {
    final row = {
      'name': d.name,
      'brand': d.brand,
      'category': d.category.db,
      'photo_path': d.photoPath,
      'opened_at': d.openedAt == null ? null : isoDate(d.openedAt!),
      'expires_at': d.expiresAt == null ? null : isoDate(d.expiresAt!),
    };

    final String productId;
    if (d.id == null) {
      final inserted = await _client.from('products').insert(row).select('id').single();
      productId = inserted['id'] as String;
    } else {
      final rows = await _client.from('products').update(row).eq('id', d.id!).select('id');
      _ensureChanged(rows, 'Perubahan produk');
      productId = d.id!;
    }

    final existing = await _client.from('routine_schedules').select('id, session').eq('product_id', productId);
    final days = d.repeatDays.toList()..sort();

    for (final session in Session.values) {
      if (d.sessions.contains(session)) {
        // Upsert: insert jika belum ada, update jika sudah ada.
        // Mengubah is_active/repeat_days memicu trigger pembersih log.
        await _client.from('routine_schedules').upsert(
          {
            'user_id': _uid,
            'product_id': productId,
            'session': session.db,
            'repeat_days': days,
            'step_order': d.category.stepOrder,
            'is_active': d.isActive,
          },
          onConflict: 'user_id,product_id,session',
          defaultToNull: false,
        );
      } else {
        for (final s in existing.where((s) => s['session'] == session.db)) {
          final rows = await _client.from('routine_schedules').delete().eq('id', s['id'] as String).select('id');
          _ensureChanged(rows, 'Perubahan jadwal');
        }
      }
    }
  }

  @override
  Future<void> setProductActive(String productId, bool active) async {
    await _client.from('routine_schedules').update({'is_active': active}).eq('product_id', productId);
  }

  @override
  Future<void> deleteProduct(String productId) async {
    // HARD DELETE: baris produk benar-benar dihapus dari tabel.
    // Butuh database/rvpa_migration_hard_delete_products.sql sudah dijalankan.
    // Database otomatis: jadwal ikut terhapus (cascade), tugas hari ini yang
    // belum dicentang dibersihkan, riwayat lama tetap ada (product_id = null).
    final rows = await _client.from('products').delete().eq('id', productId).select('id');
    _ensureChanged(rows, 'Penghapusan produk');
  }

  // ------------------------------------------------------ rutinitas
  @override
  Future<void> ensureDailyLogs(DateTime date) async {
    await _client.rpc('rvpa_ensure_daily_routine_logs', params: {'p_routine_date': isoDate(date)});
  }

  @override
  Future<List<RoutineLog>> fetchLogs(DateTime from, DateTime to) async {
    final rows = await _client
        .from('routine_logs')
        .select()
        .gte('routine_date', isoDate(from))
        .lte('routine_date', isoDate(to));
    return rows
        .map((r) => RoutineLog(
              id: r['id'] as String,
              scheduleId: r['routine_schedule_id'] as String?,
              productId: r['product_id'] as String?,
              date: parseIsoDate(r['routine_date'] as String),
              session: Session.fromDb(r['session'] as String),
              productName: r['product_name_snapshot'] as String,
              brand: r['brand_snapshot'] as String?,
              category: ProductCategory.fromDb(r['category_snapshot'] as String?),
              stepOrder: r['step_order'] as int,
              isDone: r['is_done'] as bool,
            ))
        .toList();
  }

  @override
  Future<void> setLogDone(String logId, bool done) async {
    final rows = await _client.from('routine_logs').update({'is_done': done}).eq('id', logId).select('id');
    _ensureChanged(rows, 'Centang rutinitas');
  }

  @override
  Future<List<DayProgress>> fetchProgress(DateTime from, DateTime to) async {
    final rows = await _client
        .from('v_routine_daily_progress')
        .select()
        .gte('routine_date', isoDate(from))
        .lte('routine_date', isoDate(to));
    return rows
        .map((r) => DayProgress(
              date: parseIsoDate(r['routine_date'] as String),
              total: r['total_steps'] as int,
              done: r['completed_steps'] as int,
              morningTotal: r['morning_total'] as int,
              morningDone: r['morning_completed'] as int,
              eveningTotal: r['evening_total'] as int,
              eveningDone: r['evening_completed'] as int,
            ))
        .toList();
  }

  // ---------------------------------------------------------- diary
  @override
  Future<List<DiaryEntry>> fetchDiary(DateTime from, DateTime to) async {
    final rows = await _client
        .from('diary_entries')
        .select('entry_date, notes')
        .gte('entry_date', isoDate(from))
        .lte('entry_date', isoDate(to));
    return rows
        .map((r) => DiaryEntry(
              date: parseIsoDate(r['entry_date'] as String),
              notes: (r['notes'] as String?) ?? '',
            ))
        .toList();
  }

  @override
  Future<int> countDiary() async {
    final rows = await _client.from('diary_entries').select('id');
    return rows.length;
  }

  @override
  Future<void> upsertDiary(DateTime date, String notes) async {
    await _client.from('diary_entries').upsert(
      {'user_id': _uid, 'entry_date': isoDate(date), 'notes': notes},
      onConflict: 'user_id,entry_date',
      defaultToNull: false,
    );
  }

  @override
  Future<void> deleteDiary(DateTime date) async {
    final rows =
        await _client.from('diary_entries').delete().eq('user_id', _uid).eq('entry_date', isoDate(date)).select('id');
    _ensureChanged(rows, 'Penghapusan catatan diary');
  }

  // ------------------------------------------------------- reminder
  @override
  Future<List<Reminder>> fetchReminders() async {
    final rows = await _client.from('reminders').select().order('remind_time', ascending: true);
    return rows.map((r) {
      final time = (r['remind_time'] as String).split(':');
      return Reminder(
        id: r['id'] as String,
        name: r['name'] as String,
        hour: int.parse(time[0]),
        minute: int.parse(time[1]),
        timezone: r['timezone_name'] as String,
        repeatDays: _days(r['repeat_days']),
        remindDate: _date(r['remind_date']),
        note: (r['note'] as String?) ?? '',
        isActive: r['is_active'] as bool,
      );
    }).toList();
  }

  @override
  Future<void> saveReminder(Reminder r) async {
    final days = r.repeatDays.toList()..sort();
    final row = {
      'name': r.name,
      'remind_time': '${formatTime(r.hour, r.minute)}:00',
      'timezone_name': r.timezone,
      'repeat_days': days,
      'remind_date': r.isOneTime ? isoDate(r.remindDate!) : null,
      'note': r.note,
      'is_active': r.isActive,
    };
    if (r.id == null) {
      await _client.from('reminders').insert(row);
    } else {
      final rows = await _client.from('reminders').update(row).eq('id', r.id!).select('id');
      _ensureChanged(rows, 'Perubahan alarm');
    }
  }

  @override
  Future<void> deleteReminder(String id) async {
    final rows = await _client.from('reminders').delete().eq('id', id).select('id');
    _ensureChanged(rows, 'Penghapusan alarm');
  }

  // ------------------------------------------------- hasil analisis
  @override
  Future<List<ScanResult>> fetchScans() async {
    final rows = await _client.from('scan_results').select().order('scanned_at', ascending: false);
    return rows.map(_scan).toList();
  }

  ScanResult _scan(Map<String, dynamic> r) => ScanResult(
        id: r['id'] as String,
        scannedAt: DateTime.parse(r['scanned_at'] as String).toLocal(),
        label: ScanLabel.fromDb(r['result_label'] as String),
        confidence: (r['confidence_score'] as num?)?.toDouble(),
        modelVersion: r['model_version'] as String?,
        inferenceMs: r['inference_ms'] as int?,
      );

  @override
  Future<ScanResult> saveScan(ScanResult s) async {
    // Hanya metadata. Foto wajah tidak dikirim ke Supabase.
    final row = await _client
        .from('scan_results')
        .insert({
          'scanned_at': s.scannedAt.toUtc().toIso8601String(),
          'result_label': s.label.db,
          'confidence_score': s.confidence == null ? null : double.parse(s.confidence!.toStringAsFixed(4)),
          'model_version': s.modelVersion,
          'inference_ms': s.inferenceMs,
        })
        .select()
        .single();
    return _scan(row);
  }

  @override
  Future<void> deleteScan(String id) async {
    final rows = await _client.from('scan_results').delete().eq('id', id).select('id');
    _ensureChanged(rows, 'Penghapusan hasil scan');
  }

  // ----------------------------------------------------------- foto
  @override
  Future<String> uploadImage(ImageBucket bucket, Uint8List bytes) async {
    final type = _imageType(bytes);
    final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}.${type.$1}';
    await _client.storage.from(bucket.id).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: type.$2, upsert: true),
        );
    return path;
  }

  /// Mengenali format dari isi file (JPEG, PNG, atau WebP).
  (String, String) _imageType(Uint8List b) {
    if (b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
      return ('png', 'image/png');
    }
    if (b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) {
      return ('webp', 'image/webp');
    }
    return ('jpg', 'image/jpeg');
  }

  @override
  Future<void> removeImage(ImageBucket bucket, String path) async {
    // Storage juga tidak memberi error kalau file tidak terhapus (daftar kosong).
    final removed = await _client.storage.from(bucket.id).remove([path]);
    if (removed.isEmpty) {
      debugPrint('[RVPA] Foto tidak terhapus dari Storage: ${bucket.id}/$path');
    }
  }

  @override
  Future<ImageProvider?> imageFor(ImageBucket bucket, String path) async {
    // Bucket privat: gambar dibuka lewat signed URL berlaku 1 jam.
    final url = await _client.storage.from(bucket.id).createSignedUrl(path, 3600);
    return NetworkImage(url);
  }
}
