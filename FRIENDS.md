# Friends (teman)

## Features
- Cari pengguna dengan **username** (tanpa email).
- Kirim permintaan. Penerima harus **menerima**; pengirim bisa membatalkan.
- Permintaan tidak bisa dobel (satu arah per pasangan), dan tidak bisa ke diri sendiri.
- Daftar teman, hapus teman (dua sisi).
- **Blokir**: menghapus pertemanan dan permintaan, dan mencegah permintaan baru dari yang diblokir.

## Firestore
- `friendRequests/{fromUid_toUid}`: `fromUid`, `toUid`, nama dan username keduanya, `createdAt`.
- `friends/{uid}/list/{friendUid}`: copy milik masing-masing. Dibuat hanya oleh
  penerima permintaan, dalam satu batch bersama penghapusan permintaan.
- `blocks/{uid}/list/{blockedUid}`: pribadi, hanya pemilik.

## Security (firestore.rules)
- Pertemanan tidak bisa dibuat sepihak: rules memeriksa permintaan yang sah.
- Permintaan tidak bisa dibuat jika sudah berteman, sudah ada permintaan, atau yang
  dituju memblokir pengirim.
- Email tidak pernah disimpan atau ditampilkan. Profil publik hanya nama, username,
  dan bio.

## Known limits
- Belum ada status online dan aktivitas musik teman (fitur berikutnya).
- Belum ada chat. Belum ada anti-spam (App Check / kuota) untuk permintaan massal.
- Permintaan yang sudah ditolak bisa dikirim lagi oleh pengirim. Belum ada cooldown.
- Pemblokiran disimpan, tapi layar daftar blokir belum dibuat (ada fungsi `unblock`).

## Status
- Implemented: logika, layanan, halaman, rules, stub desktop.
- Unit tested: `test/friends_logic_test.dart` (belum dijalankan).
- Tested on devices: belum.
- Pakai `firestore.rules` terbaru; publish ulang di Firebase Console.
