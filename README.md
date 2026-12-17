<div align="center">

![H-CVFlow Banner](assets/github/social-preview.png)

# H-CVFlow

**Write your CV once. Switch views for any job. Export clean PDF and Word files anywhere.**

[![Release](https://img.shields.io/badge/Version-v2.2.0-111111?style=for-the-badge&labelColor=27272A)](https://github.com/naimurhamim/H-CVFlow-CV-Updater-App/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20Windows-111111?style=for-the-badge&labelColor=27272A)](#download--install-no-coding-needed)
[![Sync](https://img.shields.io/badge/Backup-Own%20Gmail%20Drive-111111?style=for-the-badge&labelColor=27272A)](#your-privacy--data)
[![License](https://img.shields.io/badge/License-MIT-111111?style=for-the-badge&labelColor=27272A)](LICENSE)

</div>

---

## What is H-CVFlow? (In Plain Words)

Imagine keeping one clean **Master Notebook** of everything you have ever built, learned, and achieved.

Whenever you apply for a new job or internship, you do not need to copy-paste old Word files or fix broken margins anymore:

1. **Edit your details once** in a calm, distraction-free editor.
2. **Pick or create a Role View** (for example, *AI & ML* or *Formal Classic*) and hide/show projects with one tap — without duplicating data.
3. **See a real live A4 preview** as you type, choose from **4 ATS-friendly templates** (**CV1 Modern ATS**, **CV2 Classic Photo**, **CV3 Ivy / Jake ATS**, or **CV4 Executive Minimal**), and tap once to fit everything on 1 page.
4. **Save ready-to-send `.pdf` and editable `.docx` files 100% offline** — and optionally sync everything privately to **your own Gmail Google Drive** between your Android phone and Windows PC.

---

## Live Feature Walkthrough

<div align="center">

![H-CVFlow Demo Walkthrough](assets/github/h-cvflow-demo.gif)

</div>

---

## How It Works in 4 Simple Steps

| Step | What You Do | What H-CVFlow Handles For You |
| :--- | :--- | :--- |
| **1. Fill Your Master CV** | Open any card in **Editor** and type your info inside clean slip forms. | Automatically fixes date dashes (`-` to `–`) and web links (`https://`, `mailto:`). |
| **2. Pick a Role View** | Tap **Master**, **AI & ML**, **Formal Classic**, or create your own View. | Remembers which sections/items are hidden and in what order for each job type. |
| **3. Check Live A4 Preview** | Pick from 4 templates (**CV1–CV4**) via the blurred picker and tap `Std / Cmp / Rlx · 1p`. | Renders genuine A4 pages in Pure Dart offline and tells you the exact page count. |
| **4. Export & Sync** | Tap **Export** to save `.pdf` and/or `.docx`, or tap **Sign in with Google**. | Creates ATS-clean files offline and keeps an encrypted backup in your own Drive. |

---

## Download & Install (No Coding Needed)

Go to the [Latest Release Page](https://github.com/naimurhamim/H-CVFlow-CV-Updater-App/releases/latest) and pick your device:

### Android Phone / Tablet
1. Download **`H-CVFlow-v2.2.0-android-arm64-v8a.apk`** *(recommended for modern phones)* or **`H-CVFlow-v2.2.0-android-universal.apk`** *(works on every Android device)*.
2. Open the downloaded `.apk` file and tap **Install** (allow installs from your browser/files app if Android asks).
3. Open **H-CVFlow** — start with the built-in clean template or sign in with Google to restore your existing cloud CV.

### Windows PC (64-bit)
- **Easy Installer (Recommended):** Download and run **`H-CVFlow-v2.2.0-windows-x64-setup.exe`**, then launch **H-CVFlow** from your Start Menu or Desktop shortcut.
- **Portable Version (No Install):** Download **`H-CVFlow-v2.2.0-windows-x64-portable.zip`**, unzip anywhere, and double-click **`H-CVFlow.exe`**.

---

## Key Features

- **Pure Black & White Monochrome Studio:** Zero color clutter, zero emojis, Light and True OLED Dark modes, blurred dialog backdrops, and smooth horizontal slide transitions.
- **Single Source + Role Views:** Never maintain five messy copies of your resume again. Show/hide items and reorder sections per target job.
- **Four Complete Resume Templates:**
  - **CV1 (Modern ATS):** Crisp Sans-serif layout engineered for tech & software applications.
  - **CV2 (Classic Formal):** Traditional layout with optional Profile Photo and drawn/uploaded Signature.
  - **CV3 (Ivy / Jake ATS):** Harvard / Jake's Resume Serif style (`PT Serif` / `Times New Roman`) built for global tech, AI/ML & research roles.
  - **CV4 (Executive Minimal):** Corporate Serif style (`PT Serif` / `Georgia`) with clean left header, double rule & neutral section bands for MNC and finance roles.
- **100% Offline Pure Dart PDF & DOCX Engine:** Generates clean PDFs and real OOXML `.docx` files with clickable hyperlinks directly on your phone or PC — no Microsoft Word, Python, or internet needed.
- **Private Own-Gmail Google Drive Sync:** Uses Google's hidden `drive.appdata` folder inside your own Google Drive to sync your CV, Role Views, photo, signature, and passcode hash between Android and Windows.
- **Passcode Lock & Biometrics:** Optional 4-digit PIN (salted 10,000-iteration SHA-256 hash), 30-second lockout after 5 failed attempts, recovery question, and Fingerprint/Face unlock on Android.
- **Sign-Out Local Wipe:** Tapping **Sign Out & Wipe Local Data** erases local workspace files, temp backups, sync tokens, and local PIN cache so nothing stays behind on shared devices.
- **Silent App Updates & OTA Patches:** Background update check against GitHub Releases (with native Android in-app APK installer) plus Shorebird silent OTA patch support.

---

## Your Privacy & Data

**H-CVFlow has zero developer servers, zero analytics, and zero ads.**

- Everything you write lives **on your device**.
- If you turn on **Google Drive Sync**, your backup file is stored solely inside your **own Google Account's private `appDataFolder`**, which only your H-CVFlow app can access and nobody else (not even the developer) can see.
- Signing out wipes all local user data cleanly back to a blank starter template.
- Read the full [Privacy Policy](PRIVACY.md) and [Security Policy](SECURITY.md) for details.

---

## Build From Source (For Developers)

**Requirements:** Flutter `3.41+` (Dart `3.11+`), Android SDK 35 (for APK), Visual Studio 2022/2026 C++ Desktop Build Tools (for Windows).

```bash
# 1. Clone the repository
git clone https://github.com/naimurhamim/H-CVFlow-CV-Updater-App.git
cd H-CVFlow-CV-Updater-App

# 2. Install packages and run tests
flutter pub get
flutter analyze --no-pub
flutter test --no-pub

# 3. Build Android APKs
flutter build apk --release --split-per-abi --no-pub
flutter build apk --release --no-pub

# 4. Build Windows Desktop (.exe)
# Optional: copy oauth_local.example.json -> oauth_local.json with your GCP Desktop OAuth keys
# and pass: --dart-define-from-file=oauth_local.json
flutter build windows --release --no-pub
```

---

## Community, Policies & License

- **License:** [MIT License](LICENSE) — free to use, study, modify, and share.
- **Privacy Policy:** [PRIVACY.md](PRIVACY.md)
- **Security Policy:** [SECURITY.md](SECURITY.md)
- **Contributing Guide:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Code of Conduct:** [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
