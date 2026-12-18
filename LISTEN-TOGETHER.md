# Listen Together (dengar bareng)

## What it does
- **Buat ruang**: membuat room dengan kode 6 karakter (tanpa 0/O/1/I).
- **Ikut ruang**: masukkan kode. Undangan ke teman belum ada (menunggu fitur teman).
- **Host** memutar lagu dari pemutar biasa. Lagu, antrean (30 lagu), posisi, dan
  status putar/jeda dikirim ke Firestore (debounce 400 ms, lalu tiap 15 detik).
- **Anggota** mengikuti: ganti lagu, lalu lompat ke posisi host (memperhitungkan
  waktu sejak publikasi terakhir), dan ikut play/pause. Lompat hanya bila selisih
  lebih dari 1,5 detik.
- **Tutup ruang** (host) / **Keluar** (anggota).

## What does NOT travel
Audio. Setiap anggota memutar dari sumbernya sendiri. Hanya judul, artis,
sampul, durasi, dan `ytid` yang dikirim.

## Known limits (be honest with users)
- Anggota yang menekan pause sendiri akan kembali mengikuti host pada perubahan
  berikutnya dari host. Kunci kontrol untuk anggota belum dibuat.
- Sinkronisasi bergantung pada jam HP. Estimasi selisih jam didapat dari
  `joinedAt` yang diberi server. Selisih ratusan milidetik masih mungkin.
- Lagu harus bisa diputar di HP anggota. Lagu yang tidak tersedia di satu HP
  tidak akan terdengar di sana.
- Belum ada batas jumlah anggota dan belum ada anti-spam. Gunakan App Check dan
  kuota Firestore bila ramai (lihat FIRESTORE-SECURITY.md).
- Desktop (Windows/Linux) tidak mendukung fitur ini (stub di `tool/`).

## Firestore layout
- `rooms/{code}`: `hostUid`, `hostName`, `open`, `song`, `queue`, `queueIndex`,
  `playing`, `positionMs`, `updatedAt`.
- `rooms/{code}/members/{uid}`: `name`, `isHost`, `joinedAt`.

## Security rules (see firestore.rules)
- Hanya host yang boleh mengubah dokumen room; host tidak bisa diganti.
- Anggota hanya menulis dokumen membernya sendiri.
- Anggota tidak boleh mengaku `isHost` kecuali uid-nya memang host.
- Panjang nama dan antrean dibatasi.

## Manual steps
1. Pastikan Firestore sudah memakai `firestore.rules` terbaru (Publish ulang).
2. Di Firebase console, buat index bila diminta saat pertama dipakai.
3. Uji dengan **dua akun dan dua HP**: buat ruang di satu, ikut di yang lain,
   lalu ganti lagu, pause, geser, dan tutup ruang.

## Status
- Implemented: logika sinkron, layanan, halaman, rute, aturan keamanan, stub desktop.
- Unit tested: `test/listen_together_sync_test.dart` (belum dijalankan).
- Tested on devices: belum.
