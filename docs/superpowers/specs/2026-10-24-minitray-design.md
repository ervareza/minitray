# MiniTray — Rancangan

Tanggal: 2026-10-24
Pemilik: Ervareza (GitHub `ervareza`)
Status: disetujui pemilik (2026-10-24)

## 1. Apa dan kenapa

MiniTray adalah aplikasi monitor sistem untuk menu bar macOS. Aplikasi ini
menampilkan kecepatan network, CPU, RAM, dan angka sistem lain langsung di
tray, dengan panel detail saat ikonnya diklik.

Kenapa dibuat:

- **Sangat, sangat ringan.** Ini syarat utama dari pemilik. Monitor sistem
  yang ikut membebani sistem itu gagal, walaupun fiturnya lengkap.
- **Terasa seperti bagian dari macOS.** Tampilannya harus menyatu dengan
  tema OS saat ini (macOS 26 Tahoe, Liquid Glass, mode gelap atau terang)
  tanpa warna atau gaya asing.
- **Bisa diatur sendiri oleh penggunanya.** Setiap orang memilih angka apa
  yang tampil di tray dan dengan gaya apa.
- **Open source** di GitHub pemilik, untuk dipakai siapa saja.

Mesin pemilik (acuan pengujian utama): MacBook Air M1 (`MacBookAir10,1`),
RAM 8 GB, macOS 26.6.2, mode gelap, aksen bawaan, transparansi aktif, tanpa
notch, tanpa kipas. Saat ini hanya Command Line Tools yang terpasang (tanpa
Xcode penuh), Swift 6.3.2.

## 2. Tujuan

1. Menampilkan angka sistem di menu bar, dengan isi dan gaya yang dipilih
   pengguna.
2. Panel detail berisi semua angka saat ikon diklik.
3. Jendela Pengaturan terpisah untuk mengatur semuanya, dengan pratinjau
   langsung.
4. Opsi jalan otomatis saat login.
5. Rilis open source yang bisa diunduh dan dipakai tanpa Xcode.

## 3. Bukan tujuan (v1)

- Riwayat jangka panjang atau grafik berhari-hari (hanya grafik pendek di
  panel).
- Notifikasi atau peringatan ("CPU di atas 90%").
- Kontrol kipas, GPU, sensor selain suhu chip.
- Ikon di Dock atau jendela utama. Aplikasi hanya hidup di tray.
- App Store, Homebrew cask, auto-update (Sparkle). Bisa menyusul setelah v1.
- Tanda tangan dan notarisasi Apple (pemilik tidak punya akun Apple
  Developer berbayar).

## 4. Anti-tujuan (gagal walau "jalan")

- Berat: memakai Electron, Tauri, web view, atau proses pembantu yang
  berjalan terus.
- Menjalankan perintah shell (`top`, `ps`, `vm_stat`, dan sejenisnya) untuk
  mengambil data. **Satu pengecualian, disetujui pemilik:** `/bin/ps` untuk
  daftar "Paling boros", hanya selama panel terbuka (lihat bagian 7).
- Lebar item di menu bar bergoyang-goyang setiap angka berubah.
- Tampilan tray berwarna atau bergaya yang tidak cocok dengan ikon sistem di
  sebelahnya.
- Meminta password admin, izin Accessibility, Full Disk Access, atau
  memasang helper/daemon.
- Mengirim data apa pun keluar dari Mac (tidak ada analytics, tidak ada akses
  internet sama sekali).

## 5. Batasan

- **Bahasa dan UI:** Swift native. AppKit untuk item tray (`NSStatusItem`).
  SwiftUI untuk isi panel dan jendela Pengaturan. Diputuskan bersama pemilik.
- **Bangun tanpa Xcode:** proyek berbasis Swift Package Manager. `swift build`
  menghasilkan binary, lalu script merakitnya menjadi `MiniTray.app`. Proyek
  harus bisa dibangun hanya dengan Command Line Tools.
- **Versi macOS minimum: 13 (Ventura).** *Keputusan Claude.* Di macOS 26
  tampil dengan Liquid Glass. Di versi lebih lama memakai material blur
  standar (`NSVisualEffectView` / `.regularMaterial`).
- **Arsitektur:** universal binary (arm64 + x86_64), supaya Mac Intel juga
  bisa memakai. *Keputusan Claude.*
- **Lisensi:** MIT. Repo: `github.com/ervareza/minitray`. *Keputusan Claude,
  pemilik tidak keberatan.*
- **Bahasa aplikasi:** Inggris (bawaan) dan Bahasa Indonesia, mengikuti
  bahasa sistem, bisa diganti di Pengaturan. *Keputusan Claude.*
- **Bundle identifier:** `io.github.ervareza.minitray`. *Keputusan Claude.*
- **Anggaran performa** (diukur di MacBook Air M1, interval 2 detik, panel
  tertutup, 3 item tray bawaan):
  - Memori **footprint** (angka "Memory" di Activity Monitor) di bawah 30 MB
    setelah 1 jam berjalan. *Keputusan Claude:* diukur dengan footprint, bukan
    RSS. Uji coba di Mac pemilik: aplikasi `NSStatusItem` kosong sudah 32 MB
    RSS tapi hanya 11 MB footprint (20 MB footprint setelah popover SwiftUI
    dibuka sekali), jadi batas RSS 30 MB mustahil dan menyesatkan.
  - CPU rata-rata di bawah 0,5%.
  - Tidak ada pertumbuhan memori dari waktu ke waktu (tidak ada leak).

## 6. Pengalaman pengguna

### 6.1 Tray

- Satu `NSStatusItem` berisi semua angka yang dinyalakan, berurutan sesuai
  pengaturan. *Keputusan Claude:* satu item, bukan satu item per angka,
  supaya urutan dan jarak konsisten. Pengguna macOS 26 tetap bisa
  menyembunyikan item ini lewat pengaturan Menu Bar sistem.
- Angka yang bisa ditampilkan: **Network**, **CPU**, **RAM**, **Disk**,
  **Baterai**, **Suhu chip**.
- Bawaan saat pertama kali dijalankan: Network + CPU + RAM, semua bergaya
  Teks.
- Gaya per angka (dipilih pengguna, per angka):
  - **Teks** — dua baris kecil bertumpuk, label di atas angka (Network:
    ↑ upload di atas, ↓ download di bawah).
  - **Grafik** — grafik mini: CPU sebagai batang kecil riwayat pendek, RAM
    sebagai meter vertikal, angka lain menyesuaikan.
  - **Baris** — teks satu baris ukuran normal (contoh: `↓1.4M ↑12K`,
    `CPU 12%`).
  - **Ikon** — hanya simbol SF Symbol yang mewakili angka itu.
- Seluruh isi tray digambar sebagai **template image** (monokrom), supaya
  macOS otomatis mewarnainya sesuai menu bar: gelap, terang, Clear, atau
  Tinted. Tidak ada warna sendiri di tray.
- Lebar setiap angka dicadangkan sesuai teks terpanjang yang mungkin, dan
  angka memakai digit lebar tetap (tabular), sehingga lebar item tidak
  berubah saat angka berubah.
- Klik item tray: buka/tutup panel.
- Baterai otomatis disembunyikan di Mac tanpa baterai. Suhu disembunyikan
  bila sensor tidak bisa dibaca.

Contoh tampilan yang sudah disetujui ada di
`.superpowers/brainstorm/9255-1792827436/content/tray-style.html`.

### 6.2 Panel (saat ikon diklik)

Popover di bawah item tray, lebar sekitar 320 pt, material Liquid Glass di
macOS 26. Isinya, dari atas ke bawah:

1. **Network** — antarmuka aktif (misal Wi‑Fi), kecepatan ↓ dan ↑ saat ini,
   grafik pendek ↓/↑ (sekitar 60 sampel terakhir), total pemakaian hari ini.
2. Kotak 2×2:
   - **CPU** — persen total, bar, jumlah core (P + E).
   - **RAM** — terpakai / total, bar, status memory pressure (normal /
     waspada / kritis, dengan titik warna).
   - **Disk** — sisa ruang, kecepatan baca dan tulis.
   - **Baterai** — persen, sisa waktu, status mengisi, kesehatan baterai,
     jumlah cycle.
3. **Paling boros** — 3 sampai 5 aplikasi dengan pemakaian CPU tertinggi,
   beserta CPU% dan memori. *Keputusan Claude:* dikelompokkan per aplikasi,
   seperti di contoh tampilan (proses helper seperti "Claude Helper
   (Renderer)" digabung ke "Claude", dengan menelusuri jalur ke bundle
   `.app` terluar; proses WebKit seperti `com.apple.WebKit.WebContent`
   digabung ke aplikasi pemiliknya lewat
   `responsibility_get_pid_responsible_for_pid`, API privat hanya-baca).
   Bila pengelompokan gagal, tampilkan nama proses apa adanya. Proses
   sistem (WindowServer, kernel_task, dan lain-lain) ikut tampil.
4. Baris bawah: suhu chip, tombol ⚙︎ Pengaturan, dan Keluar (Quit).

Warna di panel (bar, titik status, garis grafik) memakai warna sistem macOS
(`systemGreen`, `systemYellow`, `systemRed`, warna aksen), sehingga tetap
cocok di mode gelap maupun terang.

*Tebakan Claude, tidak dibantah pemilik:* pengguna bisa memilih kotak mana
yang tampil di panel lewat tab Panel di Pengaturan.

Contoh tampilan yang sudah disetujui ada di
`.superpowers/brainstorm/9255-1792827436/content/panel.html`.

### 6.3 Jendela Pengaturan

Jendela standar macOS terpisah, dibuka dari tombol ⚙︎ di panel (pemilik
memilih ini dibanding pengaturan di dalam panel). Tab:

- **Umum** — jalan otomatis saat login, interval pembaruan (1 / 2 / 5 detik,
  bawaan 2), bahasa (Sistem / English / Bahasa Indonesia).
- **Tray** — pratinjau menu bar di bagian atas yang berubah langsung. Di
  bawahnya daftar angka; tiap baris punya tombol nyala/mati, pemilih gaya
  (Teks / Grafik / Baris / Ikon), dan bisa diseret untuk mengubah urutan.
- **Panel** — nyala/mati kotak di panel.
- **Tentang** — versi, link repo GitHub, lisensi.

Semua perubahan langsung berlaku tanpa tombol Simpan. Pengaturan disimpan di
`UserDefaults`.

Contoh tampilan yang sudah disetujui ada di
`.superpowers/brainstorm/9255-1792827436/content/settings-layout.html`
(pilihan A).

### 6.4 Jalan saat login

Pakai `SMAppService.mainApp` (macOS 13+). Bawaan: mati, pengguna yang
menyalakan. Karena aplikasi tidak ditandatangani Apple, perilakunya harus
diuji pada build rilis yang dipasang di `/Applications`. Bila pendaftaran
gagal, tampilkan pesan singkat di tab Umum yang menjelaskan cara menambahkan
lewat System Settings → General → Login Items.

## 7. Sumber data

Semua data diambil langsung lewat API sistem, tanpa menjalankan perintah
shell, tanpa izin khusus.

| Angka | Sumber | Catatan |
|---|---|---|
| CPU total & per core | `host_processor_info` (selisih tick antar sampel) | Jumlah P/E core dari `sysctl hw.perflevel0/1.physicalcpu` |
| RAM terpakai | `host_statistics64(HOST_VM_INFO64)` | Definisi "terpakai" mengikuti Activity Monitor: app memory + wired + compressed |
| Memory pressure | `sysctl kern.memorystatus_vm_pressure_level` | 1 = normal, 2 = waspada, 4 = kritis |
| Network | `sysctl` `NET_RT_IFLIST2` (`if_data64`, counter 64-bit) | Hanya antarmuka utama (dari `SCDynamicStore`, `State:/Network/Global/IPv4`), supaya lalu lintas VPN tidak terhitung ganda |
| Total network hari ini | Akumulasi selisih byte | Reset tengah malam waktu lokal, disimpan di `UserDefaults` supaya selamat saat aplikasi ditutup |
| Disk sisa | `URLResourceValues.volumeAvailableCapacityForImportantUsage` pada `/` | Sama dengan angka di Finder |
| Disk baca/tulis | IOKit `IOBlockStorageDriver` → `Statistics` (`Bytes (Read)` / `Bytes (Write)`) | Selisih antar sampel |
| Baterai | `IOPSCopyPowerSourcesInfo` (persen, mengisi, sisa waktu); IORegistry `AppleSmartBattery` (`CycleCount`, kapasitas maksimum vs desain) | Disembunyikan di Mac tanpa baterai |
| Suhu chip | `IOHIDEventSystemClient` (API privat, hanya baca) | Bisa rusak di update macOS; jika gagal, disembunyikan tanpa error. Hanya baca, tidak pernah menulis ke SMC |
| Paling boros | `/bin/ps -axo pid=,pcpu=,rss=,comm=` (dijalankan langsung lewat `Process`, tanpa shell) | **Hanya selama panel terbuka**, satu kali per interval. Keputusan pemilik: API sistem tanpa hak admin tidak bisa membaca proses sistem (WindowServer, kernel_task, mds_stores), sedangkan `ps` bisa. Saat panel tertutup, `ps` tidak pernah dijalankan |

## 8. Cara kerja supaya ringan

- Satu timer (`DispatchSourceTimer`) dengan toleransi (leeway) supaya macOS
  bisa menggabungkan wakeup. Tidak ada timer per angka.
- **Saat panel tertutup:** hanya angka yang tampil di tray yang diambil.
  **Saat panel terbuka:** semua angka plus daftar proses.
- Timer berhenti saat layar tidur (`NSWorkspace.screensDidSleepNotification`)
  dan jalan lagi saat layar bangun.
- Panel dan jendela Pengaturan dibuat saat dibuka dan dilepas saat ditutup,
  supaya tidak memakan memori ketika tidak dipakai.
- Gambar tray dibuat ulang hanya bila teks atau nilai yang ditampilkan
  berubah.
- Tidak ada dependency pihak ketiga.

## 9. Distribusi

- Repo publik `ervareza/minitray`, lisensi MIT, README berbahasa Inggris
  (boleh ada bagian Bahasa Indonesia), berisi tangkapan layar, cara pasang,
  dan cara membuka aplikasi yang belum ditandatangani Apple (System Settings
  → Privacy & Security → Open Anyway, atau
  `xattr -dr com.apple.quarantine /Applications/MiniTray.app`).
- Aplikasi ditandatangani ad-hoc (`codesign -s -`), tidak dinotarisasi.
- GitHub Actions: saat tag `v*` di-push, build universal di runner macOS,
  rakit `MiniTray.app`, kompres menjadi `MiniTray-<versi>.zip` (pakai
  `ditto`), lalu unggah ke GitHub Releases.
- Script lokal (misal `scripts/bundle.sh`) menghasilkan `.app` yang sama di
  mesin pemilik tanpa Xcode.

## 10. Pengujian

- Unit test (`swift test`) untuk bagian logika murni: format angka (byte →
  `1.4 MB/s`), hitungan selisih CPU dan network, reset total harian di tengah
  malam, cadangan lebar teks.
- Cek manual di MacBook Air M1: mode gelap dan terang, Liquid Glass Clear dan
  Tinted, Reduce Transparency, ganti Wi‑Fi ke kabel/hotspot, lepas/pasang
  charger, tidur/bangun.
- Ukur anggaran performa (bagian 5) dengan Activity Monitor atau
  `footprint`/`top -pid` setelah 1 jam berjalan.

## 11. Diserahkan ke pembuat

- Struktur folder dan pembagian modul di dalam paket Swift.
- Detail visual gaya Grafik untuk tiap angka, ikon SF Symbol yang dipakai,
  ikon aplikasi.
- Jumlah sampel grafik di panel, jumlah proses di "Paling boros" (3–5).
- Format satuan (KB/s, MB/s; desimal) asalkan ringkas dan tidak bergoyang.
- Cara menangani kasus tepi (tidak ada network, sensor tidak terbaca), asal
  tidak memunculkan error ke pengguna.

## 12. Pertanyaan terbuka

Tidak ada. Sumber data "Paling boros" sudah diputuskan pemilik: `ps`
hanya selama panel terbuka.
