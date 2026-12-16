# App Store metadata (draft)

Drafts for App Store Connect, English (U.S.). Each field sits in a fenced block so `scripts/store_lint.py`
can check its length against Apple's limits. Copy the text inside the block, not the fence.

Rules this copy follows (PLAN-GAME 6.4): "Apple Intelligence" appears only in the description and the review
notes, as a plain requirement, never in the name, subtitle, keywords or screenshots. Price: free, no purchases.

## Name (30)

```name
Alibi
```

Fallback if the name is taken when the app record is created (decision D5):

```name-fallback
Alibi: Pocket Mysteries
```

## Subtitle (30)

```subtitle
Question suspects. Catch lies.
```

## Promotional text (170)

Can be changed at any time without a new review.

```promo
Miniature mysteries in a dollhouse at night. Every suspect answers in their own words, live on your iPhone, and nothing you type is sent anywhere.
```

## Description (4000)

```description
It is late at the observatory gala, the lights are low in a dollhouse of tiny rooms, and someone is not telling the truth.

Alibi is a detective game played in a 3D diorama. Search the rooms for evidence, question the suspects in your own words, and catch them out by showing them the proof that breaks their story. When you know who did it, name the culprit and cite your evidence.

HOW IT PLAYS
- Search: tap through a miniature building, room by room, and collect what you find.
- Question: type any question. Each suspect answers in character, remembers what you asked, and guards their secrets.
- Present: show a suspect the evidence that contradicts them and watch the story change.
- Accuse: pin the statements that matter, then make your case. The verdict is decided by the case's rules, not by luck or by the model, so a fair solution always wins.

WHAT MAKES IT DIFFERENT
- Suspects are performed live by the on-device language model, so no two interrogations read alike.
- What is true is fixed by the case. The suspects can be evasive, but they cannot change the facts.
- Built for iPhone and for iPhone Duo: on the inner display the diorama and your case file sit side by side.

REQUIREMENTS
Alibi needs an iPhone that supports Apple Intelligence, with Apple Intelligence turned on and its language set to English. The suspects are played by the on-device model, so on an iPhone without it the game cannot start; it shows what to change in Settings and opens by itself once the model is ready.

PRIVACY
No account, no ads, no tracking, no network. Everything you type stays on your iPhone.
```

## Keywords (100)

Comma separated, no spaces after commas, no words already in the name or subtitle.

```keywords
detective,mystery,whodunit,clues,deduction,puzzle,diorama,offline,investigation,case,story,noir
```

## What's New (4000)

For 1.0, App Store Connect does not show What's New. For TestFlight builds, use this as "What to Test".

```whats-new
The first release of Alibi: a 3D detective game where suspects answer in their own words, on your iPhone.
```

```testflight-what-to-test
Play the first case from the briefing to the verdict. Try asking questions in your own words, present evidence that contradicts a suspect, and make an accusation. Tell us where you got stuck, any reply that felt out of character, and anything that looked wrong on your screen (please say which iPhone).
```

## URLs

| Field | URL | Notes |
|---|---|---|
| Support URL (required) | https://dylanvo20k.github.io/alibi/support.html | `docs/support.html`; needs GitHub Pages (decision D6) |
| Marketing URL (optional) | https://dylanvo20k.github.io/alibi/ | Leave empty until a landing page exists |
| Privacy Policy URL (required) | https://dylanvo20k.github.io/alibi/privacy.html | `docs/privacy.html` |

The Pages path follows the repository name. If the repository is not named `alibi`, change the path segment
here and in `docs/support.html`. Check that each URL returns 200 before submitting.

## Category

- Primary: **Games**, subcategory **Puzzle** (`LSApplicationCategoryType = public.app-category.puzzle-games`).
- Secondary: **Entertainment**.
- Subject to spike S1 (`docs/RELEASE.md`, "Spike S1"): if the on-device model is unavailable to an app
  classified as a game, change the Info.plist category to `public.app-category.entertainment` and make
  Entertainment the primary category.

## Other App Store Connect answers

| Question | Answer |
|---|---|
| Price | Free (tier 0), all territories where English is offered |
| In-app purchases | None |
| Content rights: third-party content | No |
| Made for Kids | No |
| Sign-in required | No (no accounts) |
| Copyright | 2026 <owner name or studio, as it should appear on the store> |
| Version | 1.0.0 (TestFlight builds 0.9.x) |
