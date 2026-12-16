# Privacy Policy — H-CVFlow

*Last updated: December 16, 2026*

## 1. Summary

**H-CVFlow does not collect, sell, rent, or transmit your personal CV data to any developer server or third-party analytics service.** Everything stays on your device and, only if you choose to sign in, inside your own personal Google Drive account.

## 2. Information Stored Locally

When you use H-CVFlow offline, your resume text, Role Views, optional profile photo, optional drawn signature, theme preference, and optional PIN lock settings (stored as salted SHA-256 hashes, never plain text) are saved exclusively in your device's private app storage folder.

## 3. Google Drive Sync (`drive.appdata` Scope)

If you tap **Sign in with Google**, H-CVFlow requests access solely to your basic Google profile (name/email for display) and the restricted **`https://www.googleapis.com/auth/drive.appdata`** scope:

- Your backup file (`cv_writer_workspace_v2.json`) is stored inside your own hidden **Google Drive App Data folder**, completely isolated from other files in your Drive and invisible to other apps.
- H-CVFlow **cannot** read, modify, or delete your personal Drive documents, photos, or folders.
- No developer or third party has access to your Google Drive tokens or CV backups.

## 4. Data Deletion & Sign-Out Wipe

- Inside the app, tapping **Sign Out & Wipe Local Data** permanently deletes local CV files, temp backups, sync metadata, and local PIN/recovery hashes from your device.
- You can revoke H-CVFlow's Google access at any time from your Google Account Security Permissions page and delete app data from Google Drive settings.

## 5. Offline PDF & DOCX Exports

Generated `.pdf` and `.docx` files are created completely offline on your device using Pure Dart code and saved only where you choose.

## 6. Contact

For privacy questions or requests, contact:
- Developer: MD Naimur Rashid (`https://naimurrashid.dev`)
- Email: `rashidn290@gmail.com`
