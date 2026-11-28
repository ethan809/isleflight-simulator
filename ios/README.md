# Isleflight for iPhone — native Swift iOS game

This is a **native iOS implementation** of Isleflight, separate from the
existing GitHub Pages game. It uses **SwiftUI + SceneKit** (Apple's native
Metal-backed 3D game rendering), not WKWebView or an embedded website.

## What is implemented

- Landscape-oriented main menu: **Fly** or **Drive**.
- Real-time native 3D rendered world around Wick, Scotland.
- Original Mapzen Highland elevation raster and coastline, with terrain
  relief, coastal water, daylight sky and airport plateau blending.
- 921 map-derived Wick-area Scottish road centerlines converted from the
  existing Isleflight road dataset, with road class widths and lane markings.
- 2,422 mapped local building footprints from the original game with coloured
  walls, pitched roofs and individual windows rather than random white boxes.
- Car simulation with smoothed, speed-sensitive steering, acceleration,
  braking/reverse, road grip, off-road friction, soft suspension and
  building collision/slide handling (indexed actual building footprints).
- Flight simulation using the original browser flight profile numbers and
  matched stall, lift, drag, engine spool, bank, rudder, gear/flap, spring
  suspension and crash-severity formulas. Native displays report structural
  damage, overspeed, stall, water impacts, belly landings and ground crashes.
- All **14 aircraft choices from the browser** using the same licensed 3D
  aircraft assets, converted to SceneKit: Boeing 737, A320neo, A321neo,
  747-400, ATR 72-600, F-16, F/A-18, 787-9, A350-900, A380-800, E190,
  A220-300, Concorde and Dash 8 Q400. Car choices: supercar, family sedan,
  hatchback, and SUV.
- Multi-touch yoke, left/right rudder pedals, throttle, wheel brakes, flaps,
  landing gear, speed/altitude/airframe warnings and three camera angles.
- Native 3D cockpit in the second camera view, including windscreen frames,
  an overhead panel, a moving yoke and three live perspective-correct
  avionics displays (attitude, navigation and engine/landing systems). The
  fighter jets use a narrower two-display flight deck.
- Drag the scenery to look around inside the cockpit, or orbit the external
  chase camera; the cockpit camera now inherits aircraft pitch and roll.
- Low / Medium / High graphics quality selection (Low hides detail meshes,
  reduces render frame rate and disables antialiasing).
- **Nearby peer-to-peer multiplayer:** one iPhone taps Host, another taps
  Join; players share their vehicle positions directly over Apple's
  MultipeerConnectivity and see each other moving in the game. Both devices
  must be nearby, with Bluetooth/Wi-Fi enabled and Local Network access
  allowed. This isn't an internet matchmaking service.
- Original detailed, textured aircraft meshes converted for native SceneKit,
  including model-axis corrections so aircraft face the flight direction.
  Built-in mesh fallbacks are included.

**Still different from the browser:** The native scenery currently covers
the Wick area only, not the full original map regions (Highlands, England,
USA and islands). The browser's fully modelled, aircraft-specific cockpit,
aircraft-livery menu,
on-foot exploration, AI traffic, visual mesh crumpling/debris, advanced
weather, keyboard/gamepad input and full flight-plan UI have not all been
ported. Wind, building/terrain detail and some landing edge cases are not
yet exact. This is a native port **in progress**, not a pixel-identical
replacement and not a webpage in an app shell.

## Download an iPhone build

1. Open [GitHub Actions → Build native iOS app](https://github.com/ethan809/isleflight-simulator/actions/workflows/build-ios.yml).
2. Open the newest successful run.
3. Under **Artifacts**, download `IsleflightNative-unsigned-IPA`.

The IPA is **unsigned**, because GitHub Actions does not have your Apple
signing certificate/provisioning profile. iPhones will **not directly install
an unsigned IPA**. Sign it with your own Apple account using Xcode, AltStore,
or Sideloadly and install it with the signing tool. You can also open the
project in Xcode on a Mac and press Run on your connected iPhone.

## Build in Xcode

Requires macOS, Xcode 16 or later, XcodeGen, and iOS 17+.

```bash
brew install xcodegen
xcodegen generate --spec ios/project.yml --project ios
open ios/IsleflightNative.xcodeproj
```

Choose a physical iPhone, sign with your Apple team under Signing &
Capabilities, and build. A personal Apple account normally supports local
development signing; public App Store distribution requires appropriate
Apple Developer enrolment, certificates, and review.

## Regenerate the native scenery/models

```bash
node ios/tools/extract_roads.js
node ios/tools/extract_flight_profiles.js
node ios/tools/remove_unsupported_textures.js
blender -b --python ios/tools/convert_models.py
```

The car's original compressed KTX2 textures are stripped for this simplified
native model; its geometry and material colours remain. These conversion
steps aren't needed to build the checked-in iOS project.

The native build validates the checksums in
`ios/Resources/asset-manifest.sha256` before compiling, so a damaged or
incomplete mesh/texture upload cannot silently make the game look worse.

## Attribution

- Boeing 737 mesh (`B737.flightgear.glb` → `plane.obj`): **FlightGear
  FGMEMBERS/737-800 contributors**, GPL-2.0,
  https://github.com/FGMEMBERS/737-800. The original `.glb` and contributing
  AC3D meshes are already checked in under `assets/`; the GPL text is in
  `assets/LICENSE-GPL-2.0.txt`.
- Supercar mesh (`mid-engine-supercar.glb` → `car.obj`): **tevy**, CC0 1.0,
  https://tevy.dev/models/supercar.
- Airbus A320 (`A320_nologo.glb` → `a320.obj`): **AMV Lab**, CC BY 4.0,
  https://github.com/amvlab/aircraft-models.
- Concorde (`Concorde.flightgear.glb` → `concorde.obj`): **FlightGear
  Concorde contributors**, GPL-2.0, https://github.com/FGMEMBERS/Concorde.
- F-16 (`F16.external.glb` → `f16.obj`): **syncopika**, original author
  permission, https://github.com/syncopika/threejs-projects.
- Family sedan, hatchback and SUV: **tevy**, CC0 1.0, https://tevy.dev/models/.
- Road data: sourced from the existing Isleflight `realHighlandRoads` dataset
  and mapped footprints (© OpenStreetMap contributors). Highland heights are
  from the original Mapzen elevation dataset and Natural Earth coastline.

See also [`assets/THIRD-PARTY-MODELS.txt`](../assets/THIRD-PARTY-MODELS.txt).
