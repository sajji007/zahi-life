# Android permissions and why each one is needed

Every permission is requested at runtime only when the person first uses the feature that needs it.

| Permission | Feature | When it is asked |
| --- | --- | --- |
| `INTERNET` | Google Play Billing, AdMob (only if switched on), optional backend | Not a runtime permission |
| `POST_NOTIFICATIONS` | Reminders, bills, medicine times | First time a reminder is saved |
| `SCHEDULE_EXACT_ALARM` | Reminders at the exact minute (medicine, bills) | From Settings → Reminders and battery; the app works without it, with possible delays |
| `RECEIVE_BOOT_COMPLETED` | Restores reminders and geofences after a restart | Not a runtime permission |
| `VIBRATE` | Reminder alerts | Not a runtime permission |
| `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` | Saving a place, location reminders | When saving a place with "Use where I am now" |
| `ACCESS_BACKGROUND_LOCATION` | Location reminders while the app is closed | Only after the in-app disclosure (below) is accepted |
| `ACTIVITY_RECOGNITION` | Step counter (planned; steps are entered by hand today) | Not asked yet |
| `RECORD_AUDIO` | Voice commands | First tap on the microphone |
| `CAMERA` | QR scan, document photos | First scan or photo |
| `USE_BIOMETRIC` | Fingerprint/face unlock | When biometric unlock is turned on |

`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` is deliberately **not** declared. The app only opens the battery settings screen for the person to decide.

## Background location declaration (Play Console)
**Feature:** Location reminders ("remind me to buy milk when I reach the market").

**Why background access is needed:** The reminder must fire when the person arrives at or leaves a saved place, which usually happens while the app is closed.

**Prominent disclosure text shown in the app before the system prompt:**
> Zahi Life collects location data to enable location reminders, such as "remind me to buy milk when I reach the market", even when the app is closed or not in use.
>
> Your phone checks only whether you entered or left the places you saved. Zahi Life does not keep a history of where you go, does not upload your location and does not share it with anyone or use it for ads.

**Video for review:** record: open Location reminders → save a place → accept the disclosure → choose "Allow all the time" → create a reminder → leave and arrive → notification appears.

If the declaration is refused, release with the `geofencing` flag off; the rest of the app works without location.
