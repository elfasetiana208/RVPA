# RVPA – Aplikasi Flutter

Aplikasi pendamping rutinitas skincare (Final Project Teknologi Berkembang, Kelas A Kelompok 5, SI ITS).

## Anggota Kelompok

| Nama | NRP | GitHub |
|---|---|---|
| Cheryl Salsabilla H | 5026241108 | [@cherylsalsabilla](https://github.com/cherylsalsabilla) |
| Shakila Putri D | 5026241110 | [@shakiladamarista](https://github.com/shakiladamarista) |
| Elfa Setiana | 5026241208 | [@elfasetiana208](https://github.com/elfasetiana208) |
| Khalisa Aulia Zahra | 5026241077 | [@khalisauliaz](https://github.com/khalisauliaz) |
| Aisyah Nabilah Putri | 5026241141 | [@nabilah05](https://github.com/nabilah05) |
| Ananda Mutiara Ramadhani Rambe | 5026241152 | [@anandamutiara152](https://github.com/anandamutiara152) |
| Jiersa Hilal Indrasastra | 5026241191 | [@sastralodon](https://github.com/sastralodon) |

## Catatan riwayat commit

Repository ini adalah repository baru. Repository awal kelompok (RVPA-APP) tidak bisa dipakai lagi oleh semua anggota karena versi Flutter/Dart SDK di proyeknya lebih tinggi daripada yang terpasang di laptop sebagian anggota, sehingga proyek gagal dijalankan. Kode terbaru kemudian dipindahkan ke repository ini, jadi riwayat commit di sini dimulai dari pemindahan tersebut.

Selain itu, kelompok kami biasanya mengerjakan kode bersama-sama di satu laptop. Perubahan dari pengerjaan bersama itu di-commit dan di-push oleh satu orang, lalu anggota lain cukup melakukan `git pull`. Karena itu jumlah anggota yang muncul sebagai committer lebih sedikit daripada jumlah anggota yang ikut mengerjakan. Pembagian tugas tiap anggota dicatat di laporan (Lampiran B, Tabel Kontribusi Anggota).

## Dua mode

| Mode | Kapan | Data |
|---|---|---|
| **Demo** | dijalankan dengan `--dart-define=RVPA_DEMO=true` | data contoh di memori, kembali seperti awal saat aplikasi ditutup |
| **Supabase** | dijalankan dengan `env.json` | data asli: Auth, Database, Storage |

Aturan aplikasi sama di kedua mode, karena versi demo meniru aturan database.

## Menjalankan

Semua perintah di bawah dijalankan dari folder `app/`.

```bash
cd app
flutter pub get
```

**Mode demo** (akun contoh `mutiara@email.com` / `rvpa1234`):
```bash
flutter run -d edge --dart-define=RVPA_DEMO=true
```
Tanpa `env.json` dan tanpa `RVPA_DEMO`, aplikasi menampilkan layar "Supabase belum terhubung".

**Mode Supabase:**
1. Jalankan `database/rvpa_schema_v1_2.sql` di Supabase (lihat [database/README.md](database/README.md)).
2. `app/env.json` sudah berisi **Project URL** dan **publishable key** project RVPA. Untuk memakai project Supabase lain, ganti isinya dengan nilai dari Supabase → Project Settings → API (contoh format: `app/env.example.json`). Jangan pernah memakai `service_role` key.
3. Jalankan:
   ```bash
   flutter run -d edge --dart-define-from-file=env.json
   ```
   Untuk Android: `flutter run --dart-define-from-file=env.json`.

Aplikasi bisa dijalankan di browser (Edge/Chrome) maupun Android, termasuk fitur foto. Catatan: dengan Flutter 3.50.1, build Android gagal karena versi Android Gradle Plugin (9.1.0) dan Kotlin (2.4.0) di `app/android/settings.gradle.kts` di bawah batas minimum Flutter. Naikkan dulu ke 9.3.1 dan 2.4.20 (Gradle ke 9.5.0) sebelum build Android. Di browser tidak terpengaruh.

## Struktur

```
database/                      skema Supabase (satu file SQL)
model/                         notebook training YOLO26 + hasil training
app/lib/
├── main.dart                  memilih mode demo / Supabase
├── config/app_config.dart     membaca SUPABASE_URL dan SUPABASE_ANON_KEY
├── data/
│   ├── models.dart            model + kode database (morning, oily, acne_indicated, …)
│   ├── repository.dart        kontrak akses data
│   ├── local_repository.dart  mode demo (meniru aturan database)
│   ├── supabase_repository.dart  query ke Supabase
│   └── app_store.dart         pusat data untuk semua layar
├── services/skin_analyzer.dart   kontrak analisis kulit + pemilih analyzer
├── services/yolo_skin_analyzer.dart  detector jerawat YOLO26 (.tflite) via flutter_litert
├── services/reminder_alarm.dart  pengecek jadwal alarm reminder
├── services/alarm_platform_*.dart  notifikasi + bunyi alarm (web) / kosong (lainnya)
├── theme/, utils/, widgets/   tampilan bersama
└── screens/                   halaman per fitur
```

## Logika yang menyambungkan antar fitur

| Aksi pengguna | Yang terjadi |
|---|---|
| Tambah/edit produk | `products` + satu `routine_schedules` per sesi (Pagi/Malam). Urutan langkah mengikuti kategori: cleanser → toner → serum → moisturizer → sunscreen → lainnya |
| Matikan "Masuk ke rutinitas" | semua jadwal produk nonaktif. Tugas hari ini yang belum dicentang hilang, riwayat tetap ada |
| Hapus produk | dihapus permanen dari `products`. Jadwalnya ikut terhapus, tugas hari ini yang belum dicentang hilang, riwayat rutinitas tetap ada dengan nama lama (snapshot) |
| Buka Beranda / Rutinitas | tugas hari ini dibuat dari jadwal aktif (`rvpa_ensure_daily_routine_logs`) |
| Centang langkah | `routine_logs.is_done`. Kartu Beranda, progres Rutinitas, dan warna kalender Skin Diary berubah bersamaan |
| Pilih tanggal lampau di Rutinitas | menampilkan riwayat apa adanya, tidak dibuat ulang dari jadwal sekarang |
| Pilih tanggal mendatang | hanya rencana dari jadwal, belum bisa dicentang |
| Skin Diary | warna = progres harian, produk per tanggal = langkah yang dicentang, satu catatan per tanggal |
| Kedaluwarsa | merah 0–15 hari, kuning 16–90 hari, hijau > 90 hari (sama dengan `v_products_expiry`) |
| Scan wajah | Scanner → Pratinjau (Ambil ulang / Analisis) → Hasil. Foto dibuang setelah dianalisis. Yang disimpan hanya label, confidence, versi model, dan durasi |
| Riwayat Analisis | halaman pertama tab Analisis. Tombol **Scan baru** membuka kamera; setelah **Simpan hasil**, kembali ke riwayat |
| Reminder | diatur di Profil → **Pengaturan Reminder**, disimpan di tabel `reminders`. Selama aplikasi terbuka, jadwal dicek tiap 15 detik dan alarm muncul sebagai popup |

## Status fitur

- **Model YOLO26 (detector jerawat): sudah terpasang.** File `app/assets/models/rvpa_acne_det.tflite` + `.json` (versi `yolo26n-acne-det-v1`) hasil notebook `model/RVPA_Training_YOLO26_Acne_Detector.ipynb`. Foto dinyatakan *Terindikasi jerawat* kalau ada minimal `min_lesions` jerawat dengan keyakinan ≥ `conf_threshold` (atur di file .json, tanpa training ulang). Di web, runtime LiteRT.js diunduh dari CDN saat scan pertama, jadi butuh internet; di Android berjalan offline. Kalau file model dihapus, aplikasi otomatis memakai hasil contoh (`kAllowSampleFallback` di `app/lib/services/skin_analyzer.dart`).
- **Alarm reminder: berjalan selama aplikasi terbuka.** Di browser, alarm muncul sebagai popup, notifikasi sistem (setelah **Izinkan notifikasi**), dan bunyi beep, juga saat RVPA ada di tab lain. Di Android baru muncul sebagai popup. Kalau aplikasi ditutup, alarm tidak berbunyi, karena notifikasi terjadwal (`flutter_local_notifications`) belum dipasang.

Cek kode dengan `flutter analyze` setelah `flutter pub get`.
