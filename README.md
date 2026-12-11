# RVPA

Aplikasi pendamping rutinitas skincare. Final Project mata kuliah Teknologi Berkembang, Kelas A Kelompok 5, Sistem Informasi ITS.

## Fitur

- **Koleksi produk**: simpan produk skincare beserta foto, kategori, dan tanggal kedaluwarsa (penanda merah, kuning, hijau).
- **Rutinitas harian**: daftar langkah pagi dan malam yang dibuat otomatis dari produk, bisa dicentang satu per satu.
- **Skin Diary**: kalender progres harian, produk yang dipakai, dan satu catatan per tanggal.
- **Analisis kulit**: scan wajah dengan model YOLO26 yang mendeteksi jerawat langsung di perangkat. Foto wajah tidak disimpan, yang disimpan hanya hasilnya.
- **Reminder**: pengaturan alarm rutinitas.
- **Profil**: data diri, jenis kulit, foto profil, dan riwayat analisis.

## Struktur repo

| Folder | Isi | Panduan |
|---|---|---|
| [`app/`](app/) | Aplikasi Flutter (Android dan web) | [app/README.md](app/README.md) |
| [`database/`](database/) | Skema SQL Supabase (tabel, view, trigger, RLS) | [database/README.md](database/README.md) |
| [`model/`](model/) | Notebook training detector jerawat YOLO26 dan hasil training | [model/PANDUAN.md](model/PANDUAN.md) |

## Teknologi

- Flutter (Dart) dengan Provider
- Supabase: Auth, PostgreSQL, Storage
- YOLO26n dilatih di Google Colab, diekspor ke `.tflite` dan dijalankan dengan `flutter_litert`

## Menjalankan cepat

Mode demo, tanpa Supabase (akun contoh `mutiara@email.com` / `rvpa1234`):

```bash
cd app
flutter pub get
flutter run -d edge --dart-define=RVPA_DEMO=true
```

Untuk mode Supabase dengan data asli:

1. Jalankan skema database sesuai [database/README.md](database/README.md).
2. Salin `app/env.example.json` menjadi `app/env.json`, lalu isi URL dan anon key Supabase.
3. Jalankan aplikasi:

   ```bash
   cd app
   flutter run --dart-define-from-file=env.json
   ```

`env.json` tidak ikut ke GitHub. Jangan pernah memasukkan `service_role` key ke aplikasi.

## Sumber data model

- ACNE04: Wu et al., *Joint Acne Image Grading and Counting via Label Distribution Learning*, ICCV 2019.
- ACNE04-v2: Gazeau et al., *AcneAI*, MICCAI 2024.

Hasil analisis kulit adalah indikasi, bukan diagnosis medis.
