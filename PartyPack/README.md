# Party Pack

Body-controlled party games for Apple TV. Your iPhone is the camera; your body is the controller. Built on [BodyKit](../Packages/BodyKit), the tracking engine shared with BodyPad.

**Status: technical spike.** One mini-game (Body Pong) plus a camera/players check screen, to prove out the iPhone camera on tvOS, two-player tracking and latency on a real TV.

## Requirements

- Apple TV 4K (2nd generation or later), tvOS 17+
- iPhone with iOS 17+ (Continuity Camera), mounted **landscape** under or near the TV
- Both signed in with Apple IDs that use two-factor authentication
- Xcode 15.3+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Real devices only – the simulator has no camera

## Build

```bash
cd PartyPack
xcodegen               # creates PartyPack.xcodeproj from project.yml
open PartyPack.xcodeproj
```

In Xcode: select the **PartyPack** target › Signing & Capabilities › choose your Team. Pair your Apple TV (Window › Devices and Simulators – on the Apple TV, Settings › Remotes and Devices › Remote App and Devices), pick it as the run destination, and Run.

Re-run `xcodegen` after adding or removing source files.

## Playing

1. On first launch, allow camera access and pick your iPhone in the Continuity Camera picker.
2. **Camera & players** – check both players are tracked. Stand side by side about 3 m back: Player 1 (orange) on the left, Player 2 (cyan) on the right of the dashed line.
3. **Present Catch** – Santa drops presents (+10), stars (+25) and coal (−5). Catch with your hands; 60-second rounds that speed up. Raise both hands to start and to play again. Two players get their own scores plus a team total.
4. **Santa Mirror** – the camera as a festive mirror: a Santa hat on everyone in view (any number of people), falling snow, a Christmas frame. Raise both hands to become a reindeer with antlers and a glowing red nose.
5. **Christmas Shapes** – a Christmas shape (star, tree, snowman, angel, candle, candy cane, antlers, snowflake) grows towards you; copy it like a mirror. Live match meters; your best match in the last moment ("Hold it!") earns up to three stars. Eight shapes per game, getting quicker.
6. **Snowball Dodge** – things fly out of the TV at you. Boxes in your colour stop beside your head – lean the way the arrow points. Snowballs come at your head – lean either way, squat, or smash them with a hand (+15). Presents arrive within arm's reach – grab them (+15). Logs roll under your LEFT or RIGHT foot – lift that leg. Garlands are for everyone – squat. Targeted shots alternate between players so you never lean into each other. +10 per dodge, −5 per splat; 60-second rounds that speed up.
7. **Reindeer Race** – run on the spot to gallop (speed follows your step rate), jump to clear the chimneys (hit one and you stumble). Two lanes; playing alone, you race Rudolph. 120 m, fastest time wins.
8. **Body Pong** – move your hand up and down to move your paddle. Playing solo, the computer takes the right paddle; a second player can step in at any time. First to 7; raise both hands to play again.
9. Press **Menu/Back** on the remote to return home.

## How it works

| File | Role |
|---|---|
| `CaptureManager.swift` | Continuity Camera capture; Center Stage off, ultra-wide lens preferred; runs Vision on every frame |
| `GameModel.swift` | Camera connection, two-player tracking (`PlayerTracker`), fps and latency |
| `PongScene.swift` | Body Pong in SpriteKit |
| `PresentCatchScene.swift` | Present Catch in SpriteKit |
| `SantaMirrorView.swift` | Santa Mirror: hats, antlers, snow and frame drawn over the camera |
| `ChristmasShapesScene.swift` | Christmas Shapes: target poses, pose matching by limb angles, scoring |
| `ReindeerRaceScene.swift` | Reindeer Race: step-rate running, hip-rise jumps, chimneys, Rudolph |
| `SnowballDodgeScene.swift` | Snowball Dodge: pseudo-3D obstacles, lean/squat stance, hit judging |
| `ElfNode.swift` | The players as cartoon elves in their own colour, following the tracked joints |
| `SnowyLane.swift`, `DodgeObstacleNode.swift` | Snowball Dodge's moving scenery and obstacles |
| `RooftopLane.swift`, `ReindeerNode.swift` | Reindeer Race's scrolling rooftops, progress bar and galloping reindeer |
| `ShapesStage.swift` | Christmas Shapes' forest clearing and gingerbread figure |
| `SleighNode.swift` | Present Catch's Santa, sleigh and Rudolph |
| `IcyCourt.swift` | Body Pong's frozen lake |
| `SceneEffects.swift` | Snow bursts and the panel behind messages |
| `Art.swift` | Pictures drawn in code and reused as textures (no image files) |
| `LabelOutline.swift` | Outlined text that stays readable over the elves |
| `PlayerCutoutNode.swift` | Shows the players cut out of the camera inside a SpriteKit scene |
| `SoundFX.swift` | Bell-like game sounds synthesised in code (no audio files) |
| `PlayersView.swift` | Camera preview with both skeletons |
| `HomeView.swift`, `PartyPackApp.swift` | Menu and navigation |
| `MenuArt.swift` | The menu's card pictures, posed from the games' own characters and scenery |
| `Assets.xcassets` | App icon (three layers) and Top Shelf pictures |

In **Present Catch**, **Christmas Shapes**, **Snowball Dodge** and **Body Pong** each player appears as an elf (`ElfNode`).

**Present Catch** and **Snowball Dodge** can show the real players instead (off for now – see `cutoutScreens` in `PartyPackApp.swift`): Vision person segmentation cuts everyone out of the camera image each frame (`CaptureManager.makeCutout`), shown by `PlayerCutoutNode` with a soft shadow. It only runs on those screens, because it costs extra processing.

Players are assigned by **side of the screen**, not identity, so they never swap as long as each stays on their own half.

## Spike checklist

- [ ] Continuity Camera picker appears and the iPhone connects
- [ ] Center Stage stays off (frame doesn't pan or zoom)
- [ ] Both players tracked at ~3 m; whole bodies in frame (ultra-wide used?)
- [ ] fps (aim 30) and camera→pose latency on screen
- [ ] Body Pong feels responsive enough – total delay including the TV
- [ ] A third person walking behind doesn't steal a slot
