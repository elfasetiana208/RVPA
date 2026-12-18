# RVPA – Database (Supabase)

Semua SQL ada di satu file: `rvpa_schema_v1_2.sql`

## Cara menjalankan

1. Buka Supabase Dashboard → project RVPA → **SQL Editor**.
2. Kalau project sudah dipakai, buat backup dulu.
3. Tempel seluruh isi `rvpa_schema_v1_2.sql`, lalu klik **Run**. Skrip berjalan dalam satu transaksi (`begin … commit`), jadi kalau ada error, tidak ada yang berubah.
4. Cek hasilnya:
   ```sql
   select table_name from information_schema.tables
   where table_schema = 'public' order by table_name;
   select public.rvpa_local_today();
   ```
5. Untuk pengembangan, matikan konfirmasi email agar bisa langsung login setelah daftar:
   **Authentication → Sign In / Providers → Email → Confirm email = off**.
   Kalau tetap aktif, aplikasi akan meminta user mengecek email setelah daftar.

Skrip ini aman dijalankan ulang di project yang sama.

## Isi skema

| Tabel | Isi | Dipakai di aplikasi |
|---|---|---|
| profiles | nama, umur, gender, jenis kulit, path foto profil | Profil, Edit Profil, Edit foto |
| products | produk skincare (dihapus permanen; riwayat rutinitas tetap ada) | Koleksi, Detail, Tambah/Edit Produk |
| routine_schedules | jadwal per produk per sesi (pagi/malam), hari, urutan, aktif | toggle "Masuk ke rutinitas", jadwal di form produk |
| routine_logs | daftar tugas harian + snapshot nama produk | Rutinitas, kartu Beranda, Skin Diary |
| diary_entries | satu catatan per tanggal | Skin Diary |
| reminders | alarm berulang atau sekali jalan | Reminder, Pengaturan alarm |
| scan_results | metadata hasil scan (tanpa foto) | Hasil & Riwayat Analisis |

View: `v_routine_daily_progress` (progres harian) dan `v_products_expiry` (status kedaluwarsa).
Storage: bucket privat `rvpa-avatars` dan `rvpa-product-images`. Foto wajah tidak pernah disimpan.

## Perubahan dari v1.1

1. **`rvpa_local_today()`** – tanggal "hari ini" mengikuti WIB, bukan UTC server. Sebelumnya, antara jam 00.00–07.00 WIB sisa hari kedaluwarsa bisa selisih 1.
2. **`rvpa_cleanup_routine_logs()` + 2 trigger** – kalau jadwal dimatikan, harinya diubah, atau dihapus, tugas hari ini yang **belum dicentang** ikut dihapus. Dengan begitu progres hanya menghitung tugas yang memang tampil. Tugas yang sudah dicentang dan semua riwayat lampau tetap tersimpan.
3. **`rvpa_prepare_routine_log()`** – pemeriksaan kepemilikan hanya saat INSERT, sehingga hapus akun/produk/jadwal secara berantai tidak lagi gagal.
4. Index baru `routine_schedules_product_idx`.

## Sudah diuji

Skema dijalankan di PostgreSQL 16 dengan tiruan `auth.users`, `auth.uid()`, dan `storage` milik Supabase. Skenario yang lolos:

- daftar akun → profil otomatis terbentuk dari `full_name`;
- `rvpa_ensure_daily_routine_logs()` membuat 3 tugas, dipanggil ulang tidak menggandakan;
- progres view: 1 dari 3 selesai = 33,3%, pagi 100%;
- status kedaluwarsa: 10 hari → `red`, 200 hari → `green`;
- toggle dimatikan → tugas malam yang belum dicentang hilang, tugas pagi yang sudah dicentang tetap ada;
- hari jadwal diubah sehingga hari ini tidak termasuk → tugas hari ini yang belum dicentang hilang;
- upsert diary di tanggal yang sama memperbarui, tidak menggandakan;
- reminder berulang dan sekali jalan tersimpan;
- user lain tidak bisa melihat produk, log, atau hasil scan (RLS);
- hapus akun → semua data ikut terhapus tanpa error.

Yang belum diuji: menjalankan langsung di project Supabase kelompok, hapus produk permanen (policy `products_delete_own`), dan kebijakan Storage dengan upload sungguhan.
