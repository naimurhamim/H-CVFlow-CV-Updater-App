# Security Policy

## Supported Versions

| Version | Supported |
| :--- | :--- |
| `2.1.x` | Supported (active security & OTA fixes) |
| `< 2.1.0` | End of support — please upgrade to `2.1.0` or newer |

## Security Architecture

- **Zero Backend Storage:** H-CVFlow has no central server or third-party database. Synced data is sent directly over HTTPS between the user's device and Google Drive (`https://www.googleapis.com/auth/drive.appdata`).
- **Passcode & Recovery Storage:** 4-digit PINs and recovery answers are never stored or synced in plaintext; they use per-credential random 16-byte salts and 10,000-iteration SHA-256 hashing with constant-time comparison and a 30-second lockout after 5 wrong attempts.
- **Sign-Out Data Wipe:** Signing out clears the local workspace JSON file, temporary backup files, OAuth refresh tokens/session metadata, and local PIN/recovery preferences.
- **OAuth Secrets Hygiene:** Windows Desktop OAuth secrets are excluded from source control (`oauth_local.json` is gitignored) and injected via build-time defines (`--dart-define-from-file`).

## Reporting a Vulnerability

If you discover a security vulnerability, **please do not open a public GitHub issue**.

Instead, contact the maintainer privately with steps to reproduce:
- Email: `rashidn290@gmail.com` (subject: `[Security] H-CVFlow Vulnerability Report`)
- Website: `https://naimurrashid.dev`

You will receive a confirmation response as soon as possible and updates until a fix or patch release is published.
