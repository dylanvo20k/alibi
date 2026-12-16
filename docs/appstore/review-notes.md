# App Review notes

Paste the block below into App Store Connect > the version > App Review Information > Notes.
Sign-in required: **No**. Contact: the owner's name, phone and email.

```review-notes
REQUIREMENT: Alibi requires Apple Intelligence. Every suspect is performed live by the on-device language model through Apple's Foundation Models framework; there is no server and no account. Please review on an iPhone that supports Apple Intelligence (iPhone 15 Pro or later, or iPhone Duo) with Apple Intelligence turned on and the device and Siri language set to English. The model must have finished downloading (Settings > Apple Intelligence & Siri).

If the model is not available, the app shows one screen that names the exact reason (device not eligible, Apple Intelligence off, model still downloading, or language not supported), explains how to fix it, offers Open Settings where that helps, and continues into the game automatically as soon as the model becomes ready. This is intended: the game cannot be played without the model, and the App Store has no device capability for Apple Intelligence.

HOW TO TEST (about 10 minutes, case 1, "The Halley Lens"):
1. Tap the case, read the briefing, then start the investigation.
2. Tap rooms and objects in the diorama and take the evidence: the till log, the key cabinet log, the coat-check ticket and the board sale memo.
3. Tap Dr. Vance and type any question, for example "Where were you after the toast?". She answers in her own words.
4. Present the gift shop till log to Dr. Vance (her story breaks: the shop closed at 8:20), the key cabinet log to Theo Park, and the coat-check ticket to Marcus Bell. Pin each changed statement.
5. Open the accusation, choose Dr. Vance, and cite Vance's and Park's pinned statements and the sale memo.
6. The verdict and the reveal play. Solution: Dr. Vance borrowed the master key and hid the lens in the archive to stop the sale.

CONTENT SAFETY: Suspects only ever receive facts written by us for the case; the system guardrails stay at their default; a rule engine, not the model, decides what is true and whether an accusation is correct. A reply that fails a check is replaced by an authored line. Nothing the player types leaves the device.

No network connection, no accounts, no purchases, no ads, no tracking.
```

## Voice questions (if shipped in this version)

Add this paragraph if the opt-in voice feature (decision D10) is in the build:

```review-notes-voice
VOICE (optional): Voice questions are off by default. Turn them on in the app's Settings; only then does the app ask for microphone and speech recognition permission. Hold the microphone button in the question field, speak, and release. Speech is transcribed on the device and is not stored or sent.
```

## Demo video

Not needed for 1.0. If a review asks how to reach a screen, reply with the steps above; if a review cannot
get the model on their device, point to the requirement paragraph and offer a screen recording of a full
case on an eligible iPhone.
