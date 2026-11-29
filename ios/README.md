# Leash Walk (iPhone AR)

A cat walks on your real floor. Your real hand holds the leash.

## What you need
- A Mac with **Xcode 16 or newer** (free from the Mac App Store)
- An iPhone XS or newer on iOS 17+, plus its cable (or the same Wi-Fi)
- Your Apple ID (free is fine)

## Install on your iPhone (about 10 minutes the first time)
1. Unzip this folder and double-click **LeashWalk.xcodeproj**. Xcode opens.
2. In the left sidebar click the blue **LeashWalk** icon, then **Signing & Capabilities**.
   - Team: choose your name (click "Add Account…" and sign in with your Apple ID if it's empty).
   - If it complains about the bundle identifier, change `com.adventurefloof.leashwalk` to anything unique, like `com.yourname.leashwalk`.
3. Plug in your iPhone and unlock it. Pick it at the top of the Xcode window (next to the ▶ button).
   - First time only: on the iPhone, go to **Settings → Privacy & Security → Developer Mode**, turn it on, and restart.
4. Press **▶ (Run)**. The first build takes a minute or two.
5. First launch only: if the iPhone says "Untrusted Developer", go to **Settings → General → VPN & Device Management**, tap your Apple ID, and tap **Trust**. Then open Leash Walk.

With a free Apple ID the app stops opening after 7 days. Plug in and press ▶ again to reinstall.
To share it with friends you need the paid Apple Developer account ($99/yr) and TestFlight.

## Playing
- Point the camera at the floor and move the phone slowly. The cat appears once the floor is found.
- Tap **Start walk**. Hold your other hand out in front of the camera in a loose fist. The leash clips to it.
- **Walk with her** when she pulls. Yanking (a fast pull toward you) or dragging her makes her plant or flop.
- **Open your hand over her** and stroke to pet. She purrs, but if you keep going too long she swats.
- **Treat**: tap when she sits and asks (the fish bubble). Too many and she's full.
- **Reel**: tap to lock the leash length, hold to reel her in. When it's free it lets out line and winds back in.
- **Call her**: brings her back in front of you if she's wandered off.
- She stalks butterflies, sniffs flowers, scratches stumps, then stretches. All of those count as "cat moments".
- No hand in view? Drag your finger on the screen and it acts as the leash hand.

## If the project won't open
1. In Xcode: File → New → Project → iOS **App**. Name it `LeashWalk`, Interface **SwiftUI**, Language **Swift**.
2. Delete the `ContentView.swift` and `LeashWalkApp.swift` that Xcode created.
3. Drag all the `.swift` files from this folder's `LeashWalk/` folder into the project and tick "Copy items if needed".
4. Click the project → the target → **Info** tab. Add the key **Privacy - Camera Usage Description** with any text.
5. Set signing as in step 2 above and press ▶.

If Xcode shows a red error, copy the error text (or screenshot it) and send it to Claude to fix.
