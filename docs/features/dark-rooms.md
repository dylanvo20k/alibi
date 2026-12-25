# Dark rooms

## Pitch

Some rooms start unlit. The house is there in the moonlight, its lamp hangs cold with one pale glint on it,
and whatever lies inside keeps to itself. Tap the room and the lamp warms up: now its evidence glints and
its drawers open like anywhere else. It is a new thing to do, never a way to lose: a lamp costs nothing, it
cannot be put out again, and every item is one free tap away from the first second (decision D26).

## The rules

- A diorama names the rooms that start dark (`DioramaSpec.darkRooms`). Each must exist and have a room lamp;
  anything else is a validation problem and the diorama does not build. Case 6, The Fairweather Cup, is the
  first to use it: the lantern room, the lamp store and the boathouse of Gull Rock Light.
- Tapping a dark room in the scene, anything of its that is out of reach, or its row under People ("Light the
  lamp") lights it and frames it. Lighting is free, happens once and is kept in the save.
- While a room is dark nothing in it glints, its items cannot be examined or taken and its containers do not
  open. A suspect standing there is lit by the selection light like anyone else and can be questioned.
- The evidence count on the scene still counts everything.
- The Sergeant never points at an item in a dark room. Whatever strength was asked for, he says
  "The boathouse is still dark. Light its lamp first." and the thought offers a Light the lamp button and no
  Think Harder. That thought is free (decision D35): it uses none of the case's thoughts and records no hint
  strength, so it cannot cost a star.
- The reveal, the replay of the evening and the Evening Clock show every room lit.
- Engine truth is untouched: no case field, no validator rule. Darkness is diorama data and play state.

## How it works

| Piece | Where | Role |
|---|---|---|
| `DioramaSpec.darkRooms` | `Scene/Kit/Diorama/` | The data. `DioramaBuilder.problems` checks it; the builder leaves an empty mark node in each such room. |
| `SceneBlueprint.darkRooms`, `lampRooms` | `Scene/Model/Directors/DarkRoomsDirector.swift` | Read back from the blueprint's tree, in the layout's reading order. |
| `DarkRoomsDirector` | same file (pure) | Fills `SceneSnapshot.dark` in the briefing and the investigation and leaves it empty everywhere else; says which targets a dark room keeps out of reach; gives dark rooms a lamp level of 0; drops a highlight that would point into the dark. |
| `DarkRoomsModel` | `UI/DarkRooms/` | `store.features.darkRooms`: the lamps lit in this game, saved as the `darkRooms` blob (no blob while nothing is lit). Reads the open case's dark rooms from its built diorama. |
| `GameStore.lightLamp(in:)` | `UI/DarkRooms/` | The one way a lamp is lit. `examine`, `take` and `open(container:)` refuse anything in a dark room; `handleSceneTap` turns a tap on a dark room, or on something in it, into lighting it. |
| `DarkRoomsPlugin` | `Scene/Stage/Plugins/` | Draws it. The room stands in gloom: its shell and furniture are drawn with their own materials darkened to about a quarter and leaning to the moon's colour, so it reads as unlit beside its neighbours while its shapes stay visible; its paper (the name plate's lettering) and the plywood edges of its floor and walls (the dollhouse's frame) keep about half, and a figure standing there keeps its colours. Whatever glows among the room's furniture is a flame of its own and keeps burning (Tolley's shuttered lantern on the boathouse boards); only the room's lamp is out. (Turning the lamp off is not enough, because the stage's ambient fill lights every room alike.) The globe goes cold, one pale four-point glint sits on the lamp and breathes slowly, the room's sparkles stay off, and its items and containers are no accessibility elements. Lit, the gloom lifts and the globe warms up over 0.9 s while `LightRig` brings the light up, and the glint flares out. With Reduce Motion the light fades in over 0.4 s and nothing else moves. |
| `StageCoordinator.pick` | `Scene/Stage/` | A tap never lands on an item or a container in the dark; it falls through to the room. |
| `DarkRoomRow`, `DarkRoomsTip` | `UI/DarkRooms/` | The room list's row, and the one line "Some rooms are dark. Tap one to light its lamp." It shows in the investigation while a room is dark, and never again once any lamp has been lit (`GameSettings.lampLit`). |
| `PlanStep.light(room:)` | `Engine/SolutionPlanner.swift` | A free step, placed before the first search or opening in that room. `plan(..., darkRooms:)` takes the dark rooms the way it takes `containers`. |
| `HintRoute.darkRoom(before:darkRooms:)`, `MonologueBrief.darkRoom` | `Engine/Monologue/` | The hint side: when the route's next step is an item in a dark room, the brief names the room at most and the thought's pointer is the fixed line. |

No sound was added. A lamp coming up plays the existing glint cue once (`AudioFrame.lampsLit`), on top of
the camera's push-in when the tap also moved the camera; a room that is still dark never plays it.

VoiceOver: a dark room's element in the scene is labelled "Archive, dark" and its value reads "Double tap to
light the lamp." (the stage's accessibility elements have no hint of their own). The row under People is
"Archive, dark" with the hint "Lights the lamp.", and lighting announces "Archive: the lamp is lit".

## How to try it

- Play case 6. `-AlibiWalk fairweather-cup -AlibiWalkStop 1` opens it in the investigation with its three
  rooms dark and one item taken.
- Debug, on any case: `-AlibiDarkRooms archive,giftShop` (see `docs/specs/DEV.md` 4.3). With
  `-AlibiAutoplay overview` it opens The Halley Lens in the investigation with the archive and the gift shop
  dark.
- Tests: `AlibiTests/DarkRooms/` (`FairweatherCupDarkRoomsTests` for case 6).

## What it costs to draw

Nothing in the blueprint: a dark room's mark is an empty node. On the stage each dark lamp carries a glint of
two small draws, and the two-draw sparkle over every item in a dark room is switched off, so a diorama never
draws more with rooms dark than with all of them lit (Gull Rock Light, at 149 of 150 draws: six on, eight
off).

## Limitations

- A dark room is not black: its shapes keep about a quarter of their colour under the same light as every
  other room. Anything in it made of plywood or paper keeps about half, because those are the materials of
  the frame and of the name plate, and a room's static parts are one mesh per material.
- The gloom was tuned by screenshot in the simulator, like the stage's ambient fill; retune on hardware.
- Giving a dark room a dimmer ambient light of its own was tried first and dropped: on the simulators it
  took effect in some launches and not in others.
- A dark room with nothing to find still gets a row under People until it is lit, and none after.
- The tip is remembered in the settings, not per case, and nothing in Settings brings it back.
