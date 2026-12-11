/// Konfigurasi koneksi Supabase.
///
/// Nilai diisi saat menjalankan aplikasi, bukan ditulis di kode, supaya
/// kunci tidak ikut masuk repository:
///
///   flutter run -d edge --dart-define-from-file=env.json
///
/// dengan env.json berisi (lihat env.example.json):
///   {"SUPABASE_URL": "https://xxxx.supabase.co",
///    "SUPABASE_ANON_KEY": "sb_publishable_..."}
///
/// Jika kosong, aplikasi menampilkan pesan konfigurasi (tidak lagi diam-diam
/// masuk mode data contoh). Mode data contoh hanya aktif jika dijalankan dengan
/// --dart-define=RVPA_DEMO=true.
/// Jangan pernah memakai service_role / secret key di aplikasi.
class AppConfig {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Mode data contoh di memori, hanya jika diminta secara eksplisit.
  static const bool demoMode = bool.fromEnvironment('RVPA_DEMO');

  static bool get useSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
