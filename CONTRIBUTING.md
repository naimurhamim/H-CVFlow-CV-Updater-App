# Contributing to H-CVFlow

Thank you for helping improve H-CVFlow! Contributions of bug fixes, tests, accessibility improvements, and clean enhancements are very welcome.

## Before You Start

1. Check existing [Issues](https://github.com/naimurhamim/H-CVFlow-CV-Updater-App/issues) and Pull Requests to avoid duplicate work.
2. For large UI or feature changes, open a Feature Request issue first to discuss the design.

## Design & Code Standards

- **Strict Pure Black & White Monochrome:** Keep all app chrome strictly monochrome (Light and True OLED Dark). Exported CV documents keep standard ATS hyperlink blue for links only.
- **Zero Emojis in UI:** Use vector `Icons.*` rather than emojis anywhere in labels, buttons, dialogs, or toasts.
- **Small, Focused Functions:** Keep widgets and services readable, single-purpose, and cleanly documented.
- **Zero Secrets or Personal Data:** Never commit real keys, `oauth_local.json`, `google-services.json`, `data/`, or personal CV files.

## Submitting a Pull Request

```bash
# 1. Fork the repository and create your branch
git checkout -b fix/your-short-topic

# 2. Run static analysis and all tests
flutter pub get
flutter analyze --no-pub
flutter test --no-pub

# 3. Commit with a clear message and open a Pull Request
```

All pull requests must pass `flutter analyze --no-pub` (0 issues) and `flutter test --no-pub` cleanly.
