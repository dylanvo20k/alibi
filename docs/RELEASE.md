# Releasing Alibi

A step-by-step guide from a free Personal Team to an App Store submission. Store copy lives in
`docs/appstore/`; the plan behind these choices is PLAN-GAME section 6 and the product owner decisions at its end.

What is already done in the repo:

| Piece | Where |
|---|---|
| Version and signing settings | `Config/Shared.xcconfig`, git-ignored `Config/Local.xcconfig` (template: `Config/Local.xcconfig.example`) |
| Release build settings (whole-module, dead-code stripping, dSYMs, validation, no testability) | `project.yml` |
| Export compliance (`ITSAppUsesNonExemptEncryption = NO`) and category (Games > Puzzle) | `project.yml` |
| Archive and export | `scripts/release.sh`, `Config/ExportOptions.plist` |
| Privacy manifest | `Alibi/Resources/PrivacyInfo.xcprivacy` (checked by `scripts/check.sh`) |
| No networking, required-reason API declarations | `scripts/check.sh` |
| App icon (default, dark, tinted) | `scripts/make_icon.swift` writes `Alibi/Resources/Assets.xcassets/AppIcon.appiconset` |
| Apple Intelligence gate | `Alibi/UI/Shared/RequiresIntelligenceView.swift` |
| Store copy, age rating, privacy label, review notes | `docs/appstore/`, length-checked by `scripts/store_lint.py` |
| Privacy policy and support pages | `docs/privacy.html`, `docs/support.html` |
| Screenshots | `scripts/appstore-shots.sh` |

## 1. Enrol in the Apple Developer Program

A free Personal Team can run the app on your own iPhone for 7 days at a time, but it cannot use TestFlight or
App Store Connect.

1. Go to https://developer.apple.com/programs/enroll/ and sign in with the Apple Account you want to own the app.
   Two-factor authentication must be on.
2. Enrol as an individual (your legal name is shown as the seller) or as an organisation (needs a D-U-N-S number
   and takes longer). The fee is 99 USD a year.
3. When the enrolment is approved, open https://developer.apple.com/account, Membership details, and copy the
   **Team ID** (ten letters and digits).
4. Sign the latest agreements in App Store Connect > Business. A free app needs only the Free Apps agreement,
   which is accepted with the program licence; no banking or tax forms are needed for a free app.

## 2. Set the team on this Mac

```sh
cp Config/Local.xcconfig.example Config/Local.xcconfig
# edit Config/Local.xcconfig: DEVELOPMENT_TEAM = <your Team ID>
xcodegen generate
```

`Config/Local.xcconfig` is git-ignored, so the team ID never reaches the public repository. Every target and
configuration reads it through `Config/Shared.xcconfig`. Also add the Apple Account in Xcode > Settings >
Accounts so automatic signing can create certificates and profiles.

While you only have the free team, the bundle identifier `com.dylanvo20k.alibi` is fine for running on your
own iPhone. If Xcode says the identifier is unavailable, set `ALIBI_BUNDLE_IDENTIFIER` in `Local.xcconfig`
to something unique for local runs, and remove it again before archiving for the store.

## 3. Create the app record in App Store Connect

1. https://appstoreconnect.apple.com > Apps > + > New App.
2. Platform iOS; Name **Alibi** (if it is taken: **Alibi: Pocket Mysteries**, decision D5); primary language
   English (U.S.); bundle ID `com.dylanvo20k.alibi` (register it first under Certificates, Identifiers &
   Profiles > Identifiers if it is not offered; automatic signing also registers it on the first archive);
   SKU `alibi-ios`; User Access: full.
3. App Information: subtitle, category (Games > Puzzle, secondary Entertainment, see spike S1 below), content
   rights (no third-party content), age rating (answers in `docs/appstore/age-rating.md`).
4. Pricing and Availability: Free, all territories you want. No in-app purchases.
5. App Privacy: privacy policy URL, and the answers in `docs/appstore/privacy-label.md` (Data Not Collected).
6. Before submission, enable GitHub Pages so the support and privacy URLs work (decision D6): the repository's
   Settings > Pages > Deploy from a branch > `main` (or the default branch) > `/docs`. Check that
   https://dylanvo20k.github.io/alibi/privacy.html and https://dylanvo20k.github.io/alibi/support.html return
   the pages.

## 4. Spike S1: Foundation Models in a game-category app

A developer reported on the Apple developer forums that the on-device model stopped working once their app was
classified as a game (OS 26, unconfirmed by Apple). Alibi sets `LSApplicationCategoryType` to
`public.app-category.puzzle-games`. This cannot be tested on the simulator; it needs an iPhone that supports
Apple Intelligence.

1. Run the app from Xcode on your iPhone (the free team is enough) with the category set as committed.
2. Start case 1 and ask a suspect a question. A live, varied reply means S1 passes.
3. If the gate appears with Apple Intelligence on and the model downloaded, or replies fail: add
   `INFOPLIST_KEY_LSSupportsGameMode: NO` in `project.yml` and retry.
4. If that still fails: set `INFOPLIST_KEY_LSApplicationCategoryType: public.app-category.entertainment`,
   and list the app under Entertainment with Games as the secondary category.
5. Record the result (device, iOS version, date, outcome) in this section before fixing any store metadata.
   Repeat the check on the first TestFlight build, because the App Store category is set in App Store Connect,
   not only in the Info.plist.

## 5. Archive and export

```sh
scripts/release.sh --dry-run          # any time: unsigned Release archive, proves the configuration compiles
scripts/release.sh --version 0.9.0    # TestFlight builds: 0.9.x
scripts/release.sh --version 1.0.0    # the build you submit
```

What `release.sh` does:

1. Refuses a dirty working tree, a missing team, or a build number that is not above the last tagged upload.
2. Sets the build number to `git rev-list --count HEAD` (so it only rises; make a commit between uploads) and
   the marketing version from `--version` (default: `MARKETING_VERSION` in `Config/Shared.xcconfig`; bump it
   there when you release).
3. Runs `scripts/check.sh` (layering, privacy and networking greps, build, tests). Skip with `--skip-check`.
   With no simulator given, `check.sh` creates a private iPhone Duo simulator for the run and deletes it when
   it exits, pass or fail; it never picks a simulator by a default name. To use one of your own, pass
   `--simulator-id <udid>` (or `--simulator <name>`, which must match exactly one simulator) to `check.sh`, or
   set `ALIBI_SIMULATOR_ID` (or `ALIBI_SIMULATOR`) before running `release.sh`.
4. `xcodebuild archive` in Release for `generic/platform=iOS` into `build/release/Alibi.xcarchive`.
5. Verifies the archive: version and build, export compliance, category, the privacy manifest and the icon are
   in the bundle, and the debug-only autoplay is not linked in.
6. Exports `build/release/export/Alibi.ipa` with `Config/ExportOptions.plist` (method `app-store-connect`,
   automatic signing, your team ID added at run time).
7. Tags the commit `v<version>-b<build>`. Push the tag with `git push origin <tag>`.

## 6. Upload

Either:

- **Xcode Organizer**: Window > Organizer > Archives. If the archive is not listed, open
  `build/release/Alibi.xcarchive` in Finder (double-click adds it). Select it > Distribute App >
  App Store Connect > Upload. Xcode validates and uploads, including dSYMs.
- **Transporter** (Mac App Store, free): sign in, drag `build/release/export/Alibi.ipa` in, Deliver.

The build appears in App Store Connect > TestFlight after processing (usually 5 to 30 minutes). Export
compliance is already answered by `ITSAppUsesNonExemptEncryption = NO`, so it does not ask.

## 7. TestFlight

**Internal testing** (up to 100 people on your App Store Connect team, no review):

1. TestFlight > Internal Testing > + to create a group, for example "Core".
2. Add testers (they need App Store Connect access; Users and Access > + with the Developer or Marketing role).
3. Add the build to the group. Testers install the TestFlight app and accept the invite.
4. Fill in "What to Test" from `docs/appstore/metadata.md` (`testflight-what-to-test`).

**External testing** (up to 10,000 people by email or public link, needs Beta App Review):

1. TestFlight > External Testing > + to create a group, for example "Friends".
2. Test Information: beta description, feedback email, marketing and privacy URLs, and the review notes from
   `docs/appstore/review-notes.md` (the Apple Intelligence requirement matters here too).
3. Add the build; the first build of each version goes to Beta App Review (usually within a day).
4. Add testers by email or enable a public link. Tell testers they need an iPhone with Apple Intelligence.

TestFlight builds expire after 90 days.

## 8. Screenshots

Apple's current requirements (App Store Connect Help, "Screenshot specifications", checked 2026-12-16):

| Display | Example devices | Portrait (px) | Landscape (px) | Status |
|---|---|---|---|---|
| iPhone 6.9" Dynamic Island (large) | iPhone 16 Pro Max, 17 Pro Max, 18 Pro Max, Air, 16 Plus | **1320 x 2868**, 1290 x 2796, 1260 x 2736 | 2868 x 1320, 2796 x 1290, 2736 x 1260 | Provide (otherwise the older Face ID large size 1284 x 2778 is required) |
| iPhone 6.3" Dynamic Island (medium) | iPhone 14 Pro to 18 Pro, 15, 16, 17 | **1206 x 2622**, 1179 x 2556 | 2622 x 1206, 2556 x 1179 | **Required** |
| iPhone Duo, outer display | iPhone Duo | **1398 x 2034** | 2034 x 1398 | Required from April 2027 for apps built with the iOS 27.1 SDK or later; earns the "made for iPhone Duo" badge |
| iPhone Duo, inner display | iPhone Duo | **2007 x 2853** | 2853 x 2007 | Same as outer |

Rules: 1 to 10 screenshots per size; PNG or JPEG; no alpha channel; they must show the real app (guideline
2.3), so no mock-ups and no text the game cannot produce. Smaller sizes are scaled down from the largest you
supply. No app preview video in 1.0.

Capture them with:

```sh
scripts/appstore-shots.sh                      # all four sets, portrait
scripts/appstore-shots.sh --sets iphone-6.9 --landscape
```

The script creates its own simulators (iPhone 16 Pro Max for 6.9", iPhone 17 Pro for 6.3", iPhone Duo for both
Duo displays) under names unique to the run, so two runs at once never share one, sets the status bar to 9:41 with full bars, launches a Debug build with scripted suspects and
`-AlibiAutoplay <step>` for each frame (title, overview, examine, question, a broken alibi, notebook, line-up,
verdict), checks every image's size and alpha with `sips`, writes `build/appstore-shots/en-US/<set>/NN-<frame>.png`
and deletes its simulators when it exits, also after a failure (one booted at a time). It needs no UI test target. simctl writes PNGs with an
alpha channel, so the script flattens each one (through a maximum-quality JPEG) before checking it.
The Duo's inner display cannot be unfolded from the command line, and captures black while the simulator is
folded. For the duo-inner set: run `scripts/appstore-shots.sh --sets duo-outer,duo-inner --keep`; when it
reports the inner display is blank it prints the kept simulator's UDID. Open Simulator.app, unfold that iPhone
Duo in its window, and run `scripts/appstore-shots.sh --no-build --sets duo-inner --simulator-id <udid>` (it
takes the kept simulator back and deletes it at the end; it refuses a simulator it did not create).
`--landscape` adds a landscape set through the Debug-only `-AlibiOrientation` argument; screens that only allow
portrait (the verdict, at the time of writing) stay portrait and are reported as the wrong size. Portrait is
what the store needs. Pick the best 5 to 8 per set and upload them in App
Store Connect > the version > Previews and Screenshots.

## 9. Submission checklist

Before you press Submit for Review:

- [ ] Spike S1 passed on a real iPhone (section 4), and the category matches the result.
- [ ] `scripts/check.sh` green; `scripts/store_lint.py` green; `scripts/release.sh --version 1.0.0` produced and
      uploaded the build; the tag is pushed.
- [ ] Played case 1 start to finish on an Apple Intelligence iPhone from the TestFlight build.
- [ ] Every case walked with live suspects on the iPhone Duo and the consoles read:
      `scripts/device-walk.sh --device <udid>` (Debug build, in-memory saves, no screenshots; see
      `docs/specs/DEV.md` 4.1). Put the Release build back on the phone afterwards.
- [ ] Gate checked on that iPhone: turn Apple Intelligence off, open Alibi, see the gate, tap Open Settings, turn
      it back on, return: the game continues by itself.
- [ ] App icon viewed on the home screen in default, dark and tinted modes.
- [ ] GitHub Pages enabled; the support and privacy URLs load.
- [ ] Metadata pasted from `docs/appstore/metadata.md`; keywords, subtitle and promo within limits.
- [ ] Screenshots uploaded for 6.9", 6.3", Duo outer and Duo inner.
- [ ] Age rating answered from `docs/appstore/age-rating.md`.
- [ ] App Privacy: Data Not Collected, privacy policy URL set.
- [ ] If voice questions ship: the microphone and speech-recognition usage strings are present, permission is
      asked only after the player turns the feature on, and the voice paragraph is in the review notes.
- [ ] App Review Information: no sign-in; contact details; notes from `docs/appstore/review-notes.md`.
- [ ] Version release: "Manually release this version" for the first release, so you choose the day.
- [ ] Price: Free. Availability: your chosen territories.

After approval, release from App Store Connect and keep an eye on Xcode Organizer > Crashes and Feedback.
