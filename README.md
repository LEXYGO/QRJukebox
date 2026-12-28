# 🎵 QR Jukebox

A lightweight, generic offline audio player that maps QR codes to your local music library. Perfect for DIY board games, scavenger hunts, or interactive exhibits.

<p align="center">
  <a href="https://f-droid.org/de/packages/com.lennardhanss.qrjukebox/">
    <img src="https://f-droid.org/badge/get-it-on-en.png" alt="Get it on F-Droid" height="100">
  </a>
</p>

## 🚀 How it works

The app scans a QR code containing a URL and maps it to a specific local audio file by mirroring the URL's path structure in your local filesystem.

**Generic Path Mapping:**
- The **Domain** of the URL is the root folder.
- All **Path Segments** before the last one are treated as subdirectories.
- The **Last Segment** is the Track ID (filename prefix).

Example: `https://example.com/en/collection01/00042`
Maps to: `<Media Root>/example.com/en/collection01/00042_*.mp3`

> [!TIP]
> **Coincidence?** This logic makes the app compatible with many popular modern music trivia games. If you have a local collection of the songs from your favorite game (e.g., *Hitster*), you can use this app as a fast, offline alternative to the official online player. It even supports the original edition URLs like `hitstergame.com/de/00308`.

## 📂 Folder Structure

Organize your media root folder to match the URLs you intend to scan. Folders and files can have optional descriptive suffixes after an underscore.

```text
<Media Root>/
└── example.com/
    └── en/
        └── collection01_Superhits/
            ├── 00042_Song Title.mp3
            └── 00043_Another Track.m4a
```

Supported formats: `.mp3`, `.m4a`, `.ogg`, `.wav`, `.flac`.

## 📦 Audio Packs (.qrj)

In addition to manual folder setups, QR Jukebox supports **Audio Packs (`.qrj`)**—packaged, encrypted zip archives containing audio files, cover art, and a manifest (`pack.json`) mapping URLs to tracks.

- **How to install**: Simply scan an audio pack QR code (or click an audiopack deep link). The app downloads, verifies the SHA-256 checksum, securely extracts, and installs the pack on your device.
- **Management**: You can enable, disable, or remove multiple installed packs and custom folders simultaneously in the **Audio Sources** menu.
- **Creation**: If you want to create your own audiopacks, check out the [audiopack-tools](audiopack-tools/) directory in the project repository.

The audiopack feature is **new**! You can easily try it out with the [demo pack](https://github.com/LEXYGO/QRJukebox-demopack).
## ✨ Features

- **Audio Packs (.qrj)**: Download, install, and manage encrypted offline audio packs via QR codes or deep links with automatic checksum verification.
- **Multiple Active Sources**: Enable multiple installed packs and custom folders simultaneously.
- **Fullscreen Cover Art**: Tap any cover image to view it in immersive fullscreen.
- **Offline First**: No internet connection required once your media is on the device.
- **Privacy Focused**: No tracking, no ads, no cloud sync.
- **Metadata & Art**: Displays Title, Artist, Album, and Fullscreen Cover Art from ID3 tags.
- **Customizable Playback**: Set a global start offset (e.g., 30s) to skip intros.
- **Game Timer**: Optional stopwatch to track "thinking time" per card.
- **Easy Navigation**: Quick 10s skip buttons and marquee for long titles.
- **Orientation Lock**: Fixed portrait mode for a consistent gaming experience.
- **Easy Setup**: Built-in directory picker for your media library.

## 🛠️ Built With

This project is built with [Flutter](https://flutter.dev) and powered by these amazing open-source libraries:

- **[flutter_zxing](https://pub.dev/packages/flutter_zxing)** - High-performance, FOSS QR code scanning using ZXing C++ via FFI (F-Droid compliant).
- **[audioplayers](https://pub.dev/packages/audioplayers)** - Reliable audio playback.
- **[audio_metadata_reader](https://pub.dev/packages/audio_metadata_reader)** - Pure-Dart metadata and album art extraction (F-Droid compliant).
- **[file_picker](https://pub.dev/packages/file_picker)** - Native directory selection.
- **[marquee](https://pub.dev/packages/marquee)** - Smooth scrolling for long titles.
- **[url_launcher](https://pub.dev/packages/url_launcher)** - Opening external links.
- **[path](https://pub.dev/packages/path)** - Cross-platform path manipulation.
- **[permission_handler](https://pub.dev/packages/permission_handler)** - Managing Android storage permissions.
- **[wakelock_plus](https://pub.dev/packages/wakelock_plus)** - Prevents the device from sleeping while playing.
- **[package_info_plus](https://pub.dev/packages/package_info_plus/install)** - To get package version during runtime.
- 
## 🔮 Future Ideas / Todo (Maybe Later)

- **Background Pack Downloads & Staging**: Support queuing multiple large audiopacks and downloading them in the background (via Android foreground services and persistent notifications) while using other apps. Since large packs are typically downloaded only once, this is kept as a potential future enhancement. 
- 
*If you know how to implement any of the above features in Flutter, you are very welcome to do so and contribute to this project ;-)!*


## 🎖️ Credits
Special thanks to **[@winston-smith](https://github.com/winston-smith)** for the idea and implementation of Audiopacks, and for writing the app's test suite.

## ⚖️ License

This project is licensed under the **MIT License**.

---
*Disclaimer: This app is a generic tool and not affiliated with, endorsed by, or associated with any specific board game manufacturer.*
