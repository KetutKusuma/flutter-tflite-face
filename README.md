
# 🔍 FaceMatch — AI Face Similarity App

Aplikasi Flutter untuk mendeteksi kemiripan wajah menggunakan model **FaceNet512** yang dijalankan secara lokal di perangkat via **TensorFlow Lite**. Tidak ada data yang dikirim ke server — semua inferensi dilakukan *on-device*.

---

## ✨ Fitur Utama

- 📷 Ambil foto dari kamera langsung di dalam aplikasi
- 🧠 Deteksi & crop wajah otomatis menggunakan ML Kit Face Detector
- ⚡ Inferensi lokal dengan TFLite (FaceNet512 — output embedding 512 dimensi)
- 📐 Perhitungan kemiripan menggunakan **Cosine Distance**
- 🎯 Threshold: `cosine distance < 0.3` → dianggap orang yang sama

---

## 📱 Tampilan Aplikasi

### ✅ Hasil: Orang yang Sama

Ketika dua foto menunjukkan wajah orang yang sama, aplikasi menampilkan hasil **"Same Person"** dengan skor kemiripan tinggi dan cosine distance yang rendah (< 0.3).

<img src="screenshots/result_same.png" width="200"/>

---

### ❌ Hasil: Orang yang Berbeda

Ketika dua foto menunjukkan wajah orang yang berbeda, aplikasi menampilkan hasil **"Different Person"** dengan cosine distance yang lebih tinggi (≥ 0.3).

<img src="screenshots/result_diff.png" width="200"/>

---

## 🔄 Alur Kerja Aplikasi

```
1. Ambil Foto (pickImage)
        │
        ▼
   Compress gambar (FlutterImageCompress, quality: 30)
        │
        ▼
   Deteksi & Crop Wajah (ML Kit Face Detector)
        │
        ▼
2. Analisis Wajah (predictImage)
        │
        ▼
   Resize ke 160×160 px
        │
        ▼
   Normalisasi pixel (÷ 255)
        │
        ▼
   Inferensi TFLite → Embedding [1 × 512]
        │
        ▼
3. Bandingkan (jika kedua embedding tersedia)
        │
        ▼
   Cosine Distance (embedding1, embedding2)
        │
        ├── < 0.3  →  ✅ Same Person
        └── ≥ 0.3  →  ❌ Different Person
```

---

## 🧠 Model

| Property | Value |
|---|---|
| Model | FaceNet512 (converted) |
| Format | TensorFlow Lite (`.tflite`) |
| Input Shape | `[1, 160, 160, 3]` — float32 |
| Output Shape | `[1, 512]` — float32 |
| Similarity Metric | Cosine Distance |
| Threshold | `< 0.3` = sama |

---

## 🗂️ Struktur State

| Variabel | Keterangan |
|---|---|
| `_image` / `_image2` | File foto asli dari kamera (slot 1 & 2) |
| `_croppedFace` / `_croppedFace2` | Hasil crop wajah dari foto (input ke model) |
| `embeddedImage` / `embeddedImage2` | Vektor embedding 512 dimensi hasil inferensi |
| `resultSum` | Nilai cosine distance antara dua embedding |
| `similarity` | `true` jika `resultSum < 0.3` |

---

## 📦 Dependencies Utama

```yaml
dependencies:
  tflite_flutter: # Inferensi TFLite on-device
  google_mlkit_face_detection: # Deteksi & crop wajah
  flutter_image_compress: # Kompresi gambar sebelum diproses
  image_picker: # Akses kamera
  image: # Manipulasi gambar (resize, decode)
  permission_handler: # Izin kamera & storage
  path_provider: # Akses direktori lokal
```

---

## 📁 Struktur Folder

```
lib/
├── main.dart                  # UI utama & state management
├── face_detector_service.dart # Wrapper ML Kit face detection
├── repository.dart            # (Opsional) integrasi API eksternal
├── responses/
│   └── find_face_response.dart
└── test/
    └── check_similarity.dart  # Fungsi cosineDistance512

assets/
└── tf_models/
    └── converted_model.tflite # Model FaceNet512

screenshots/
├── result_same.jpg            # Contoh hasil: orang sama
└── result_diff.jpg            # Contoh hasil: orang berbeda
```

---

## 🚀 Cara Menjalankan

```bash
# Clone repository
git clone <repo-url>
cd <project-folder>

# Install dependencies
flutter pub get

# Jalankan di device/emulator
flutter run
```

> **Catatan:** Model TFLite harus ditempatkan di `assets/tf_models/converted_model.tflite` dan didaftarkan di `pubspec.yaml`.

---

## 📝 Catatan Teknis

- Foto dikompresi ke **quality 30** sebelum diproses untuk menghemat memori
- Crop wajah dilakukan **sebelum** inferensi — model hanya menerima area wajah, bukan foto penuh
- Jika wajah tidak terdeteksi pada sebuah foto, tombol "Analisis Wajah" tidak akan muncul
- Setiap kali foto diambil ulang, embedding slot tersebut di-reset otomatis dan hasil compare dihapus
