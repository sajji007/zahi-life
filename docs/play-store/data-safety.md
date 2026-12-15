# Data safety form — suggested answers

Check these against the final build before submitting.

**Does the app collect or share user data?** With the default settings (ads off, online help off, no backend), no user data leaves the device except what Google Play Billing handles itself.

If ads are switched on (AdMob):
- Device or other IDs (advertising ID) — collected by the AdMob SDK, shared with Google for advertising, optional (consent).
- App interactions / diagnostics as described in Google's AdMob data disclosure.

If online help for voice commands is switched on:
- Other user-generated content: the text of one command, sent for processing only, not stored, encrypted in transit, optional.

If server purchase checks are switched on:
- Purchase history: plan status and a hashed token, for app functionality, encrypted in transit.

**Not collected:** location (processed on device only), financial info, health info, files and docs, photos, audio, contacts, messages, calendar.

**Security practices:** data encrypted in transit (HTTPS); data can be deleted by the user (Settings → Erase all data, or uninstall).
