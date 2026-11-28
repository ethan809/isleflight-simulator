# Isleflight Exact — iPhone edition

This is the **original website game bundled into an iOS app**. It shares
`index.html`, all browser JavaScript and the same licensed `.glb` models,
terrain, airports, road maps, cockpit renderer, physics and crash logic with
the [GitHub Pages version](https://ethan809.github.io/isleflight-simulator/).

The app runs the browser engine in an embedded `WKWebView` using a **private
loopback HTTP server**. That gives local `fetch('assets/model.glb')` requests
an ordinary HTTP origin and permits offline play. Nothing is downloaded at
launch. It is a genuine installable iOS app, but its game engine is web-based
by design so the website and app remain visually and mechanically identical
at the source-code level.

There are still platform differences between Chrome and iOS WebKit: GPU
backends, font rasterisation, touch input and performance can vary. iOS uses
the game's existing WebGL fallback if WebGPU is unavailable. The native app
injects a small touch yoke/throttle/rudder/brake overlay because the website
was built around keyboard/mouse input.

The previous fully native SceneKit recreation remains in `ios/` as an
experimental alternative. It is **not** the same renderer as the website.

To download: open **GitHub Actions → Build exact iOS website edition**, then
download the latest `IsleflightExact-unsigned-IPA` artifact. Like the other
project's IPA, this is unsigned and must be signed with your own Apple account
using Xcode, AltStore or Sideloadly before installing on a real iPhone.
