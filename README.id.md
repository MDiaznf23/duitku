# DuitKu

**Bahasa Indonesia** | [English](README.md)

Aplikasi manajemen keuangan harian untuk Android, dirancang untuk yang tidak mau pusing mencatat pengeluaran setiap saat.

Atur pos kebutuhan harian, lalu cukup centang kalau sudah dipakai. Aplikasi menghitung sendiri sisa saldo, jatah harian, dan apakah uangmu cukup sampai gajian berikutnya. Semua data tersimpan di perangkat, tanpa server dan tanpa internet.

## Mode

Ada dua mode yang bisa diganti kapan saja di tab Pengaturan. Masing-masing punya saldo dan riwayat sendiri.

- **Pengangguran** — satu saldo, pos harian, dan hitungan "tahan berapa hari" dari saldo yang ada.
- **Bekerja** — ada gaji, periode gaji, tabungan, dan beberapa kantong (Tunai, m-Banking, e-Wallet, dst).

## Fitur

### Bahasa
- Tampilan tersedia dalam **Bahasa Indonesia** dan **English**, dipilih di Pengaturan → Bahasa / Language. Nama pos dan kantong buatan sendiri tidak ikut diterjemahkan. Kata kunci pembaca notifikasi tetap bahasa Indonesia karena notifikasi bank & e-wallet berbahasa Indonesia.

### Pos kebutuhan
- **Frekuensi fleksibel** — tiap hari (bisa pilih hari tertentu saja), per periode (mis. 2 kali sebulan), selang minggu (mis. tiap 2 minggu di hari Jumat), atau **setiap N hari** (mis. tiap 2 hari, tiap 7 hari) dengan jumlah kali per putaran.
- **Checklist harian** — centang pos yang sudah dibayar, saldo langsung berkurang. Batal centang mengembalikan saldo.
- **Pos progres** — untuk pengeluaran yang dicicil atau terjadi berkali-kali (mis. jajan, top up). Tampil sebagai progress bar, tiap kali catat isi jumlah dan keterangan, dan hilang dari Beranda saat jatah terpenuhi.
  - Progress dihitung per **putaran** sesuai frekuensi pos: tiap hari = hari ini; per periode = sejak gajian terakhir (mode Bekerja) atau awal bulan (mode Pengangguran); selang minggu dan setiap N hari = putaran terakhir. Putaran baru selalu mulai dari 0, meski target putaran sebelumnya belum tercapai.
  - Kalau diatur "N kali per putaran", setelah satu jatah terpenuhi pos muncul lagi dari 0 sampai N kali tercapai.
- **Harga berubah-ubah** — untuk pos seperti kuota atau promo. Saat dicentang, kamu diminta mengisi harga yang benar-benar dibayar. Kalau 3 kali terakhir sering di atas jatah, aplikasi mengingatkan untuk menaikkan jatah default.
- **Pos prioritas** (mode Bekerja) — pos non-prioritas disembunyikan otomatis saat saldo tidak cukup.

### Catat pengeluaran lebih cepat
- **Pos otomatis** — di dialog "- Pengeluaran" ada pilihan pos berupa chip. Pos dipilihkan otomatis dari catatan: catatan yang pernah kamu masukkan ke sebuah pos dikenali lagi (mis. "Bakso D Munjul" → Jajan), atau catatan yang menyebut nama pos ("Bensin", "Jajan Hino"). Tetap bisa diganti sebelum disimpan. Pos yang jatahnya habis tetap menerima pengeluaran supaya kelihatan melebihi jatah.
- **Tombol cepat** — catatan yang dipakai minimal 3 kali dalam 60 hari terakhir muncul sebagai chip "Sering dicatat" (mis. "Parkir · 2.000"). Ketuk untuk mengisi jumlah, catatan, pos, dan kantong sekaligus; yang jarang (setahun sekali dsb) tidak muncul.
- **Pengingat harian** — Pengaturan → Pengingat & Riwayat. Notifikasi di jam pilihanmu untuk mencatat pengeluaran tunai dan belanja yang tidak ada notifikasinya (mis. ShopeePay saat belanja di Shopee).
- **Rapikan riwayat lama** — Pengaturan → Pengingat & Riwayat. Menautkan transaksi lama tanpa pos ke posnya berdasarkan catatan; semua bisa dicek dan dihapus centangnya dulu. Saldo tidak berubah.

### Kantong (mode Bekerja)
- **Banyak kantong** — buat kantong sesuai kebutuhan, masing-masing dengan jenis (Tunai, m-Banking, e-Wallet, Lainnya). Kantong bisa ditambah, diedit, dan dihapus di Pengaturan.
- **Kantong tabungan** — kantong yang ditandai tabungan tidak dihitung sebagai saldo yang bisa dipakai sehari-hari. Minimal harus ada satu kantong biasa dan satu kantong tabungan.
- **Ingat kantong terakhir** — kantong yang terakhir kamu pilih langsung jadi pilihan awal di dialog berikutnya, jadi tidak perlu ganti dari Tunai terus. Berlaku untuk pengeluaran, pemasukan, input gaji, ke tabungan, ambil tabungan, pos progres, dan pos harga berubah-ubah. Dialog Pindah Kantong mengingat pasangan Dari dan Ke sendiri. Pilihan tersimpan di `data.json`, jadi tetap diingat setelah aplikasi ditutup.
- **Pindah kantong** — pindahkan uang antar kantong, termasuk ke atau dari tabungan, dengan tombol tukar arah ⇅.
- **Set saldo manual** — koreksi saldo satu kantong. Selisihnya dicatat sebagai penyesuaian di riwayat.

### Gaji dan periode
- **Input gaji** — pilih kantong tujuan. Persentase tabungan otomatis dipotong dan dipindah ke kantong tabungan, dengan info tabungan dan sisa yang bisa dipakai tampil langsung saat mengetik.
- **Pengaturan gaji** — atur nominal gaji, panjang periode (hari), dan persentase tabungan.
- **Periode gaji** — progress bar hari ke-berapa dalam periode, dan hitung mundur ke gajian berikutnya.
- **Pemasukan tambahan** — catat uang masuk di luar gaji.

### Peringatan dan perhitungan otomatis
- **Rekap kebutuhan** — estimasi kebutuhan prioritas dan non-prioritas sampai gajian, dibandingkan dengan saldo, lengkap dengan uang bebas per hari.
- **Peringatan operasional melebihi gaji** — muncul saat menambah atau mengedit pos kalau total operasional per periode lebih besar dari gaji yang bisa dipakai.
- **Cek saldo otomatis** — setelah transaksi, aplikasi memberi tahu kalau saldo terbatas (pos non-prioritas disembunyikan), kritis, atau perlu talangan.
- **Talangan dari tabungan** — kalau saldo tidak cukup untuk pos prioritas tapi tabungan cukup, kekurangannya diambil dari tabungan dan dicatat di riwayat. Nominalnya dibulatkan ke atas ke kelipatan Rp50.000 atau Rp100.000 seperti tarik tunai di ATM (atau persis sebesar kekurangan, bisa dipilih). Kalau tabungan tidak cukup untuk kelipatan berikutnya, diambil sebanyak yang ada. Bisa dimatikan di Pengaturan → Talangan dari Tabungan; kalau mati, kamu hanya diberi peringatan dan saran nominal.

### Riwayat
- **Rekap harian** — transaksi dikelompokkan per tanggal dengan total masuk dan keluar, plus grafik batang harian.
- **Filter periode gaji** — lihat semua waktu atau satu periode gaji saja (mode Bekerja).
- **Label kantong** — tiap transaksi menampilkan kantong asal dan tujuan kalau kamu punya lebih dari satu kantong.
- **Hapus transaksi** — geser baris ke kiri. Saldo, centang checklist, dan catatan tren harga dikembalikan seperti sebelum transaksi itu. Menghapus gaji ikut menghapus potongan tabungannya. Entri penyesuaian saldo dan entri pembukuan otomatis tidak bisa dihapus sendiri.
- Perpindahan antar kantong dan penyesuaian saldo tidak dihitung sebagai pemasukan atau pengeluaran di rekap.
- **Tampilan Kalender** — tab Riwayat punya tiga tampilan: Daftar, Kalender, dan Ringkasan. Di Kalender, tiap tanggal menampilkan total keluar (merah) dan masuk (hijau) secara singkat (mis. -25rb, +1,2jt). Ketuk tanggal untuk melihat transaksinya di bawah kalender; baris tetap bisa digeser untuk dihapus. Tombol ‹ › pindah bulan dalam rentang yang sedang dipilih, dan filter yang aktif ikut berlaku.
- **Ringkasan yang bisa diketuk** — di tampilan Ringkasan, tiap baris "Pengeluaran per kantong" dan "Pengeluaran per pos" bisa diketuk. Kantong menampilkan rincian per pos; pos menampilkan rincian per kantong; keduanya diurutkan dari terbesar, ditambah semua transaksinya dari yang terbesar. Ketuk satu pos di dalam kantong untuk melihat transaksi pos itu di kantong itu saja. Baris "Lainnya" membuka daftar sisanya.

### Backup dan reset
- **Export dan Import** — simpan seluruh data ke file `.json` lewat dialog Save As, dan muat kembali di perangkat lain. Import menimpa data yang sedang aktif dan menolak file yang bukan data DuitKu.
- **Reset** — reset hari ini, reset saldo, reset riwayat, atau reset total. Semuanya meminta konfirmasi.
- **Migrasi otomatis** — file data dari versi lama dibuka dan dimigrasikan tanpa kehilangan data (skema sekarang versi 3).

### Baca notifikasi pembayaran (latar belakang)
- Ditangani layanan native Kotlin (`DuitkuNotifListener`), bukan plugin. Notifikasi bernominal disimpan ke antrean file `notif_queue.jsonl`, jadi **tidak hilang walau app ditutup atau dimatikan sistem**. Begitu app dibuka, antrean dipindah ke "Menunggu konfirmasi".
- `KeepAliveService` menampilkan notifikasi tetap (seperti VPN) supaya proses tidak dibunuh, mengecek pendengar tiap 15 menit, dan menyambung ulang bila putus.
- `BootReceiver` menyalakan layanan lagi setelah HP restart atau app di-update.
- Di Pengaturan ada panel "Agar tetap jalan di latar belakang" dengan status dan tombol pintas ke penghemat baterai, Autostart (Xiaomi/Redmi), dan Info aplikasi.
- **Pos di konfirmasi notifikasi** — transaksi keluar dari notifikasi langsung ditebak posnya (dari catatan atau riwayat, mis. "ShopeeFood" → Jajan) dan ditampilkan di tiap baris "Menunggu konfirmasi". Ketuk baris untuk mengganti pos, kantong, jumlah, atau catatan. Tanggal transaksi mengikuti tanggal notifikasi masuk.
- **Iklan disaring** — notifikasi promo dari aplikasi terdaftar tidak masuk "Belum terbaca".

## Struktur

```
lib/
  main.dart          -> shell aplikasi (app bar, bottom nav, simpan data)
  models.dart        -> struktur data, migrasi skema, baca/tulis data.json
  logic.dart         -> semua logika bisnis (transaksi, periode, rekap, peringatan)
  dialogs.dart       -> dialog jumlah, gaji, pindah kantong, form kantong, form pos
  i18n.dart          -> teks Bahasa Indonesia / English
  import_export.dart -> export dan import file data.json
  notif_parser.dart  -> mengenali nominal dan jenis transaksi di notifikasi
  notif_service.dart -> jembatan ke layanan notifikasi native, antrean konfirmasi
  theme.dart         -> palet warna dan tema (dark secara default)
  widgets/
    common.dart      -> stat card, baris pos, baris riwayat, rekap, grafik, dll
  screens/
    beranda_tab.dart     -> statistik, checklist harian, tombol aksi
    alokasi_tab.dart     -> kelola pos (tambah, edit, hapus)
    riwayat_tab.dart     -> daftar riwayat, kalender, ringkasan
    pengaturan_tab.dart  -> mode, gaji, kantong, bahasa, backup, reset
    notif_settings.dart  -> pengaturan & diagnosa baca notifikasi
    pending_sheet.dart   -> daftar "Menunggu konfirmasi"
    relink_sheet.dart    -> rapikan riwayat lama
android/app/src/main/kotlin/com/example/duitku/
  DuitkuNotifListener.kt, KeepAliveService.kt, BootReceiver.kt,
  NotifQueue.kt, DailyReminder.kt, MainActivity.kt
```

## Cara menjalankan

1. Install Flutter SDK: https://docs.flutter.dev/get-started/install
2. Buka folder project, lalu ambil dependency:

   ```bash
   flutter pub get
   ```

3. Siapkan ikon aplikasi di `assets/icon.png` (dipakai oleh `flutter_launcher_icons`, lihat `pubspec.yaml`).
4. Colokkan HP Android (aktifkan USB debugging) atau jalankan emulator, lalu:

   ```bash
   flutter run
   ```

5. Untuk build APK:

   ```bash
   flutter build apk --release --split-per-abi
   ```

   APK hasil build ada di `build/app/outputs/flutter-apk/`. Kebanyakan HP memakai `app-arm64-v8a-release.apk`.

## Penyimpanan data

Data disimpan lokal di `data.json` pada folder dokumen aplikasi. Tidak ada koneksi ke server atau internet sama sekali. Gunakan Export di tab Pengaturan untuk membuat cadangan atau memindahkan data ke perangkat lain.

## Dukung proyek ini

DuitKu gratis dan open source. Kalau aplikasi ini membantumu mengatur uang, kamu bisa mentraktir pembuatnya segelas kopi ☕

[![Trakteer](https://img.shields.io/badge/Trakteer-mdiaznf23-BE1E2D?style=for-the-badge)](https://trakteer.id/mdiaznf23)
[![PayPal](https://img.shields.io/badge/PayPal-mdiaznf23-00457C?style=for-the-badge&logo=paypal&logoColor=white)](https://www.paypal.com/paypalme/mdiaznf23)

- **Trakteer** — untuk pendukung di Indonesia (QRIS, e-wallet, transfer bank).
- **PayPal** — untuk pendukung dari luar negeri.

Dukungan lain juga sangat berarti: beri ⭐ di repo ini, laporkan bug lewat [Issues](https://github.com/MDiaznf23/Duitku/issues), atau kirim pull request.

