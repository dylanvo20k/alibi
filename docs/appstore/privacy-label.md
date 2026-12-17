# App privacy ("nutrition label") answers

App Store Connect > App Privacy.

## Data collection

**Do you or your third-party partners collect data from this app?** No.

Result shown on the product page: **Data Not Collected**.

Why this is true:

- The app makes no network connection. `scripts/check.sh` fails the build if app code uses `URLSession`,
  `Network`, `WebKit` or similar APIs.
- What the player types is handled on the device by the system language model (Apple's Foundation Models
  framework). It is not sent to the developer or any third party, and Apple's definition of "collect" is
  transmitting data off the device in a way that lets the developer or partners access it.
- Saved progress and settings stay in the app's own storage on the device.
- No analytics, crash-reporting or advertising SDKs. No third-party code at all.
- Voice questions (opt-in, decision D10): speech is transcribed on the device; audio is not stored or sent.
  This does not change the answer. The microphone and speech-recognition usage strings must say so.

## Tracking

**Does this app track users?** No. `PrivacyInfo.xcprivacy` sets `NSPrivacyTracking` to false with no tracking
domains. No App Tracking Transparency prompt.

## Privacy manifest

`Alibi/Resources/PrivacyInfo.xcprivacy` declares no collected data types and one required-reason API:
`NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1` (the app's own settings). `scripts/check.sh`
fails if code starts using another required-reason API (file timestamps, system boot time, disk space,
active keyboards) without declaring it.

## Re-check before each release

If any of these change, the label must change first: an SDK is added, any network call is added, crash
reports are collected by the developer (Xcode Organizer's Apple-provided crash logs do not count), or saved
data moves to iCloud.
