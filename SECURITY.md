# Security

## Reporting a problem
Email Zahi Tech with the details and steps to reproduce. Please do not post security problems publicly. (Add the support address before release.)

## How Zahi Life protects data
- **On the phone.** All records live in an SQLite database encrypted with SQLite3 Multiple Ciphers. The key is random, created on first launch and kept in Android's secure storage (Keystore-backed). Document files are encrypted one by one with AES-256-GCM using a separate random key, also in secure storage.
- **App lock.** The PIN is stored only as a salted PBKDF2-SHA256 hash (120,000 rounds). After repeated wrong tries the app waits one minute before the next try. Biometric unlock uses the phone's own check. Locked notes and documents ask again before opening.
- **Backups.** A backup is one file encrypted with AES-256-GCM and a key derived from the person's password (PBKDF2-SHA256, 210,000 rounds, random salt). The password is never stored. Restoring checks the format, version, tables, columns and file paths before changing anything, keeps an encrypted safety copy of the current data, and needs typed confirmation.
- **Android backup** (`allowBackup`) is off, so Google cloud backup does not copy the database.
- **No secrets in the app.** The app holds no API keys for AI, payments or the backend. The only network calls are Google Play Billing, AdMob (test IDs, only after consent and only when switched on), and, if ever configured, the Zahi Tech backend over HTTPS.
- **Remote config** can only switch known on/off flags. It never sends code. Unknown keys and non-boolean values are ignored. The password vault is locked off and cannot be switched remotely.
- **Logging.** The app does not log passwords, PINs, keys, tokens, note text, money or health records, document contents, locations or voice transcripts.
- **Cryptography** comes from audited libraries (`cryptography`, `crypto`, SQLite3 Multiple Ciphers, Web Crypto in edge functions). Nothing is home-made.

## Admin panel and backend
- The panel uses only Supabase's public anon key. Every table has Row Level Security. Reads need a role permission; every write also needs a second factor (TOTP, `aal2`) in the current session.
- Roles: super admin, admin, support, content editor, finance viewer, analyst. Only super admins manage admins, and nobody can change their own role.
- Every change to flags, plans and announcements is written to an audit log by a database trigger.
- No table holds users' private records, so no admin can read them.
- Purchase tokens are stored only as SHA-256 hashes. Service-role and Play keys live in Supabase secrets.
- Edge functions check the caller's sign-in, validate input sizes and never log request bodies.
- The panel ships security headers for Cloudflare Pages (`public/_headers`): no framing, strict content security policy, no referrer.

## Known limits
- The Kotlin code and the APK have not been built or tested on a device yet.
- Speech-to-text uses the phone's recogniser. On many phones that is Google's speech service, which may process audio online unless offline speech packs are installed. The app shows what it heard before saving anything.
- The password vault feature is off until a dedicated security review is done.
