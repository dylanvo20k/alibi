# Alibi

A detective game for iPhone and iPhone Duo where every suspect is played by Apple's on-device language model ([Foundation Models](https://developer.apple.com/documentation/foundationmodels)). Question suspects, present evidence to break their stories, and name who took the Halley Lens.

- **The engine owns the truth.** Suspect sessions only ever receive what their character is currently willing to say, so they can't leak secrets or invent the solution. Lies break deterministically when the right evidence is presented.
- **Fully on-device.** No server, no account, works offline. Requires Apple Intelligence.
- **Built for iPhone Duo.** Adaptive layouts that respect the fold on the inner display and collapse cleanly on the outer display.

## Status

- Text MVP: complete (engine, live model layer, scripted fallback for tests, SwiftUI UI).
- In progress: 3D diorama redesign in RealityKit with procedurally drawn art. See [`docs/PLAN-3D.md`](docs/PLAN-3D.md).

## Build

Requirements: Xcode 27.1+, iOS 27.1+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
open Alibi.xcodeproj
```

Run checks (layering rules, build, tests on the iPhone Duo simulator):

```sh
scripts/check.sh
```

Debug builds accept `-AlibiForceScripted YES` to play with deterministic scripted suspects instead of the live model,
and `-AlibiGate <reason>` to preview the Apple Intelligence screen. Release builds ignore every `-Alibi*` argument
and require Apple Intelligence.

Signing: copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` (git-ignored) and set your team ID.
Releasing (archive, TestFlight, App Store): see [`docs/RELEASE.md`](docs/RELEASE.md).

## Docs

- [`docs/PLAN.md`](docs/PLAN.md): architecture and product decisions
- [`docs/PLAN-3D.md`](docs/PLAN-3D.md): 3D redesign plan
- [`docs/specs/`](docs/specs/): implementation specs per workstream
- [`docs/RELEASE.md`](docs/RELEASE.md) and [`docs/appstore/`](docs/appstore/): release guide and store copy
