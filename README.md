# MiniTray

A very lightweight system monitor for the macOS menu bar. Network speed, CPU, memory, disk, battery and chip temperature, drawn like the system's own icons and following your theme: dark or light, Liquid Glass Clear or Tinted.

<img src="docs/screenshot.png" alt="MiniTray Control Center Liquid Glass panel" width="460" />

## Features

- **Menu bar:** choose which numbers to show (network, CPU, memory, disk, battery, chip temperature), their order, and a style per number: text, graph, line or icon.
- **Panel:** macOS Control Center-style floating Liquid Glass panel on macOS 26/27 (vibrant material on macOS 13–25) with native Control Center open/close spring animation, menu bar highlight pill, blue-and-white icon badges, live network speed and smooth sparkline, today's network total, CPU per core type, Activity Monitor-matched memory (`App`, `Wired`, `Compressed`, `Swap`) and memory pressure, disk space and throughput, battery health and cycles, and top apps with per-app physical memory footprint (`phys_footprint`, system processes included).
- **Theme-aware:** automatically adapts to Light and Dark mode, dark/light menu bar appearance, and Liquid Glass without needing a manual click or reopen.
- **Settings window:** live preview, drag to reorder, launch at login, update interval (1, 2 or 5 seconds), English or Bahasa Indonesia.
- Native Swift and AppKit, no Electron, no web view, no third-party dependencies.
- Runs on macOS 13 Ventura or later, on Apple Silicon and Intel. Native Liquid Glass on macOS 26 and 27.

## Install

1. Download `MiniTray-<version>.zip` from [Releases](https://github.com/ervareza/minitray/releases) and unzip it.
2. Drag `MiniTray.app` to **Applications**.
3. Open it. MiniTray is not signed with an Apple Developer ID, so macOS blocks the first launch. Go to **System Settings → Privacy & Security** and click **Open Anyway**. You can also run:

   ```bash
   xattr -dr com.apple.quarantine /Applications/MiniTray.app
   ```

MiniTray has no Dock icon. Quit it from the panel.

## Privacy

- MiniTray never connects to the internet and collects nothing.
- All readings come from macOS system interfaces. The one exception is `/bin/ps`, which MiniTray runs only while the panel is open, because without admin rights it is the only way to see system processes such as WindowServer. With the panel closed, `ps` never runs.
- No admin password, Accessibility or Full Disk Access permission is needed.

## Performance

Measured for one hour on a MacBook Air M1 (8 GB) with an external display, default settings, panel closed:

- **Memory:** about 13 MB (footprint, the "Memory" column in Activity Monitor), flat over the hour.
- **CPU:** about 0.5–0.6% at the default 2-second interval. Reading the numbers costs only ~0.07%; the rest is macOS redrawing the menu bar item, once per display. A longer interval (Settings → General) means fewer redraws.
- **While the panel is open:** a little more, because the top-apps list runs `ps` every interval. Nothing extra once it closes.

## Build from source

Command Line Tools are enough; Xcode is not required.

```bash
scripts/test.sh        # run the tests
scripts/bundle.sh      # build dist/MiniTray.app (universal) and a zip
ARCHS=arm64 scripts/bundle.sh   # faster, Apple Silicon only
```

## License

[MIT](LICENSE) © 2026 Ervareza

---

## Bahasa Indonesia

MiniTray adalah monitor sistem super ringan untuk menu bar macOS: kecepatan network, CPU, RAM, disk, baterai, dan suhu chip. Tampilannya otomatis mengikuti tema macOS kamu.

**Cara pasang:** unduh zip dari [Releases](https://github.com/ervareza/minitray/releases), pindahkan `MiniTray.app` ke folder Applications, lalu buka. Karena aplikasi ini belum ditandatangani Apple, saat pertama dibuka macOS akan memblokirnya. Buka **System Settings → Privacy & Security**, lalu klik **Open Anyway**.

Bahasa aplikasi bisa diganti ke Bahasa Indonesia di **Pengaturan → Umum → Bahasa**.
