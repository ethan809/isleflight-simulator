# Isleflight for iPhone — native Swift iOS game

This is a **native iOS implementation** of Isleflight, separate from the
existing GitHub Pages game. It uses **SwiftUI + SceneKit** (Apple's native
Metal-backed 3D game rendering), not WKWebView or an embedded website.

## What is implemented

- Landscape-oriented main menu: **Fly** or **Drive**.
- Real-time native 3D rendered world around Wick, Scotland.
- 921 map-derived Wick-area Scottish road centerlines converted from the
  existing Isleflight road dataset, with road class widths and lane markings.
- Car simulation with smoothed, speed-sensitive steering, acceleration,
  braking/reverse, road grip and off-road friction.
- Flight simulation with throttle, pitch, roll/banked turns, lift, drag,
  climbing, descent and stall behaviour.
- Multi-touch controls, speed/altitude HUD and three camera angles.
- Low / Medium / High graphics quality selection (Low hides detail meshes,
  reduces render frame rate and disables antialiasing).
- **Nearby peer-to-peer multiplayer:** one iPhone taps Host, another taps
  Join; players share their vehicle positions directly over Apple's
  MultipeerConnectivity and see each other moving in the game. Both devices
  must be nearby, with Bluetooth/Wi-Fi enabled and Local Network access
  allowed. This isn't an internet matchmaking service.
- Imported native OBJ airplane and car meshes, converted from the repository's
  existing 3D assets. Built-in geometry fallback is included.

**Not yet ported:** worldwide scenery, all aircraft/car choices, internet peer-to-peer
multiplayer, and the full browser game's features. This is an honest first
native playable version, not a webpage in an app shell.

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
node ios/tools/remove_unsupported_textures.js
blender -b --python ios/tools/convert_models.py
```

The car's original compressed KTX2 textures are stripped for this simplified
native model; its geometry and material colours remain. These conversion
steps aren't needed to build the checked-in iOS project.

## Attribution

- Aircraft mesh (`B737_nologo.glb` → `plane.obj`): **AMV Lab**, CC BY 4.0,
  https://github.com/amvlab/aircraft-models.
- Supercar mesh (`mid-engine-supercar.glb` → `car.obj`): **tevy**, CC0 1.0,
  https://tevy.dev/models/supercar.
- Road data: sourced from the existing Isleflight `realHighlandRoads` dataset
  (see the root repository for data credits).

See also [`assets/THIRD-PARTY-MODELS.txt`](../assets/THIRD-PARTY-MODELS.txt).
