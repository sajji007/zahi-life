# Changelog

## 0.5.0 — 2026-12-23 (test build, not released)
New
- My day on the home screen: today's medicines, reminders, tasks, bills, deliveries and habits in one list, each finished with one tap, with a progress bar.
- Daily household: milk, bread, water and other deliveries (came / did not come, monthly account, payment written to Money); house staff (days off, half days, salary, advances); electricity, gas and water meters (units since the last bill, speed, warning before a limit); what to cook today with a week plan and its shopping list.
- Morning and evening messages: the plan of the day and a one-minute check at night. Off until turned on.
- Quick add moved to the top of the home screen.
- A task with a time gives a notification; "Done" on it finishes the task.
- One new admin switch: daily.

Fixed
- Saving a new document waited forever and never saved.
- With the keyboard open, the microphone button sat on top of Save in forms, so pressing Save opened the microphone.
- Messages such as "enter an amount" were hidden behind the open form, so Save looked dead.
- The microphone buttons on other screens worked only the first time.
- Listening could stay stuck when nothing was heard or there was no internet; the reason is now shown.
- Reminders made by voice never asked for notification permission, so nothing arrived.
- A task saved without a date vanished from the planner; a task for "today" without a time was shown as late.
- The first "+" in Location reminders opened a form that could not be saved without a place; it now asks for the place.
- Dialogs for savings, instalments and weight closed without a word when the number was wrong.
- Numbers typed on an Urdu keyboard (۱۲۳) were not accepted.
- Long names in drop-down lists were drawn outside the form.

Build
- Tests now fill and save every main form, and an emulator walks through the first start, the daily messages and the milk record.

## 0.4.0 — 2026-12-22 (test build, not released)
New
- Medical records: reports, prescriptions, vaccines, visits and treatments for you and your family, with photos locked in Documents, a next-date reminder, and an emergency card (blood group, allergies, who to call).
- Prayer record: five prayers a day (on time, jamaat, late, missed, excused), full days in a row, qaza count, fasts, sehri and iftar times. Also on the home screen card.
- 22 duas from the Quran. The Arabic is read as whole ayat from the bundled Tanzil text; the simple meaning is in English and Urdu.
- Shopping: "Find online" (Daraz, Google Shopping, or your own shop links); amounts are read before or after the name ("cheeni 2 kilo", "aadha kilo gosht"), and several items can be typed with commas.
- Week in review: money, tasks, reminders, habits, prayers, water, sleep and steps of a week, compared with the week before.
- Voice: choose the language the microphone listens for; many more Urdu and Hindi-script words are understood.
- Money: each account shows its balance, a subscription can be deleted, and a polite reminder can be sent for udhaar.
- Search also finds bills, habits, documents, doctors and medical records.
- Four new admin switches: prayerLog, duas, shopLinks, weekReview. medicalRecords is now on by default.

Fixed
- After restoring a backup, doctors, prayer settings and other in-memory data kept the old values and could overwrite the restored data.
- The first voice command after opening the app did not use the chosen language.
- Editing a reminder's text left the old text in the waiting notification.
- "Next prayer" and "today" on the home screen went stale when the app stayed open.
- Leaving the Tasbeeh screen threw an error.
- Charts in Urdu had their day labels in the opposite order to the bars; days above 9 were cut to one digit; the 7-day chart in English said "Dec" under every bar.
- Money categories and some titles were still English in Urdu.
- Labels and buttons that did not fit on small screens or with large text.
- Prayer alerts are planned for 14 days instead of 7.

Build
- The test APK is now a release-mode build: smaller and faster. It is signed with the same test key.
- Tests open every screen in English, Urdu and senior mode and fail if anything does not fit.

## 0.3.0 — 2026-12-19 (test build, not released)
- New 3D look on every screen: gradient top bars with rounded corners, raised cards that fade in, softer fields, buttons, dialogs and sheets, smooth page changes, and a new 3D app icon (adaptive on Android 8+).
- Urdu PDF reports with the Noto Naskh Arabic font, laid out right to left.
- Automatic step counting from the phone's step sensor, read about every 30 minutes after the user turns it on; typed entries are never replaced.
- App-made texts such as "Every 3 days" and vehicle or document reminder titles now follow the app language.
- Import money data from Hysab Kytab exports, bank statements, CSV or Excel (.xlsx), with a preview and no duplicates on a second import.
- Admin roll-out share (for example 30% of phones) is applied per install.
- Account sign-in by email code, cloud copy (locked backup in your account) and family sharing (shared shopping and expense lists, locked with a family key). All three are switched off until the backend is online.
- Backend: migration 3 adds the switches, roll-out in app_config, and tables with access rules for cloud copies and families; 17 new database checks.

## 0.2.0 — 2026-12-15 (test build, not released)
- Voice and typed commands: "6250 ki shopping" style money sentences now work; amount-only sentences are offered as an expense to confirm.
- Colourful look with soft 3D cards, tiles and a gradient home header.
- Prayer & Islam: prayer times (own calculation, Karachi/Hanafi default, 24 Pakistan cities or GPS once), azaan alerts per prayer, qibla compass, tasbeeh counter, Hijri date with ±2 day adjustment.
- Quran reader (Arabic, Tanzil Uthmani text unchanged, with attribution). Off until switched on from the admin panel.
- Health & doctors: doctors list with call button, appointments with reminders, emergency numbers. No diagnosis.
- Shopping: items grouped by category automatically, estimated prices from what you paid last time, "often bought" chips, price asked when an item is ticked.
- Money: add expenses by pasting bank or wallet SMS (OTP and promo messages are ignored, duplicates refused).
- Home screen widget: today's spending, open tasks, next prayer, and buttons for voice and new expense.
- Google Drive backup to the user's own Drive: by button, daily or weekly; password-locked; newest 5 kept; restore from Drive.
- Admin panel: switches for every new feature; the app reads switches and admin messages from the backend when one is configured, and shows messages on the home screen.
- Test builds are signed with a fixed key in the repository so new test APKs install over old ones. The first time, the old test app (signed with a random key) must be uninstalled.

## 0.1.0 — 2026-12-15 (not released)
- First build of Zahi Life: offline-first Flutter app with money, tasks, notes and diary, shopping, reminders, location reminders, wellness, habits and goals, family/home/vehicles, document locker, tools, reports, search, backup and restore.
- Voice commands in English, Urdu and Roman Urdu with an editable preview and undo.
- Encrypted database and document files; PIN and biometric app lock.
- Full Urdu translation of every screen string.
- Plans and ads in test mode only (Google test IDs, Play test products, both off by default).
- Admin panel (React) with roles, second-factor sign-in, feature flags, plans, announcements and audit log.
- Supabase migration with Row Level Security, purchase-check and AI-proxy edge functions (not deployed).
- CI workflow that builds a debug APK and runs all tests. First green build on GitHub after fixing a Kotlin typo, raising compileSdk to 37 and freeing runner disk space.
