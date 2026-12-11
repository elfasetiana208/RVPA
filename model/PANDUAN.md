# Panduan Detector Jerawat RVPA (YOLO26, tanpa Roboflow)

## Kenapa diganti dari classifier ke detector?

| | Versi lama (classifier) | Versi baru (detector) |
|---|---|---|
| Cara kerja | Menilai 1 foto utuh: "berjerawat" atau "tidak" | Mencari **setiap jerawat** dan memberi kotak, seperti detector api/asap |
| Data | Campuran beberapa dataset untuk kelas "jerawat" dan "normal" | Satu dataset klinis, dilabeli dokter kulit per jerawat |
| Risiko | Model bisa belajar ciri **sumber dataset** (pencahayaan, kamera), bukan jerawatnya | Model belajar bentuk jerawat itu sendiri |
| Bisa dijelaskan? | Hanya angka keyakinan | Ada kotak, jumlah jerawat, dan keyakinan tiap kotak |
| Akun | Roboflow + Kaggle | **Tidak perlu akun** |

Aplikasi dan database **tidak berubah**. Hasilnya tetap `acne_indicated` / `no_acne_indicated` + confidence:
- **Terindikasi jerawat**: ada minimal 1 kotak jerawat dengan keyakinan ≥ 0,35. Confidence = keyakinan kotak tertinggi.
- **Tidak terindikasi**: tidak ada kotak yang lolos. Confidence = 1 − keyakinan kotak tertinggi.

## Sumber data (semua gratis, tanpa akun)
| Bagian | Sumber | Diunduh lewat |
|---|---|---|
| Foto | **ACNE04**: Wu et al., *Joint Acne Image Grading and Counting via Label Distribution Learning*, ICCV 2019 | Google Drive publik penulis (`gdown`), cadangan Hugging Face |
| Kotak jerawat | **ACNE04-v2**: Gazeau et al., *AcneAI*, MICCAI 2024. 1.204 foto, 32.443 jerawat | GitHub (`git clone`) |

Lisensi ACNE04: gratis untuk penggunaan akademik. Cantumkan kedua sumber di laporan.

## A. Training di Google Colab
1. colab.research.google.com → **File → Upload notebook** → `RVPA_Training_YOLO26_Acne_Detector.ipynb`.
2. **Runtime → Change runtime type → T4 GPU**.
3. **Runtime → Run all**. Tidak ada kotak yang perlu diisi.
   - Muncul **Restart session**? Klik, lalu jalankan lagi dari sel 1.
   - Sel 3 gagal mengunduh dari Google Drive (limit unduhan)? Notebook otomatis mencoba Hugging Face. Kalau tetap gagal, tunggu beberapa menit lalu jalankan sel 3 lagi.
   - Sel 5 menampilkan foto dengan kotak hijau. Cek bahwa kotaknya memang menempel di jerawat.
4. Training ±45–90 menit. Setelah selesai, terunduh otomatis:
   - `rvpa_acne_det.tflite` + `rvpa_acne_det.json` → untuk aplikasi
   - `rvpa_model_report.txt` → precision, recall, mAP50, akurasi per foto (untuk Bab IV)
   - `contoh_deteksi.png`, `confusion_matrix.png`, `BoxPR_curve.png` → gambar untuk laporan

**Opsional tapi disarankan:** kumpulkan 30–100 foto wajah **bersih** (selfie tim, dengan izin) di Google Drive, lalu isi `CLEAR_SKIN_DIR` di sel 1. Gunanya supaya model belajar "tidak ada jerawat" di foto selfie, dan akurasi untuk foto bersih bisa diukur.

## B. Pasang ke aplikasi
1. Salin isi `app_changes/` ke proyek `rvpa/` (timpa).
2. Taruh `rvpa_acne_det.tflite` dan `rvpa_acne_det.json` ke `assets/models/`.
3. `flutter pub get` → `flutter analyze` → jalankan aplikasi (jangan hot reload).
4. Scan di tab Analisis. Baris *Model* harus **yolo26n-acne-det-v1**.

Kalau `pubspec.yaml` sudah diubah teman, cukup tambahkan:
```yaml
dependencies:
  flutter_litert: ^4.1.1
  image: ^4.5.4
flutter:
  assets:
    - assets/images/
    - assets/models/
```

## Untuk laporan (ganti "YOLO26-cls")
> Fitur Analisis Kulit menggunakan model **YOLO26n untuk deteksi objek** yang dilatih untuk menemukan lesi jerawat pada foto wajah. Model dilatih di Google Colab menggunakan foto dataset ACNE04 (Wu et al., 2019) dengan anotasi lesi ACNE04-v2 (Gazeau et al., 2024), kemudian diekspor ke format LiteRT (.tflite) dan dijalankan di perangkat pengguna. Foto dinyatakan *terindikasi jerawat* apabila model menemukan minimal satu lesi dengan tingkat keyakinan ≥ 0,35. Foto wajah tidak disimpan maupun dikirim ke server; yang disimpan hanya label, tingkat keyakinan, versi model, dan durasi proses.

**Keterbatasan (tulis juga):**
- ACNE04 berisi foto klinis pasien Asia Timur dengan pencahayaan terkontrol, jadi akurasi pada selfie biasa bisa lebih rendah.
- Model tidak mengecek apakah foto benar-benar wajah.
- Hasilnya indikasi, bukan diagnosis medis.
