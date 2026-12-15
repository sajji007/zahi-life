# Device testing checklist

None of these have been done yet. Use at least two phones: one recent (Android 14/15) and one older or from a maker with strict battery rules (Xiaomi, Oppo, Vivo, Samsung). Note the phone model and Android version for each run.

## Install
- [ ] Debug APK from CI installs and opens; onboarding shows in English and Urdu.
- [ ] Urdu layout is right-to-left and text is readable at the largest text size.

## Reminders
- [ ] A reminder for 2 minutes ahead fires with the app open, in the background and fully closed.
- [ ] Done and Snooze buttons on the notification work; snooze fires again after 10 minutes.
- [ ] After restarting the phone, pending reminders still fire.
- [ ] With exact alarms off, the app explains the possible delay.
- [ ] Medicine reminder screen shows no ads.

## Location reminders
- [ ] Disclosure screen appears before the "Allow all the time" prompt.
- [ ] Arrive and leave reminders fire near a saved place with the app closed.
- [ ] Turning location off shows a clear message, nothing crashes.
- [ ] After restart, geofences are restored.

## Voice
- [ ] Urdu, Roman Urdu and English commands from the examples are understood.
- [ ] Money commands always show the preview; Undo works.
- [ ] With no internet, check whether the phone's recogniser still works (offline speech pack).

## Security and data
- [ ] PIN lock on open, wrong PIN wait, biometric unlock.
- [ ] Locked note and document ask again before opening.
- [ ] Backup to Google Drive, uninstall, reinstall, restore with password: all records and documents come back.
- [ ] Wrong backup password is refused, nothing changes.
- [ ] Erase all data clears everything.

## Purchases and ads (test mode)
- [ ] With the billing flag off, plans show "Purchases are not open yet".
- [ ] With a Play licence tester and test products, buy and restore work.
- [ ] Ads appear only after consent, only on the More screen, and show "Test Ad".

## Tools and camera
- [ ] QR scan reads a code; links are not opened automatically.
- [ ] Document photo from camera and gallery saves and opens.

## Accessibility
- [ ] TalkBack reads buttons on the home screen, reminders and money entry.
- [ ] Senior mode makes text and icons larger and simplifies home.

## Added in 0.2.0
- [ ] Uninstall the 0.1.0 test app first (different signing key), then install 0.2.0. Later test builds should install over it.
- [ ] Prayer times for your city match a trusted local timetable within 1–2 minutes; azaan alert fires for a chosen prayer.
- [ ] Qibla compass points the right way (compare with a known direction); figure-8 calibration helps.
- [ ] Tasbeeh counts, vibrates at the target, keeps its count after closing the app.
- [ ] Quran: switch `quran` on (needs backend) or test in a build with it on; Arabic marks render without boxes; last-read place is kept.
- [ ] Home screen widget can be placed; numbers update; mic and + buttons open the right screens.
- [ ] Bank SMS paste: try real messages from your bank and wallet (JazzCash, Easypaisa); OTP messages are skipped.
- [ ] Google Drive: connect (after the Google Cloud setup), back up now, restore on the same phone, automatic weekly backup after a week.
- [ ] Voice: "6250 ki shopping ki" and "doodh lena hai" do the right thing.
