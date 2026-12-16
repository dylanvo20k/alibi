# Alibi — Feature ideas

Status: draft v1, 2026-12-16. Audience: product owner, authors of `docs/PLAN-GAME.md`, and the implementing swarm.
Extends `docs/PLAN.md` and `docs/PLAN-3D.md`. Nothing here weakens the rule in PLAN section 1: **the engine owns the truth, the model only performs it.** Every idea below states how it keeps that rule.

Contents:

1. What the SDK allows (and what it does not)
2. The long list: 29 ideas
3. The top 10, ranked, with build detail
4. Shared infrastructure the top 10 need
5. v1.0 and v1.1

---

## 1. What the SDK allows

How these facts were established: read in the `.swiftinterface` files and headers of the installed `iPhoneOS27.3.sdk` on 2026-12-16. **Nothing in this document was compiled or run.** Rows marked "project" come from the spikes recorded in `docs/specs/B-live-ai.md` and `docs/PLAN-3D.md`, not from my own reading.

### 1.1 Confirmed present

| Area | Symbols | Source |
|---|---|---|
| Guided generation | `@Generable`, `@Guide`, `GenerationGuide.anyOf([String])`, `.constant`, `.pattern(Regex)`, `.range`, `.count`, `.maximumCount`; `DynamicGenerationSchema` for schemas built at runtime; `PartiallyGenerated` for streaming structured output | FoundationModels |
| A tagging-tuned model | `SystemLanguageModel(useCase: .contentTagging)` next to `.general` | FoundationModels |
| Session profiles | `LanguageModelSession(profile:history:)`, `DynamicProfile` with `.model(_:)`, `.temperature`, `.historyTransform`, `.onResponse`, `.onPrompt`; `@SessionProperty` | FoundationModels |
| Token accounting | `model.contextSize`, `model.tokenCount(for:)`, `Response.usage` with `cachedTokenCount` and `reasoningTokenCount` | FoundationModels |
| Image input | `Attachment(_ cgImage:)`, `Transcript.ImageAttachment`, `LanguageModelCapabilities.Capability.vision`, `supportsDataAttachmentType(_:)` | FoundationModels |
| Cloud model | `PrivateCloudComputeLanguageModel()` with `availability`, `quotaUsage`, and errors `.networkFailure`, `.quotaLimitReached`, `.serviceUnavailable` | FoundationModels |
| Hinge | `View.onHingeChange(isEnabled:_:)`, `DeviceHingeContext.hinge: DeviceHinge?`, `DeviceHinge.status` (`.closed`, `.partiallyOpen`, `.fullyOpen`), `DeviceHinge.angle: Angle`. UIKit: `UIHingeInteraction`, `UIHinge.angle` in radians. All 27.1 | SwiftUICore, UIKit |
| Fold layout | `ArrangementView`, `.arrangementViewStyle`, `GeometryProxy.reservedRegions(kind:options:layoutDirectionBehavior:)`, `ReservedRegion.isActive` | SwiftUICore |
| Speech in | `SpeechAnalyzer(inputSequence:modules:options:analysisContext:)`, `SpeechTranscriber` with presets such as `.progressiveTranscription`, `ReportingOption.volatileResults`, `AnalyzerInput`, `AssetInventory.assetInstallationRequest(supporting:)`, `SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)`, `AnalysisContext` | Speech |
| Speech out | `AVSpeechSynthesizer`, `AVSpeechUtterance.pitchMultiplier` (0.5 to 2), `rate`, `write(_:toBufferCallback:toMarkerCallback:)`, delegate `willSpeakRangeOfSpeechString`, `usesApplicationAudioSession`, `prefersAssistiveTechnologySettings`, `requestPersonalVoiceAuthorization`, voice trait `isPersonalVoice`, quality `premium` | AVFAudio |
| Scene audio and accessibility | `SpatialAudioComponent`, `AmbientAudioComponent`, `ReverbComponent`, `Entity.playAudio(configuration:_:)` with a render handler (`AudioGeneratorController`), `AccessibilityComponent` (`isAccessibilityElement`, `systemActions`, `customActions`), `OpacityComponent` | RealityFoundation |
| Haptics | `CHHapticEngine`, pattern players | CoreHaptics |
| Live Activities | `Activity.request(attributes:content:pushType:style:...)`, `update`, `end`; `ActivityConfiguration`, `DynamicIsland` | ActivityKit, WidgetKit |
| Widgets | `AppIntentConfiguration`, `ControlWidgetButton`, accessory families, `reloadTimelines(ofKind:)` | WidgetKit |
| Siri and Shortcuts | `AppIntent`, `AppEntity`, `AppShortcutsProvider` | AppIntents |
| SharePlay | `GroupActivity`, `GroupSession`, `GroupSessionMessenger`, `GroupSessionJournal` | GroupActivities |
| Game Center | Headers for `GKLeaderboard`, `GKAchievement`, `GKAccessPoint`, `GKChallengeDefinition`, `GKGameActivity` | GameKit |
| Drawing | `PencilKit.framework` and `PaperKit.framework` are in the SDK (not read in detail) | — |

### 1.2 Flags: things an idea must not assume

| # | Finding | Effect on the ideas |
|---|---|---|
| F1 | **Adapters are gone.** `SystemLanguageModel.Adapter` and `init(adapter:guardrails:)` are marked `obsoleted: 27.0`. | No per-suspect fine-tuned voices. Persona comes from instructions only. Any "adapter" idea is dropped. |
| F2 | The simulator model reports `.toolCalling` yes and `.reasoning` no (project). `.vision` was not checked on the real model. | Nothing depends on reasoning. Idea 12 (photo evidence) is gated on a `capabilities.contains(.vision)` check that nobody has run yet. |
| F3 | `ToolCallingMode.required` loops forever and `.allowed` never called the tool in 15 turns (project). | No idea relies on the model choosing to call a tool. The engine retrieves first, as today. |
| F4 | The app runs one generation at a time. `LanguageModelSession.Error.concurrentRequests` is per session; running two sessions in parallel is untested. | Every design below assumes a serial queue (section 4.1). Parallelism is a later optimisation. |
| F5 | The hinge API gives status and angle only. I found no posture value (tent, laptop, which half is flat). The header says update rate and granularity "are system policy". | Designs use angle bands with hysteresis, never fine angles. "Table" pose is inferred from `ArrangementView` stacking the halves (PLAN-3D 4.1), not from a sensor. |
| F6 | I found no API that draws on the outer and inner displays at the same time. I searched the hinge and arrangement symbols only, so this is "not found", not "proven absent". | "Notebook peek" means the compact layout the app already gets on the outer display. No idea needs two live displays. |
| F7 | A book-style fold hides the inner display in a true tent (inverted V). | "Tent mode" becomes **table mode**: one half flat, one upright. Two-player play uses the device **flat**, with one half rotated 180 degrees. |
| F8 | At what angle the system moves the app from the inner to the outer display is unknown, and the simulator cannot show it (PLAN risk table). | Every hinge gesture has an on-screen control that does the same thing. Hinge features need a hardware pass before release. |
| F9 | PLAN-3D found no SwiftUI attachment API for RealityKit on iOS. Whether VoiceOver reads `AccessibilityComponent` inside an iOS `RealityView` is untested. | Idea 7 keeps a SwiftUI accessibility layer as the guaranteed path. |
| F10 | Foundation Models inside a background App Intent, a `BGTask` or a widget extension is untested. | Ideas 9, 22 and 23 generate in the foreground app and hand results to extensions through an app group. |
| F11 | `@AppIntent(traits)` / `ToolIntent` and `AppEntityTraits.generable` are 27.3. The deployment target is 27.1. | Not used. |
| F12 | `PrivateCloudComputeLanguageModel` needs a network and has a quota. | Opt-in extras only (idea 26). The game never needs it. |
| F13 | I confirmed `AnalysisContext` exists but did not confirm the member that carries contextual strings. | Idea 6 treats biasing the recogniser toward case names as a bonus. |
| F14 | Capturing a `RealityView` frame as an image (for a newspaper photo) was not checked. | Idea 5 draws its picture in Core Graphics from the palette. |

---

## 2. The long list

Cost: S is up to 3 agent-days, M is about a week, L is two weeks or more. "Top" gives the rank in section 3.

### Foundation Models

| # | Idea | One line | Cost | Top |
|---|---|---|---|---|
| 1 | **Listen at the Door** | Leave two suspects alone and overhear them. The engine scripts who says which fact; the model writes the whispering. | M | 2 |
| 2 | **Pressure and Rapport** | The game reads how you speak (warm, firm, hostile) and each suspect reacts by temperament. Carries across cases. | M | 4 |
| 3 | **Summation, Confession, Front Page** | The culprit confesses in their own voice, then tomorrow's newspaper is written about your verdict. | S–M | 5 |
| 4 | **Thinking It Over** | The detective's inner monologue: a noir recap of your notebook that doubles as a tiered hint system. | S | 8 |
| 5 | **The Morning Edition** | One new mini-case a day. The engine generates the logic and proves it solvable; the model only names and dresses it. | L | 9 |
| 6 | **Voice Interrogation** | Hold to talk; each suspect answers aloud in a cast voice, from their room. | M | 6 |
| 8 | **Ask the Object** | Question a piece of evidence in free text ("what time is the last entry?"). A "lab" session answers only from authored close-look details, some of which yield new proof. | M | — |
| 9 | **The Signed Statement** | End an interview by having the suspect sign a written statement. The engine lists the claims; the model writes the prose. One notebook entry replaces five pins. | S | — |
| 10 | **Press That** | Tap a sentence in a reply to press on it. The engine re-serves that topic at a deeper authored level of detail. | S | — |
| 11 | **Face to Face** | Bring suspect A to suspect B and present A's statement in person. Both react in turn. A staged version of the existing `Proof.claim` presentation. | M | — |
| 12 | **Photo Evidence** | Frame a shot of the diorama and show the picture to a suspect. Needs `.vision` (F2). The engine, not the model, decides what the photo proves. | M | — |
| 13 | **The Other Chair** | Reverse mode: the model plays the detective and you keep an alibi straight. Your answers are classified onto engine claims with `anyOf`. | L | — |
| 26 | **The Chief Inspector** | Opt-in: a longer written critique of your case from `PrivateCloudComputeLanguageModel` when online and under quota (F12). | S | — |
| 27 | **Patience** | Replace the flat 10 questions with a patience meter spent by the measured token cost of each exchange, so rambling costs more. | S | — |

### iPhone Duo

| # | Idea | One line | Cost | Top |
|---|---|---|---|---|
| 14 | **The Hinge Is a Prop** | Unfolding opens the dollhouse. Half-open on a table is the interrogation table, where you slide evidence across the fold. Snapping shut closes the case. | S+M+S | 3 |
| 15 | **Table for Two** | Flat on a table, one player per half: a detective against a human "fixer" who secretly coaches the suspects. | L | 10 |
| 16 | **Pocket Notebook** | Folded shut, the outer display leads with the notebook and the monologue instead of the scene: think on the train, interrogate at home. | S | — |
| 17 | **Lean In** | Tilting the upright half toward you is a physical "press harder". Part of idea 14, feeding idea 2. | S | (3) |

### The diorama

| # | Idea | One line | Cost | Top |
|---|---|---|---|---|
| 18 | **Rewind the Evening** | Scrub a timeline of the night. Ghost figures stand where each suspect *says* they were; evidence pins mark where things provably happened. | M–L | 1 |
| 19 | **String the Case** | Build the accusation in the scene: drag red string from the accused to the props and statements that give motive, means and opportunity. | M | — |
| 20 | **Blackout** | A campaign case where the power is cut. Tilt the phone to sweep a torch beam; evidence only glints inside it. | M | — |
| 21 | **In Your Hands** | Gyro parallax: the plinth turns a few degrees with the device, inside the existing 25 degree clamp. | S | — |
| 28 | **Lift the Roof** | Pinch to peel a storey away for a plan view of the floor below. | S | — |

### Platform

| # | Idea | One line | Cost | Top |
|---|---|---|---|---|
| 7 | **The Radio Play** | The whole game playable without sight: described scene, spatial audio beacons for evidence, audio and haptic tells, voice in and out. | M | 7 |
| 22 | **Case on the Lock Screen** | Live Activity and Dynamic Island: evidence found, questions left, who you were talking to. | S–M | — |
| 23 | **"Ask Theo where he was"** | An App Intent that puts one question to a suspect from Siri and spends it in the save (F10). | M | — |
| 24 | **Fewest Questions** | Game Center leaderboards per case and per daily, plus achievements for style ("never raised your voice"). | S | — |
| 25 | **Partners** | SharePlay co-op: one phone hosts the model; one partner works the room, the other the suspects, sharing a notebook. | L | — |
| 29 | **Margin Notes** | Finger scribbles and circles on notebook pages (PencilKit, no Pencil needed). | S | — |

---

## 3. The top 10

Ranking weighs four things: is it new, does it use what only Alibi has (engine truth, live suspects, the fold, a code-drawn scene), can the swarm build it against the current contracts, and does it make the core loop better rather than sit beside it.

Contract changes below are additive. New fields are optional and decoded with `decodeIfPresent`, so `halley-lens.json` keeps loading.

---

### 1. Rewind the Evening

**Pitch.** A brass dial under the diorama runs from 7 pm to 10 pm. Turn it and the night replays: the moon crosses the dome slit, the gala lamps dim for the toast, and translucent figures appear where each suspect *told you* they were. Evidence you have collected sits on the dial as hard pins: the till opened at 8:47, the key went back at 9:05. When a suspect's ghost is standing in the gift shop at the minute the key log puts them at the cabinet, you can see the lie. After the verdict the same dial plays what really happened.

**Why it is new.** Detective games give you a text timeline or a corkboard. This is the suspects' testimony rendered as space and time in the same model you search, built from what they said to *you* in a live conversation. It turns contradiction-finding from reading into looking.

**How it works.**

- Case data (additive, in `CaseFile`):
  ```swift
  var timeline: TimelineSpec?            // { startMinute, endMinute, lightCues: [LightCue] }
  var placements: [ClaimPlacement]?      // { claim: ClaimID, from: Int, to: Int, place: String }
  var anchors: [EvidenceAnchor]?         // { evidence: EvidenceID, minute: Int, place: String, subject: SuspectID? }
  // Fact gains: var actors: [SuspectID]?   (who the fact is about, for the truth replay)
  ```
  `place` uses the same strings as `Fact.place`; `Scene/` maps them to `RoomID`.
- Engine: new pure `Engine/EveningTimeline.swift`. Input: `CaseFile` and `GameState`. Output: per-suspect spans and pins.
  - Before the verdict it emits a span **only for claims that are in the notebook** (pinned statements) and a pin only for collected evidence. Nothing the player has not earned appears.
  - A cover story and a true statement produce identical spans. `Claim.kind` never reaches the scene (PLAN-3D 1.6 holds). When a lie has been broken in front of the player, its span is drawn struck through and the admission's span replaces it; the player already knows.
  - After `state.verdict != nil` it also emits truth spans from `Fact.minute/place/actors`.
- Scene: `SceneSnapshot` gains `rewind: RewindVisual?` (`minute`, `ghosts: [GhostVisual]`, `pins`). `SceneDirector` fills it from `EveningTimeline`. The stage draws ghosts with the existing `FigureBuilder` plus `OpacityComponent` and an emissive tint in the suspect's colour. `LightRig` gets a `minute` input: the moon `DirectionalLightComponent` rotates, lamps follow `lightCues`.
- UI: a scrubber in `SceneHUD` with detents at pins and span edges, plus a "Rewind" toolbar item. On Duo it sits along the bottom of the scene half. Entering rewind sets `CameraFocus.overview`.
- Difficulty: on Standard the game never flags a conflict; the player sees it. On Easy, a ghost and a pin that disagree at the same minute both pulse. That is one constant, like `tellsEnabled`.
- Reveal: a fifth beat between `lensFound` and `restored` plays the true evening in about 8 seconds, figures gliding between room anchor points.
- `CaseValidator`: placements reference real claims and lie inside the timeline; truth spans never put one suspect in two places; every `lie` memory with a placement conflicts with at least one anchor or fact (a lint, so each lie is visible on the dial once its evidence is found).

**Cost.** M–L. Engine and tests are S. Ghost rendering, time-of-night lighting and the scrubber are M. Authoring placements for each campaign case is ongoing.

**Risks.** It could make cases too easy: mitigated by showing only pinned claims and by never auto-flagging on Standard. Figures are small: ghosts need a floor disc and a name tag in 3D text. Walking is out of scope in PLAN-3D: ghosts fade between rooms while scrubbing, and only the reveal replay interpolates positions.

**Plugs into.** `Contracts/CaseModels.swift` (optional fields), new `Engine/EveningTimeline.swift`, `SceneContracts.swift`, `SceneDirector`, `LightRig`, `FigureBuilder`, `SceneHUD`, `gen_case.py`. PLAN-3D 8.3 already names the evening replay as "the best follow-up"; this makes it a mechanic rather than an ending.

---

### 2. Listen at the Door

**Pitch.** Step out of the room and the suspects think you have gone. Two of them start to talk. On an iPhone Duo you do it with the device: ease it half closed and the door is ajar; the lights drop, the two figures lean together, and their whispered lines come through. Open it too far and they notice and stop. What you overhear is evidence: pin a line, and you can put it to one of them later.

**Why it is new.** Live model characters talking to each other, where what they let slip is real, checkable game state, and the fold is the door. No shipped game has all three.

**How it works.**

- Case data (additive):
  ```swift
  var exchanges: [Exchange]?
  struct Exchange { var id: String; var between: [SuspectID]   // exactly 2
                    var availableAfter: [Proof]                 // all needed; empty means from the start
                    var lines: [ExchangeLine] }                 // 3 to 5
  struct ExchangeLine { var speaker: SuspectID; var text: String; var topic: TopicID; var pinnable: Bool }
  ```
  A pinnable line produces a claim with ID `"<exchangeID>/<index>"` and a new `ClaimKind.overheard`. Those claim IDs can appear in any `brokenBy` or `unlockedBy` list and in `Solution.requiredProof`, exactly like today's `Proof.claim`.
- Engine: `GameState` gains `eavesdropsLeft` (2 per case) and `mutating func overhear(_ exchange:) -> [Claim]`. Availability is a pure function of the notebook. The engine decides **who says which fact, in which order**.
- Model: a throwaway session per exchange (never the suspects' own sessions, so a private line cannot leak into an interview before the engine releases it). Guided generation:
  ```swift
  @Generable struct OverheardScript {
      @Guide(description: "One hushed line per given fact, in the same order", .count(n)) var lines: [String]
  }
  ```
  Because `n` varies, build the schema with `DynamicGenerationSchema`, or generate line by line. The prompt gives both personas and the authored lines. Each generated line goes through `ClaimGuard` against its own authored text; on failure the authored text is used. Streaming `PartiallyGenerated` lines appear one at a time.
- Trigger. Always: a "Step out" control when a room holds two suspects with an available exchange, with press and hold to listen. On Duo also: `onHingeChange` with `status == .partiallyOpen` and the angle inside a band (start near 60 to 100 degrees, tune on hardware; F5, F8). Hysteresis of 15 degrees. Opening past the band ends the scene.
- Discoverability: when an exchange is available, the two figures glance toward each other in their idle loop. This shows that something is available, not what.
- Staging: for an exchange the stage walks one figure to the other's room using the reveal replay's glide.

**Cost.** M.

**Risks.** The model may blend two lines or give a line to the wrong speaker: per-line generation and the guard handle it. Two speakers in one small-model prompt may flatten the voices: accept, or use two short sessions in turn. The hinge band may collide with the system's own fold behaviour (F8). Guardrails on "hushed, conspiratorial" prompts need the same smoke test as PLAN section 9.

**Plugs into.** `CaseModels.swift`, `GameModels.swift` (`ClaimKind.overheard`), `GameState`, `CaseValidator` (reachability gains zero-question overheard claims, limited by `eavesdropsLeft`), new `AI/Live/LiveNarrator` (section 4.2), `SceneDirector` (new `CameraFocus.eavesdrop(Exchange.ID)`, `SceneLighting.eavesdrop`), `HingeReader` (section 4.3).

---

### 3. The Hinge Is a Prop

**Pitch.** Three moments where the fold is part of the fiction.

1. **Open the dollhouse.** Closed, the outer display shows the observatory at night, shut. As you unfold the phone the front of the house swings open with your hands and the lamps come up.
2. **The interrogation table.** Set the Duo half open on a table. The upright half becomes the suspect across the table at eye level under one lamp. The flat half is your desk: notebook cards and evidence lying on green felt. Flick a card up across the fold and it slides onto the table in front of them. Tip the screen toward you and you are leaning in.
3. **Close the case.** When your accusation is ready, shut the phone like a case file. The outer display stamps CASE CLOSED and the judge deliberates. Open it again for the reveal.

**Why it is new.** Apple's own header says hinge updates are for "driving an animation that responds to granular hinge angle changes, controlling a game". Nobody has shipped a game where the hinge is a diegetic object. These are cheap, and they are what a reviewer films.

**How it works.**

- `HingeReader` (section 4.3) turns `onHingeChange` into a debounced `HingePose`: `.closed`, `.ajar`, `.table`, `.open`, or `.none` on devices without a hinge (`DeviceHingeContext.hinge == nil`).
- Dollhouse: `SceneBuilder` adds a facade entity hinged on the plinth edge, used only in the `title` focus. `SceneSnapshot` gains `facadeOpen: Float` (0 to 1) taken from the hinge angle, mapped through a clamped ease. Without a hinge, Start animates it over 1.2 s.
- Table: `StageArrangement` already gets the system's stacked layout when half open on a table (PLAN-3D 4.1). When the layout is stacked and a suspect is selected, `SceneDirector` uses a new `CameraFocus.table(SuspectID)` (eye level, 35 degree field of view) and the secondary pane shows `DeskView` instead of `CasePanel`. `DeskView` is SwiftUI: notebook entries as cards with a drag gesture; releasing a card past the top edge calls the existing `store.present(...)`. `PresentedProp` gains `entryX: Float?` so the prop enters the 3D half at the same horizontal position the card left the 2D half.
- Lean in: while in `.table`, the angle dropping about 20 degrees below where it settled, held for half a second, calls `store.leanIn()`. That sets the approach of the next question to `firm` in idea 2 without any model call, dollies the camera and tightens the lamp cone. Leaning back clears it.
- Close the case: `AccusationSheet` gets an armed state after "Review". While armed, a transition to `.closed` submits. The compact layout on the outer display shows the stamp and the judging caption. The Submit button remains.
- A settings switch turns hinge gestures off. Every gesture has a button twin (F8).

**Cost.** Dollhouse S, table M, close the case S.

**Risks.** All three are unverifiable in the simulator; they need hardware. Accidental closes: the armed state, and an undo window of 2 seconds on the outer display. Angle update rate is "system policy": animations follow a smoothed value. If the app is suspended on close rather than moved to the outer display, beat 3 degrades to "judging continues when you reopen", which still reads well.

**Plugs into.** New `UI/Shared/HingeReader.swift`, `GameStore` (`hingePose`, `leanIn()`), `StageArrangement`, new `UI/Shell/DeskView.swift`, `SceneContracts.swift` (`CameraFocus.table`, `facadeOpen`, `PresentedProp.entryX`), `ShotPlanner`, `SceneBuilder`, `AccusationSheet`.

---

### 4. Pressure and Rapport

**Pitch.** How you ask matters. Go gently with Theo and he keeps talking after the answer. Lean on Marcus and he bristles and gives you nothing for a while. Each suspect has a temperament, and the ones who return in later cases remember: accuse the night guard wrongly at Pinecrest and he is cold to you at the harbour.

**Why it is new.** Good cop and bad cop is usually a dialogue wheel. Here the player types or speaks freely, the model *reads* the manner, and a deterministic engine applies the consequence. Memory across cases needs no model memory at all.

**How it works.**

- Reading the manner. After each suspect reply completes (so it adds no latency to the answer), a tagging call classifies the question the player just asked:
  ```swift
  @Generable enum Approach { case warm, neutral, firm, hostile }
  @Generable struct ToneReading { var approach: Approach }
  ```
  Fresh session on `SystemLanguageModel(useCase: .contentTagging)`, `.greedy`, about 10 output tokens, input is the player's text only. The result applies **from the next turn**, which reads naturally: people react a beat late.
- Explicit inputs skip the model: two optional chips on the composer ("Go easy", "Press"), and lean-in on Duo (idea 3). A pure keyword classifier in `Engine/` is the fallback when the call fails and the whole implementation on the scripted path.
- Engine. `Persona` gains `temperament: Temperament?` (`warmsTo: Approach`, `bristlesAt: Approach`). `GameState` gains `rapport: [SuspectID: Int]` clamped to -2...2, moved by a fixed table of approach against temperament. Effects, all deterministic:
  1. Rapport 2: the next question to that suspect is free, once per case per suspect.
  2. Rapport -2: the suspect clams up. The next reply is their `fallbackLines.deflect` and the question is spent. At most once per suspect.
  3. Asides. `Suspect` gains `asides: [Aside]?` (`minRapport`, `text`, `topic`): optional lines served at high rapport that hint or open a **second** route to a proof.
  4. The per-turn prompt gets one stage direction ("You are warming to the detective", "You are on edge"), so the voice shifts.
- Truth and fairness. Rapport never gates required proof. `CaseValidator` proves the case solvable with every aside removed and with one question lost per suspect to a clam-up.
- What the player sees. A stance on the figure (arms folded, leaning in) and one word in the People tab ("guarded", "easy"). This is the suspect's attitude to *you*, which the player caused and may know. It is not a lie signal.
- Across cases. A `Dossier` (Codable, Application Support) records engine facts per recurring character: wrongly accused, lies broken, final rapport. A later case starts that character's rapport from it and adds one templated sentence to their instructions ("You have met this detective before. They accused you wrongly and you have not forgotten.").

**Cost.** M. Engine and data S, tagging S, stance poses S, dossier S (needs the campaign).

**Risks.** The small model may misread tone: consequences are small, capped and one turn late, and the chips are exact. Players may feel judged by a hidden meter: the stance and the People word make it visible. A guardrail may trip on a hostile question before tagging sees it: a guardrail fallback counts as `hostile` only if the keyword classifier agrees.

**Plugs into.** `CaseModels.swift` (`Persona.temperament`, `Suspect.asides`), `GameState`, `CaseValidator`, `SuspectPromptBuilder` (stage direction), new `AI/Live/ToneReader.swift` with `@Generable` types beside `JudgeSchemas.swift`, `ScriptedAIProvider`, `ComposerView`, `SuspectVisual` (new `stance`), `FigurePose`.

---

### 5. Summation, Confession, Front Page

**Pitch.** The ending you remember. You name the culprit in front of all three. If you proved it, the culprit breaks and confesses in their own words, streaming under a single hard light. Then a newspaper spins in and lands on the plinth: tomorrow's front page, headline written about *your* case, quoting a line a suspect actually said to you. Get it wrong and the headline is about the wrong person in custody. Every case you close adds a page to the wall of your office.

**Why it is new.** The spinning newspaper is a film cliché no game could personalise before. This one is written on the device from the player's own citations, and the confession is the single moment the model is finally handed the truth.

**How it works.**

- When: after the existing four reveal beats. At this point `state.verdict` is set and the solution is public, so giving the model the truth cannot leak anything.
- Confession. A fresh session with the culprit's persona. The prompt carries `Solution.motive`, `method`, `narrative` and the titles of the cited items. Streamed plain text, at most 90 tokens. Three variants chosen by `RulesResult.outcome`: `solved` is a confession; `rightCulpritWeakCase` is a taunt ("You can't prove a word of it") built from the unsatisfied proof groups; `wrongCulprit` is the accused's protest. `ClaimGuard` runs with the solution text as allowed terms. Fallback: `Solution.narrative`.
- Front page:
  ```swift
  @Generable struct FrontPage {
      @Guide(description: "Headline, at most eight words") var headline: String
      @Guide(description: "One sentence under the headline. Use only facts from the prompt.") var deck: String
      @Guide(description: "The most telling quote", .anyOf(citedQuotes)) var pullQuote: String
  }
  ```
  `anyOf` is built at runtime from the cited statements (via `DynamicGenerationSchema`, or a fixed schema with the quote chosen by index), so the quote is always real. Fallback: three authored templates per outcome.
- Rendering. A SwiftUI `FrontPageView` (masthead named for the case's town, in-fiction date, a Core Graphics line drawing of the diorama from the palette; F14). In the scene, a flat paper prop spins in and the view cross-fades over it. `ImageRenderer` exports the page; `ShareLink` shares it.
- Campaign. Pages are stored with the save and form the case-select wall.

**Cost.** S–M.

**Risks.** A headline that states something false: the prompt contains only verdict facts, the guard checks names and times, and the quote is constrained. Guardrails on crime-news phrasing: the smoke test, and the templates. Tone drift into comedy: fixed style line in the instructions and a low temperature.

**Plugs into.** New `Narrating` protocol (section 4.2) so `Judging` is untouched. `RevealBeat` gains `confession` and `frontPage`. `VerdictView` shows the page above the grades. `Lettering.swift` supplies the masthead on the prop.

---

### 6. Voice Interrogation

**Pitch.** Hold the button and ask out loud. The suspect answers aloud, each with a cast voice, from where they stand in the house, and the little figure moves with the words. With the Duo in table pose this is an interrogation across a table with nothing to type.

**Why it is new.** Speech to an on-device model and back to speech, with no network, placed in a 3D scene. Keyboard dictation already gives voice *input*; the feature is the full loop and the staging.

**How it works.**

- In. A hold-to-talk control in `ComposerView`. `AVAudioEngine` input tap, converted to `SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:)`, fed as `AnalyzerInput` to a `SpeechAnalyzer` with one `SpeechTranscriber` (progressive preset, `volatileResults` on). Volatile text fills the draft live; release sends through the existing `store.send`. Models are installed through `AssetInventory.assetInstallationRequest(supporting:)` on first use. The 200 character cap still applies. `TopicMatcher` is keyword based, so small recognition errors are tolerated.
- Out. `Persona` gains `voice: VoiceSpec?` (`language`, preferred voice identifiers, `pitch`, `rate`). A `VoiceCaster` picks the best installed voice per suspect (premium, then enhanced, then default) and keeps the three distinct by pitch if the device has few voices.
- Speaking waits for `.final`, so `ClaimGuard` has already run and the suspect never says aloud something that is then replaced. Replies are one to three sentences and usually arrive as one snapshot (project), so the wait is short.
- Lip and body sync: the delegate's `willSpeakRangeOfSpeechString` drives `talkPulse`, so the figure bobs on words rather than on stream length.
- In the scene: v1 uses `speak(_:)` with `usesApplicationAudioSession = true` and the adaptive audio layer ducks under it. v2 uses `write(_:toBufferCallback:toMarkerCallback:)` and plays the buffers from the suspect's entity through `SpatialAudioComponent` with the room's `ReverbComponent`.
- When VoiceOver is running the game does not also speak; VoiceOver reads the reply.
- Extra: the monologue of idea 8 can be read in the player's own Personal Voice (`requestPersonalVoiceAuthorization`, voices with the `isPersonalVoice` trait). Opt-in, and only if the player has made one.

**Cost.** M.

**Risks.** System voices can sound flat next to the writing: cast carefully, keep lines short, default the feature off until it is tuned. Microphone and speech permissions add friction: ask only on first hold. Noisy rooms. Audio session conflicts with the synthesised score: one owner for the session, in the audio workstream.

**Plugs into.** New `UI/Investigation/VoiceInput.swift` and `Audio/VoiceCaster.swift`, `ComposerView`, `GameStore` (speaks on `.final`), `CaseModels.swift` (`Persona.voice`), the audio workstream's engine.

---

### 7. The Radio Play

**Pitch.** Alibi can be played start to finish without looking at it. The house is described as you move through it. Undiscovered evidence chimes softly from where it sits. A nervous suspect has a quickened pulse you can hear and feel. You speak your questions and the suspects answer. It is a designed mode, not a fallback.

**Why it is new.** 3D games usually treat VoiceOver as a compliance list. A detective game is conversation and inference, so it can be fully playable by ear, and the engine already holds every fact needed to describe the scene.

**How it works.**

- Structure. Each interactable entity gets an `AccessibilityComponent`: label and value from `SceneSnapshot` ("Theo Park, night guard, key nook. On edge."), `customActions` such as Question, Present, Examine, Take. Because F9 is open, the guaranteed path is a SwiftUI accessibility layer over the `RealityView`: one element per room containing its figures and props, in a fixed reading order, built from the same snapshot. The existing People list stays.
- Description. `Blueprint` gains one authored sentence per `CameraFocus`. `GameStore` posts it as an announcement on each focus change. Reveal beats have narration lines.
- Beacons. An undiscovered prop carries a `SpatialAudioComponent` and plays a short procedural chime through `Entity.playAudio(configuration:_:)`, panned by its position relative to the camera. A "What's here?" action reads the count of unexamined things in the current room.
- Tells by ear and hand. Each `Mood` has an audio motif from the adaptive audio system and a `CHHapticEngine` pattern (`nervous` is a light fast pulse, `caught` is a single hit). This carries exactly the information the sighted tell carries, no more.
- Rewind (idea 1) is an adjustable element: each step reads the minute, each claimed position and each pin.
- Also: Reduce Motion (already planned), Dynamic Type in the panel, and suspects told apart by silhouette and pattern as well as colour.

**Cost.** M. Labels and announcements S, beacons and motifs S once the audio engine exists, the eyes-free pass over every screen M.

**Risks.** F9. Audio clutter when chimes, score and speech overlap: a priority mixer in the audio workstream. It only stays good if it is tested with VoiceOver at every milestone; add a scripted VoiceOver playthrough to the release checklist.

**Plugs into.** `Scene/Stage/Realizer.swift` (components), new `UI/Shell/SceneAccessibilityLayer.swift`, `Blueprint`, `SceneDirector` (strings come from the snapshot, so the accessible scene can never disagree with the drawn one), the audio workstream, idea 6.

---

### 8. Thinking It Over

**Pitch.** Tap Think and the lights fall, the rain starts on the dome, and the detective's own voice runs over the scene: what you know, what does not sit right, what you have not asked. It never tells you the answer. Ask again and it gets more direct, and your final rank notes that you needed the help.

**Why it is new.** A hint system that is also the game's narrator, written fresh from the player's actual notebook, with the amount of help decided by rules rather than by the model.

**How it works.**

- Engine: new pure `Engine/CaseAnalyst.swift`. From `CaseFile` and `GameState` it returns a `Nudge` at the requested tier:
  - Tier 0, recap: only the notebook's own contents. No engine truth.
  - Tier 1, gap: which of motive, means and opportunity the notebook cannot yet support, as a sentence template.
  - Tier 2, pointer: a suspect who would react to something the player holds (the tell, in words).
  - Tier 3, instruction: "Show the key log to Theo."
- Model: a fresh session with a noir narrator persona. The prompt contains the notebook entry texts (at most 8, 200 characters each) and the engine's nudge sentence, with the instruction to restate, not add.
  ```swift
  @Generable struct Monologue { @Guide(.count(2...3)) var lines: [String] }
  ```
  Streamed line by line as an overlay on the scene. `ClaimGuard` checks names and times. Fallback: the engine's template sentence.
- Cost to the player: tier 0 is free. Tiers 1 to 3 do not cost questions; they mark the verdict "Assisted" and lower the rank.
- Other uses: a tier 0 recap plays automatically when resuming a save after a day away ("Previously"). Folded shut on a Duo, the compact layout leads with it (idea 16).

**Cost.** S.

**Risks.** The model may embroider a hint into a wrong one: tiers 2 and 3 show the engine's sentence verbatim beneath the prose. Overuse flattens the game: the rank note.

**Plugs into.** New `Engine/CaseAnalyst.swift`, `Narrating` (section 4.2), `GameStore.think(tier:)`, `SceneLighting.musing`, a toolbar item, `VerdictView` (rank).

---

### 9. The Morning Edition

**Pitch.** Every morning there is a new small case: two rooms, three suspects, ten minutes. Everyone in the world gets the same puzzle underneath, but your phone writes its own names, setting and voices. A leaderboard ranks the fewest questions. A widget shows today's headline.

**Why it is new.** Generated mysteries normally cannot be trusted to be solvable. Here the model never touches the logic. The engine builds the mystery and **proves** it with the validator the project already has; the model only dresses it. The same puzzle with a different telling on every device is something only an on-device model gives you.

**How it works.**

1. **Skeleton** (pure, `Engine/SkeletonGenerator.swift`). Seeded from the date. Picks one of several authored plot grammars (theft, swap, forgery, sabotage; non-violent, which also suits the guardrails), a culprit, a lie graph, proofs, timeline minutes and placements, and two to four room modules. Output: a complete `CaseFile` whose logic is final and whose nouns are slots (`{S1}`, `{ITEM}`, `{ROOM2}`).
2. **Proof.** `CaseValidator.validate(_:discoverable:)` must return no errors. If it does, advance the seed. The offered case is therefore always solvable within the question limit.
3. **Skin** (`AI/Live/CaseSkinner.swift`). One guided generation:
   ```swift
   @Generable struct CaseSkin {
       var venue: String; var item: String
       @Guide(.count(3)) var people: [SkinPerson]     // name, role, voice, demeanor
       var briefing: String
   }
   ```
   Claim texts are **not** written by the model. They are engine sentence templates with the slots filled ("I was in the {ROOM2} from {T1} until {T2}"), so `ClaimGuard`'s vocabulary and `TopicMatcher`'s keywords are known exactly.
4. **Checks after the skin.** Names distinct, no slot value is a substring of another, the validator's vocabulary check passes. On failure, re-skin once, then use bundled name and venue pools drawn by the same seed. That pool is also the scripted path.
5. **Diorama.** A `DioramaComposer` assembles a `Blueprint` from room modules in the kit. This is the largest piece of work: PLAN-3D lists a general case-to-diorama generator as out of scope, and this is a restricted version of it.
6. **Delivery.** Generated in the foreground on first open of the day behind a short "printing press" scene (F10). The headline is written to an app group for the widget. `GKLeaderboard` (recurring, daily) takes questions used as the score. Scores compare fairly because the skeleton is identical for everyone.

**Cost.** L.

**Risks.** Sameness after two weeks: needs at least six grammars with real variation, and rooms, items and personas multiply it. Skin quality from a small model. The composer. Leaderboard cheating in a single-player offline game: accept, and keep it friendly (friends scope by default).

**Plugs into.** `CaseValidator` (unchanged, which is the point), `CaseRepository` (a second source), `Scene/Kit` (room modules), `Narrating`, GameKit, a widget extension target in `project.yml`.

---

### 10. Table for Two

**Pitch.** Lay the Duo flat between two people. One half faces the detective: the house and the suspects. The other half faces the Fixer, who knows who did it and has three favours to spend keeping it quiet: tell a suspect to stonewall, move a piece of evidence to another room, rehearse a lie so it takes more to break. The suspects still speak for themselves; the Fixer only pulls strings. The detective wins by proving the case. The Fixer wins if the questions run out.

**Why it is new.** Asymmetric, face-to-face play built for a folding phone, where a live model performs for one human while another human directs it, and the engine guarantees the game stays winnable whatever the Fixer does.

**How it works.**

- Layout. With `hinge.status == .fullyOpen` and two-player mode on, `StageArrangement` shows the detective's shell in the primary pane and `FixerView` in the secondary pane with `.rotationEffect(.degrees(180))`. `reservedRegions` keeps both clear of the fold. The Fixer's cards are face down and show only while pressed, as in pass-and-play card games.
- Favours are engine operations on a per-game copy of the case:
  - **Stonewall(suspect, topic)**: the next two questions on that topic get the deflect line.
  - **Misplace(evidence, room)**: the prop moves; scene data follows.
  - **Rehearse(memory)**: a lie with two alternative breakers now needs both.
- Fairness. Before a favour is offered, the engine applies it to the copy and runs `CaseValidator`. A favour that would make the case unsolvable in the questions remaining is greyed out. The Fixer can make the case hard, never impossible.
- The model's role is unchanged: suspects are voiced from whatever the engine serves. The Fixer never types as a suspect, so `ClaimGuard` and the truth rules need no changes.
- Scoring over two rounds with roles swapped on a second case.

**Cost.** L.

**Risks.** Privacy on a flat shared screen is imperfect; press-to-peek helps, and the Fixer's information is useless without context. Balance needs playtests. Needs a second case to swap roles, so it depends on the campaign. Text for the far player is small on half an inner display.

**Plugs into.** `CaseValidator` (`validate(_:discoverable:questionsLeft:)` overload), `GameState` (active favours), `SuspectMind` (stonewall override), `StageArrangement`, new `UI/TwoPlayer/FixerView.swift`, `SceneDirector` (moved evidence).

---

## 4. Shared infrastructure

Build these first. Several top-10 ideas wait on each.

### 4.1 `ModelQueue` (AI/Live)

One actor that owns "one generation at a time" (F4), replacing the single in-flight task in `GameStore`. Priorities: suspect turn, then judge, then narrator, then tone tagging. A higher-priority request cancels a running lower one; cancelled narration falls back to its template. Tagging (idea 2) and narration (ideas 1, 5, 8) are therefore never able to delay an answer.

### 4.2 `Narrating` (Contracts) and `LiveNarrator` (AI/Live)

A third AI protocol beside `Interrogating` and `Judging`, for prose that is neither a suspect nor a verdict. It never throws; every method has a templated fallback and a scripted implementation.

```swift
protocol Narrating: Sendable {
    func overheard(_ exchange: Exchange, personas: [Persona]) -> AsyncStream<OverheardLine>   // idea 1
    func confession(for verdict: Verdict, culprit: Suspect, cited: [String]) -> AsyncStream<String>   // idea 5
    func frontPage(for verdict: Verdict, quotes: [String]) async -> FrontPageCopy             // idea 5
    func monologue(notebook: [String], nudge: String) -> AsyncStream<String>                  // idea 8
}
// AIProvider gains: func makeNarrator(for caseFile: CaseFile) -> any Narrating
```

Rules, same as the judge: fresh session per call, bounded prompt, `@Generable` types stay in `AI/Live`, plain values cross the seam, `ClaimGuard` on every output.

### 4.3 `HingeReader` (UI/Shared)

A view modifier wrapping `onHingeChange`. Publishes `HingePose` (`.none`, `.closed`, `.ajar`, `.table`, `.open`) and a smoothed 0-to-1 openness. Bands and hysteresis are constants in one file so they can be tuned on hardware. `GameStore` reads the pose; nothing else touches the hinge. UI tests inject poses. Used by ideas 1, 3, 10 and 16.

### 4.4 Claim geometry (Contracts, Engine)

`ClaimPlacement`, `EvidenceAnchor` and `Fact.actors` from idea 1. Ideas 9 and 19 and the reveal replay reuse them. `gen_case.py` should emit them for the Halley Lens first.

### 4.5 Layering

`scripts/check.sh` keeps enforcing that FoundationModels is imported only under `AI/Live`. Speech and AVFAudio go under a new `Audio/` folder owned by the audio workstream. `Engine/` stays free of every framework but Foundation.

---

## 5. v1.0 and v1.1

**v1.0: the campaign release.** The test for inclusion: it improves every case in the campaign and it does not depend on hardware nobody has tested.

| Order | Item | Why now |
|---|---|---|
| 1 | Shared infrastructure 4.1 to 4.4 | Everything else waits on it. |
| 2 | **Rewind the Evening** (rank 1) | The signature mechanic. Case authoring for the campaign should include placements from the start. |
| 3 | **Summation, Confession, Front Page** (rank 5) | Small, and it gives every case an ending and the campaign its case-select wall. |
| 4 | **Thinking It Over** (rank 8) | Small; it is the hint system a five-case campaign needs. |
| 5 | **Listen at the Door** (rank 2), with the button trigger | New evidence source that later cases can be designed around. |
| 6 | **Pressure and Rapport** (rank 4), including the dossier | Escalating cases need recurring characters to mean something. |
| 7 | **The Hinge Is a Prop** (rank 3): dollhouse and close-the-case first, table next | Ships if a hardware pass is possible before release; otherwise behind a flag. |
| 8 | **The Radio Play** baseline (rank 7): labels, described shots, the accessibility layer, haptic and audio tells | Cheaper to build in than to retrofit; rides on the audio work already under way. |
| 9 | If capacity remains: Case on the Lock Screen (22), Fewest Questions achievements (24), Pocket Notebook (16) | Small and independent. |

**v1.1: the "it talks back" release.**

| Item | Why later |
|---|---|
| **Voice Interrogation** (rank 6) and the full eyes-free Radio Play | Needs the finished audio engine and voice casting time. |
| **The Morning Edition** (rank 9), with the widget and daily leaderboard | Large; needs the room-module composer and several plot grammars. Gives the game a reason to be opened daily after the campaign is finished. |
| **Table for Two** (rank 10) | Large; needs at least two cases and balance playtests on hardware. |
| Hinge trigger for Listen at the Door, and Lean In | After hinge bands are tuned on a real device. |
| String the Case (19), Ask the Object (8), Blackout (20) as a new case | Each is a good case-specific mechanic for a content update. |

**Later or only if asked.** Partners over SharePlay (25), "Ask Theo" through Siri (23, blocked on F10), The Other Chair (13), Photo Evidence (12, blocked on F2), The Chief Inspector (26, breaks offline-first unless strictly opt-in).

**Not recommended.** Anything built on adapters (F1). Image Playground portraits (`ImageCreator` exists, but generated pictures would clash with a scene drawn entirely in code). A lie detector of any kind: PLAN-3D 1.6 is right that emotion must not expose `Claim.kind`.

### Open questions for the product owner

1. Rewind on Standard difficulty: should conflicts stay unflagged (recommended), or pulse as on Easy?
2. Is a hardware iPhone Duo available before v1.0? If not, does the hinge package ship behind a flag or wait?
3. Hints: is "Assisted" on the verdict enough of a cost, or should tier 2 and 3 hints spend a question?
4. Voice: default off in v1.1 until casting is tuned, or on?
5. The Morning Edition: is a leaderboard acceptable for an offline single-player game where scores cannot be verified?
