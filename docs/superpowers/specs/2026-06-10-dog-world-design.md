# Dog World（狗狗世界）— Design Spec

Date: 2026-06-10 · Status: approved by user ("go")

## Goal

Native, kid-friendly (ages 5–7) dog-world game. One codebase, one
multiplatform target, runs on macOS 27 and iPadOS/iOS 27.

## Tech

- SwiftUI shell + SpriteKit game scene (`SpriteView`).
- All art is code-drawn: CoreGraphics-painted textures (gradients, fur
  shading, breed markings) assembled into skeletal `SKNode` dogs with
  rotating legs/tail/ears. Style target: realistic illustration — real
  breed proportions, real coat colors, small natural eyes. No cartoon.
- No network. No third-party assets. Sounds synthesized via AVFoundation.
- Logic layer is a SwiftPM package with XCTest coverage (state,
  persistence, play-time/puppy rules, behavior state machine).
- `DogWorld.xcodeproj` (hand-written, file-system-synchronized groups,
  objectVersion 77) with a single multiplatform app target.

## Game design

### Player flow
1. First launch → breed picker (10 live dog previews) → type a name →
   play. Selection persists; later relaunch goes straight to the game.
   A "换狗狗" button in HUD re-opens the picker.
2. Main screen: full-screen scene + HUD. Tap/click ground → dog runs
   there (Mac arrow keys also move). Name floats above the player dog.

### Breeds (10)
Gray toy poodle (灰泰迪), Shiba Inu, Border Collie, Corgi, Golden
Retriever, Husky, Black Labrador, Dalmatian, Beagle, Samoyed.
Per-breed: silhouette params (leg length, body bulk, snout, ear type,
tail type, fur style) + coat palette + markings painter.

### Locations (5) and day/night
Home (living room), Meadow, Village, Beach, Undersea Temple.
Each has a day and night variant (sky/lighting crossfade; stars + moon,
window lights, fireflies at night; undersea gets god-rays day / darker
blue + glowing jellyfish night). The dog wears a bubble helmet undersea.
HUD: location buttons + sun/moon toggle.

### Outfits (6)
Red scarf, yellow raincoat, blue harness, crown, detective hat, rainbow
cape. Drawn as extra painted layers on the dog; switch any time; persists.

### Tools (HUD toolbar) → behaviors
- Axe: run to nearest tree, chop ×3 (tree shakes, leaves fall), tree
  tips over, a log pops out, dog carries it back. Tree regrows.
- Sword: a soft round slime appears; dog dashes, bonks it; slime turns
  into stars and flees. No damage, no fail.
- Pickaxe: run to rock, peck ×3, colored gems burst out, gem counter +N.
- Frisbee: next tap throws the frisbee there; dog sprints, leaps,
  catches, trots back, drops it (proud tail wag).
- Potty: dog finds tree/hydrant, circles twice, shy-covers eyes, a
  little flower grows on the spot.

### Puppy
After 15 minutes cumulative play time (across sessions), a puppy of the
same breed is born at the dog house with heart particles; it follows
the player dog forever (smaller scale, slight delay).

### Ambient dogs
All 9 unselected breeds roam the scene together, drawn slightly smaller
than the player dog (~0.8×). They wander, chase each other, spin, nap,
and chase butterflies on their own.

### Kid UX rules
Big round buttons, icons over text, instant feedback for every tap,
no failure states, no timers, everything auto-saves (name, breed,
outfit, gems, play time, puppy, location, day/night).

## Architecture

```
Sources/DogWorld/
  Models/   Breed, Outfit, Location, GameState (Observable + JSON
            persistence in App Support), PlayTimeTracker
  Game/     GameScene (input/world), DogPainter (CG part textures),
            DogNode (skeletal assembly + animations), DogBehavior
            (state machine), SceneryBuilder (5 locations, day/night),
            ToolActions, AmbientDogController, SoundFactory
  UI/       ContentView (routing), BreedPickerView, OutfitPickerView,
            GameContainerView (SpriteView + HUD), HUDView
Tests/DogWorldTests/  model + behavior tests (SwiftPM)
```

Data flow: SwiftUI owns GameState (Observable) → GameScene reads/writes
through a thin GameBridge protocol; persistence is a JSON file debounced
on change. Scene is resolution-independent (.aspectFill, 1200×750 design
space) so Mac windows, iPad and iPhone all frame correctly.

## Testing

- Unit (SwiftPM): breed/outfit/location catalog integrity, GameState
  save/load round-trip, play-time accumulation + puppy threshold,
  behavior state machine legality (no stuck states).
- Manual/visual: build + run on macOS and iOS simulator; screenshot
  review of every location day+night, every breed, every tool behavior.
