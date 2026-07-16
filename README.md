# 狗狗世界 (Dog World)

A native, kid-friendly (ages 5–7) dog-world game for **macOS 27** and
**iPadOS/iOS 27**. SwiftUI + SpriteKit, one codebase, all art drawn in code
(no external assets), sounds synthesized at runtime.

## What's in it

- **10 breeds**, each a code-painted realistic illustration with true
  proportions and markings: 灰泰迪 (gray toy poodle), 柴犬, 边境牧羊犬, 柯基,
  金毛, 哈士奇, 黑色拉布拉多, 大麦町, 比格, 萨摩耶. Pick one and name it.
- **6 outfits**: red scarf, yellow raincoat, blue harness, crown, detective
  hat, rainbow cape. Change any time.
- **5 locations** with day/night toggle: 家里, 草地, 村庄, 沙滩, 海底神殿
  (the dog wears a bubble helmet underwater). Day and night also swap by
  themselves once a minute; pressing the sun/moon button restarts the clock.
- **Tools & behaviors**: 🪓 chop a real standing tree (they grow in each
  outdoor location and regrow ~18s after being felled), ⛏️ mine gems,
  ⚔️ bonk a slime, 🥏 throw & fetch a frisbee, 🚽 potty (a flower grows),
  🏠 build a dog house (hammer it up anywhere; tap it later and the dog naps
  inside with 💤 while the puppies romp out front — one house per location).
  Tools that don't fit a place are dimmed (no axe indoors, etc.).
- **Puppies grow up & mom ages**: a HUD button births one puppy per press,
  up to 12. After ~40s of play (or tap **长大**), a puppy grows into an
  adult who still **follows mom**. Grown dogs help **build extra dog houses**
  — capacity is 1 (hero) + adults (max 6 per location). After ~70s of play
  (or tap **妈妈变老**), the hero mom becomes an elder and **shrinks a little**,
  with the grown litter still trailing her. Tap a house to nap.
- **Ambient pack**: the 9 unselected breeds roam and play in the background,
  drawn a little smaller than your dog.
- No failure states, no timers; everything auto-saves.

## Running it

**macOS** (uses Xcode‑beta's macOS 27 SDK if present):

```bash
scripts/run-mac.sh
```

**iOS Simulator**:

```bash
DEVELOPER_DIR="$HOME/Downloads/Xcode-beta.app/Contents/Developer" \
  xcodebuild -project DogWorld.xcodeproj -scheme "Dog World" \
  -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
  -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO build
# then install the built app into a booted simulator with `xcrun simctl install`
```

**iPhone/iPad (device)**: open `DogWorld.xcodeproj` in Xcode once and press
Run so Xcode can create a provisioning profile for `com.ricar.dogworld`
with your Apple ID (free accounts can't do this headlessly). After that,
`scripts/install-ios.sh` builds + installs to a connected device.

## Logic tests

```bash
DEVELOPER_DIR="$HOME/Downloads/Xcode-beta.app/Contents/Developer" \
  swift test --build-system native
```

Covers the breed/outfit/location catalogs, save/load persistence, the
play-time → puppy threshold, and the behavior state machine.

## Layout

```
Sources/DogWorld/
  Models/   Breed, Outfit, Location, BehaviorState/Tool, GameState (persisted)
  Game/     DogPainter (CG part textures), DogNode (animated rig),
            OutfitPainter, SceneryBuilder (5 locations day/night),
            GameScene (input + clock), ToolActions, AmbientDogController,
            SoundFactory (synthesized SFX)
  UI/       ContentView, BreedPickerView, OutfitPickerView,
            GameContainerView (SpriteView + tap input), HUDView
Tests/DogWorldTests/    logic unit tests (SwiftPM)
scripts/    run-mac.sh, install-ios.sh, make-icon.swift
```

Input note: taps are handled by a SwiftUI `SpatialTapGesture` layer that
converts to the scene's design space, because `SKScene.mouseDown/touchesBegan`
don't fire reliably through SwiftUI's `SpriteView`.
