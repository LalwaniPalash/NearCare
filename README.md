<div align="center">
  <img src="assets/icons/app_logo.png" alt="NearCare Logo" width="120" height="120" />
  <h1>NearCare</h1>
  <p><strong>Offline AI Health Assistant for Rural India</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Flutter-3.11+-02569B?logo=flutter" alt="Flutter" />
    <img src="https://img.shields.io/badge/Gemma_4_E2B-On--Device-4285F4?logo=google" alt="Gemma 4" />
    <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS-lightgrey" alt="Platform" />
    <img src="https://img.shields.io/badge/Offline-100%25-success" alt="Offline" />
    <img src="https://img.shields.io/badge/License-Apache_2.0-blue" alt="License" />
  </p>

  <p>
    <a href="https://github.com/LalwaniPalash/NearCare/releases/latest">
      <img src="https://img.shields.io/github/v/release/LalwaniPalash/NearCare?label=Download%20APK&color=brightgreen" alt="Download APK" />
    </a>
  </p>

  <p><em>Gemma 4 Good Hackathon Submission — Kaggle 2026</em></p>
</div>

---

## The Problem

India has **1 doctor for every 10,189 people** in rural areas. In Meghalaya alone (3.4 M people), the nearest hospital can be hours away, and mobile data is unreliable or nonexistent.

When a seizure strikes, a child burns their hand, or a snakebite happens — **the first 30 minutes determine outcomes**. Most people have no guidance at all.

## The Solution

NearCare puts a trained health assistant in every pocket — one that works **completely offline**, with no internet, no server, no monthly fee.

Snap a photo of a symptom, describe an emergency in text, and NearCare:
- Triages urgency (Green / Yellow / Red)
- Gives step-by-step care instructions
- Surfaces danger signs that require evacuation
- Grounds every response in official **ASHA / MOHFW protocols**

All powered by **Google Gemma 4 E2B running entirely on the device**.

---

## Features

| | Feature | Description |
|---|---|---|
| 📷 | **Photo analysis** | Vision inference — photograph a wound, rash, or injury |
| 💬 | **Text-only mode** | Describe a situation without a photo |
| 🔗 | **Photo + text** | Combine both for richer context |
| 🚦 | **Urgency triage** | Clear Green / Yellow / Red signal with explanation |
| 📋 | **Protocol injection** | 20 ASHA/MOHFW conditions auto-matched and injected into context |
| 📖 | **Health Directory** | Offline library of all 20 conditions — browsable, searchable |
| ✈️ | **Fully offline** | Zero network calls during inference |
| 🔄 | **Resumable download** | One-time model download with retry — survives poor connectivity |

---

## Download

Pre-built binaries are available in [**GitHub Releases**](https://github.com/LalwaniPalash/NearCare/releases/latest).

| Platform | File | Notes |
|---|---|---|
| Android | `NearCare.apk` | minSdk 21, arm64 + x86_64 |
| iOS | `NearCare.ipa` | Sideload via AltStore / TestFlight |

> **Note:** First launch downloads the Gemma model (~2.4 GB). Requires Wi-Fi or a hotspot once. After that, fully offline.

---

## Tech Stack

| Layer | Technology |
|---|---|
| UI | Flutter 3.11 (Dart) |
| On-device inference | `flutter_gemma ^0.14.1` (LiteRT / MediaPipe) |
| Model | `gemma-4-E2B-it.litertlm` — 2.41 GB |
| Local DB | SQLite (`sqflite`) |
| Model download | `background_downloader ^9.5.0` — resumable, 5 retries |
| Photo input | `image_picker`, `file_picker` |

---

## Getting Started

### Prerequisites

- Flutter SDK ≥ 3.11
- Android: minSdk 21, NDK r27+
- iOS: Xcode 15+, iOS 16.0+
- ~3 GB free device storage

### Run from source

```bash
git clone https://github.com/LalwaniPalash/NearCare.git
cd NearCare
flutter pub get
flutter run
```

On first launch the app downloads the Gemma model (~2.4 GB). All subsequent runs are fully offline.

### Build release APK

```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

### Build iOS

```bash
flutter build ipa --release
# Then archive and export via Xcode
```

---

## Architecture

```
lib/
├── main.dart
├── screens/
│   ├── home_screen.dart           # 3 input modes + Health Directory nav
│   ├── assessment_screen.dart     # Photo/text → inference → result display
│   ├── model_setup_screen.dart    # First-launch model download UI
│   ├── protocols_screen.dart      # Offline Health Directory
│   └── history_screen.dart        # Past assessments
├── services/
│   ├── gemma_service.dart         # LiteRT inference + protocol injection
│   ├── protocol_service.dart      # Keyword → condition matching
│   ├── model_manager.dart         # Resumable download management
│   └── function_registry.dart
├── widgets/
│   ├── urgency_card.dart
│   ├── treatment_steps.dart
│   └── loading_animation.dart
└── data/
    └── database.dart
assets/
├── data/protocols.json            # 20 ASHA/MOHFW conditions
└── icons/app_logo.png
```

### Inference strategy

```
GPU vision (Gemma 4 multimodal)
   └─ fallback → GPU text-only  (Adreno 6xx, Mali-G5x)
         └─ fallback → CPU text
```

### Structured output schema

```
URGENCY:      Green | Yellow | Red
WHAT I SEE:   ...
CARE STEPS:   1. ... 2. ...
DANGER SIGNS: ...
FOLLOW UP IN: ...
```

---

## How protocol injection works

`ProtocolService` maintains 60+ keyword mappings (e.g. "seizure", "convulsion", "fits" → `febrile_seizures`). When the user's text matches up to 2 conditions, the corresponding ASHA/MOHFW protocol — steps, medications, danger signs, referral criteria — is appended to the Gemma system prompt before inference. This grounds responses in official guidelines without any internet access.

---

## License

Licensed under the **Apache License 2.0** — see [LICENSE](LICENSE) for details.

---

<div align="center">
  <sub>Built for the <strong>Gemma 4 Good Hackathon</strong> · May 2026</sub>
</div>
