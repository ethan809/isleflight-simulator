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

**Physical-iPhone memory fix:** `prepare-game.mjs` starts with the original
website source and builds an iOS-specific copy. It retains all maps, runway
locations, aircraft model files, menus, physics and crash behaviour, but
generates substantially fewer detailed OSM house meshes at startup, uses one
WebGL renderer rather than both WebGL and WebGPU, and loads the chosen real
3D aircraft when needed. Some streets have fewer houses than the desktop
site; this is a deliberate memory-saving tradeoff to avoid a WebKit renderer
crash. The desktop website is untouched. The iPhone defaults to Low graphics
on first launch, and you can change quality in the menu.
If WebKit actually terminates its rendering process, the app automatically
retries once with even lighter OSM scenery. That recovery mode is remembered
for later launches; if it still fails, the app keeps the Reload button visible
instead of endlessly restarting.

The WebView is full-screen and landscape-only. It uses a fixed 1× page zoom
and a device-width viewport, with browser pinch/page zoom switched off so
double-tapping the screen cannot magnify the page like a normal mobile site.
This preserves the site's layout and leaves the game's own camera alone.

There are still platform differences between Chrome and iOS WebKit: GPU
backends, font rasterisation, touch input and performance can vary. iOS uses
the game's existing WebGL fallback if WebGPU is unavailable. Both the website
and app now include optional touch yoke/throttle/rudder/brake controls. Turn
on **📱 Mobile Mode** on the main menu to show them; turn it off for the
unobstructed original view. The **🎮 Show controls / ✕ Hide controls** button
also switches the same setting. Your choice persists between launches.

The local server streams the multi-megabyte game page in 64 KB chunks instead
of sending it all at once. The app keeps a native loading screen visible until
the game's actual menu loads. If loading takes over 20 seconds or WebKit
reports a failure, it offers **Reload game** instead of remaining blue.
The local origin uses a stable port so game settings persist between launches.
The new Home Screen icon is a cyan aircraft over a dark coastal horizon.

### Optional iOS memory capability

`EnhancedMemory.entitlements` contains Apple's *Increased Memory Limit*
(`com.apple.developer.kernel.increased-memory-limit`) and *Extended Virtual
Addressing* (`com.apple.developer.kernel.extended-virtual-addressing`)
entitlements. They are intentionally **not enabled in the default IPA**:
availability depends on device model and signing/provisioning, and an app can
fail to install when its signature claims unsupported entitlements. The first
can raise the native app's memory ceiling on supported devices; the second
expands virtual address space, **not physical RAM**. Neither guarantees more
memory for a separate WebKit web-content process or improves frame rate by
itself. Developers with matching provisioning can set
`CODE_SIGN_ENTITLEMENTS=ios-exact/EnhancedMemory.entitlements` in their signed
Xcode build after verifying both capabilities are supported.

JavaScript JIT execution in `WKWebView` is managed by the operating system;
there is no general-purpose iOS “JIT boost” switch for this app. The macOS
Hardened Runtime `com.apple.security.cs.allow-jit` entitlement is not a
shortcut for speeding up an iPhone WebView.

The previous fully native SceneKit recreation remains in `ios/` as an
experimental alternative. It is **not** the same renderer as the website.

To download: open **GitHub Actions → Build exact iOS website edition**, then
download the latest `IsleflightExact-unsigned-IPA` artifact. Like the other
project's IPA, this is unsigned and must be signed with your own Apple account
using Xcode, AltStore or Sideloadly before installing on a real iPhone.
Its app identifier ends in `.exact`. Do not install the old `ios/` SceneKit
prototype if you want the original website graphics.
