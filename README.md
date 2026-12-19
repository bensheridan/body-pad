# BodyPad

Play games with your body. BodyPad is a native macOS app that watches you through a camera, tracks your pose with Apple's Vision framework, and turns movements into keyboard input – lean to run, raise an arm to cast, crouch to loot.

Built for World of Warcraft, but it sends ordinary key presses, so it works with any game or app that takes keyboard input.

Everything runs on-device. Video never leaves your Mac.

## Repository layout

| Folder | What |
|---|---|
| `Sources/BodyPad` | BodyPad – the macOS app that turns body movement into keyboard and mouse input |
| `Packages/BodyKit` | Shared body tracking: Vision pose detection, smoothing, body measurements, calibration, step/facing detectors, multi-player tracking |
| `PartyPack` | Party Pack – body-controlled party games for Apple TV (see [PartyPack/README.md](PartyPack/README.md)) |

## Requirements

- macOS 14 (Sonoma) or later, Apple Silicon recommended
- Xcode command line tools (`xcode-select --install`) – Swift 5.9+
- A camera: the built-in webcam works, but an iPhone via **Continuity Camera** is better for full-body framing from 2.5–3 m away
- Optional: an Apple Development signing certificate (any free Apple ID in Xcode) so permissions survive rebuilds

## Build and run

```bash
git clone https://github.com/bensheridan/body-pad.git
cd body-pad
./build.sh            # debug build, then launches the app
./build.sh release    # optimised build
./build.sh debug --no-run
```

`build.sh` compiles the Swift package, wraps it in `build/BodyPad.app` with the required `Info.plist`, signs it, and opens it. If an Apple Development identity is found it signs with that; otherwise it ad-hoc signs (and you'll have to re-grant Accessibility after each rebuild).

You can also open `Package.swift` in Xcode to edit the code.

## Permissions

| Permission | Why | Where |
|---|---|---|
| Camera | Pose tracking | Prompted on first launch |
| Accessibility | Sending key presses to other apps | Click **Grant Accessibility** in the app, then enable BodyPad in System Settings › Privacy & Security › Accessibility |

If key output stops working after a rebuild, remove BodyPad from the Accessibility list with **−** and grant it again – macOS sometimes keeps a stale entry from an older build.

## Using it

1. **Pick a camera** from the dropdown and stand where you'll play, with your whole body in frame.
2. **Calibrate** – stand still, arms by your sides, through the 3-2-1 countdown. This records your neutral stance; all readouts are measured relative to it. Recalibrate if you move the camera or where you stand.
3. **Check the readouts** – the panel shows live values for each body measurement, and the Bindings list lights up green when a gesture is recognised (even while disarmed, so you can practise).
4. **Arm** – press **Arm**, switch to the game during the 3-second countdown, and a "pop" sound means keys are live.
5. **⌃⌥Space** arms/disarms from anywhere, including from inside the game.

Use **Send test keys** to check key output independently of gestures – it types "hello" into the frontmost app.

### Pause

While armed, **cross your arms in front of your chest for 1 second** to pause – a ring fills while you hold it, every key is released, and nothing is sent until you cross your arms again to resume. Starting the gesture already stops output, so it doubles as an emergency stop.

Set a **Game pause key** (e.g. `ESCAPE` or `P`) to also pause the game itself – it's sent on pause and again on resume. Leave it blank for games without pause, like WoW. The gesture can be turned off in the Key output section; the **Pause/Resume** button works either way.

### Safety

All held keys are released when you disarm, quit, recalibrate, or tracking is lost for more than 0.3 s. Shorter dropouts are ignored so movement doesn't stutter.

## Default bindings

| Body | Key | WoW default |
|---|---|---|
| Walk in place | W (hold) | Run |
| Lean back | S (hold) | Backpedal – lean forward → W is still there, switched off |
| Raise left / right knee (hold it up) | ← / → arrow keys (hold) | Turn – not while walking in place; lean-to-turn is still there, switched off |
| Kick left / right leg out to the side | ← / → held 0.5 s | Quick ~90° turn |
| Jump | Space | Jump |
| Right arm up / left arm up | 1 / 2 | Action bar 1 / 2 |
| Right arm out / left arm out | 3 / 4 | Action bar 3 / 4 |
| Both arms up | ` (tap) | Toggle Autorun (set this keybind in WoW) – Back (S) also stops it |
| Hands together | Tab | Target nearest enemy |
| Turn your back to the camera | → held 1 s | 180° turn |
| Crouch | Ctrl+A | Interact (set this keybind in WoW; loots with auto-loot) |

"Left" and "right" always mean **your** left and right.

## Profiles and the bindings editor

Click **Edit…** in the Bindings section to open the editor window.

- **Profiles** – keep a set of bindings per class, character or game. Switch profiles from the main window or the editor (disarm first). The **⋯** menu creates, duplicates, renames, resets and deletes profiles.
- **Bindings** – add, duplicate, delete and drag to reorder. Each binding has a name, a key (type it or click **Record** and press it, modifiers included), hold or tap mode, and a cooldown for taps.
- **Conditions** – pick a body measurement, above/below, and the on/off thresholds. A live bar shows the trigger zone (green), the on line (green), the off line (orange) and where you are right now.
- **Set from pose** – gives you 3 seconds to strike the pose, then sets the thresholds 70% (on) and 45% (off) of the way from your calibrated neutral stance to the pose. Calibrate first so the neutral stance is known.
- Edits apply instantly and save automatically. The bindings list lights up while you hold a pose, even when disarmed, so you can practise safely.

Profiles are stored as JSON in `~/Library/Application Support/BodyPad/profiles/<name>.json` (**⋯ › Open JSON file** to edit by hand, then **⋯ › Reload from disk**). An older single `bindings.json` is carried over as the **Default** profile.

## Mouse look

Mouse look bindings turn a body measurement into continuous mouse movement – for camera control or turning. Find them on the **Mouse look** tab of the bindings editor.

- **Body measurement** – anything from the readouts, measured from your calibrated neutral stance. Two head-look bindings are included but **off by default**: head turn → left/right and head tilt → up/down.
- **Dead zone / Full speed at / Top speed** – no movement inside the dead zone, then speed eases up to the top speed (pixels per second). **Set full speed from pose** captures how far you'll comfortably go.
- **While moving, hold** – holds a mouse button while the axis is outside its dead zone. In WoW, **right button** turns your character with the camera; **left button** orbits the camera only.
- Movement runs on a 120 Hz timer so it stays smooth, and stops immediately when tracking is lost, while paused, mid pause-gesture, or disarmed.

Mouse look needs a calibration that includes neutral values – recalibrate if the editor asks you to. Hand position can be used too: `rightArmOut`/`rightArmRaise` make a joystick out of one arm.

### The Analog profile

A ready-made **Analog** profile turns your character in proportion to how far you lean, instead of the fixed-speed arrow-key turn. It's the default bindings plus a mouse look axis – *lean right/left → mouse left/right, holding the right button* – with arrow-key turning switched off so the two don't fight. Pick it from the profile menu; **⋯ › New from template** recreates it.

Tuning: the dead zone (0.06) is how far you can lean before turning starts, full speed at 0.25, and top speed depends on your WoW mouse sensitivity – adjust *Top speed* to taste.

Key bindings can also click mouse buttons: use `LMB`, `RMB` or `MMB` as the key (modifiers work, e.g. `SHIFT+LMB`).

### Binding format

```json
{
  "name": "Right arm up",
  "key": "1",
  "mode": "tap",
  "cooldown": 0.8,
  "enabled": true,
  "conditions": [
    { "feature": "rightArmRaise", "op": ">", "on": 0.3, "off": 0.15 },
    { "feature": "leftArmRaise",  "op": "<", "on": 0.0, "off": 0.15 }
  ]
}
```

- **key** – a single key (`W`, `SPACE`, `TAB`, `ESCAPE`, `F1`, arrows `LEFT` `RIGHT` `UP` `DOWN`…), a mouse button (`LMB`, `RMB`, `MMB`) or a combo (`CTRL+A`, `SHIFT+1`, `ALT+F`, `CMD+K`).
- **mode** – `hold` keeps the key down while the gesture is held (movement); `tap` presses once when the gesture starts (abilities); `timed` holds the key for `holdDuration` seconds when the gesture starts.
- **cooldown** – minimum seconds between taps / timed presses.
- **holdDuration** – timed only. WoW's keyboard turn rate makes → (or D) for about 1 s a 180° turn; adjust to taste.
- **conditions** – all must pass. Each has hysteresis: with `">"`, it turns on above `on` and stays on until it drops below `off` (and the reverse for `"<"`). This stops keys flickering at the threshold.

### Features

Distance values are in **torso lengths** (shoulders to hips), relative to your calibrated stance.

| Feature | Meaning |
|---|---|
| `leanRight` | + leaning right, − leaning left |
| `leanForward` | + toward the camera, − away (experimental – estimated from shoulder vs hip width; twisting also reads negative) |
| `hipRise` | + jumping, − crouching |
| `leftArmRaise` / `rightArmRaise` | + wrist above shoulder |
| `leftArmOut` / `rightArmOut` | + wrist out to the side |
| `handsApart` | distance between wrists – small means hands together |
| `armsCrossed` | + wrists crossed over in front of the body; −1 when not in front |
| `headYaw` | + head turned to your right, − left |
| `headPitch` | nose height above the shoulders – rises as you look up |
| `facingAway` | 1 while your back is to the camera (face hidden for 0.2 s, body visible), else 0. While it's 1, bindings see only this signal – left/right are mirrored from behind |
| `legLift` | + left leg higher, − right leg higher (ankles, falling back to knees) |
| `stepRate` | alternating steps per second |
| `walking` | 1 while stepping in place, else 0 |

## How it works

```
Camera ─▶ Vision body pose ─▶ One Euro smoothing ─▶ features ─▶ bindings engine ─▶ CGEvent key presses
(AVFoundation)  (19 joints, 2D)     (per joint)       (vs calibration)  (hysteresis, cooldowns)   (frontmost app)
```

Tracking (pose, smoothing, measurements, calibration) lives in **BodyKit**; the app adds:

| File | Role |
|---|---|
| `CameraManager.swift` | Capture session, camera selection, runs pose estimation per frame |
| `Bindings.swift` | Binding model, profile storage, defaults, and the engine that fires keys |
| `BindingsEditor.swift` | Bindings window: profiles, binding detail, conditions, key recorder, pose capture |
| `KeyOutput.swift` | Synthetic keyboard and mouse-button events with modifier support |
| `MouseLook.swift` | Mouse look: axis engine and relative mouse movement |
| `AppModel.swift` | Wires it together: arming, hotkey, calibration flow |
| `ContentView.swift`, `FeaturePanel.swift` | UI: camera preview, skeleton overlay, readouts, bindings |

## Tips

- Use a wired HDMI connection to a TV rather than AirPlay – AirPlay adds noticeable lag on top of tracking.
- Put the camera at the TV so you face both at once.
- Good, even lighting improves tracking; avoid strong backlight from windows behind you.

## Roadmap

- [x] Walk-in-place step detection for forward movement
- [x] In-app bindings editor and profiles
- [x] Arms-crossed pose to pause
- [x] Mouse look / camera control
- [ ] Virtual gamepad for analog movement (needs a DriverKit extension)

## A note on game rules

BodyPad maps one gesture to one key press – it's an unusual input device, like an accessibility controller, not automation. Keep it that way: binding a single gesture to a sequence of actions would count as automation under most games' terms of service.
