#!/bin/bash
# Creates the BodyPad testing backlog as GitHub issues.
# Needs the GitHub CLI: brew install gh && gh auth login
set -euo pipefail
REPO="bensheridan/body-pad"

gh label create testing --repo "$REPO" --color 1D76DB --description "Needs testing in a real setup" --force
gh label create gesture-conflict --repo "$REPO" --color D93F0B --description "Two gestures may trigger each other" --force
gh label create tuning --repo "$REPO" --color FBCA04 --description "Thresholds or timings may need adjusting" --force

issue() {
  local title="$1" labels="$2" body="$3"
  gh issue create --repo "$REPO" --title "$title" --label "$labels" --body "$body"
}

issue "Verify build: bindings editor, profiles and pause" "testing" "$(cat <<'EOF'
These were written without being compiled. Run `./build.sh` and fix any errors.

**Check**
- [ ] Builds without errors (warnings OK)
- [ ] **Edit…** opens the Bindings window
- [ ] Existing `bindings.json` was migrated into a **Default** profile
- [ ] New / duplicate / rename / delete / reset profile all work, and switching profile is blocked while armed
- [ ] Add / duplicate / delete / drag-reorder bindings; edits save and survive a relaunch
- [ ] **Record** captures keys including modifiers (e.g. Ctrl+A → `CTRL+A`)
- [ ] Bindings list lights up while **disarmed** (preview)
EOF
)"

issue "Lean forward/back is unreliable (2D depth estimate)" "testing,tuning" "$(cat <<'EOF'
`leanForward` is estimated from how much wider the shoulders look than the hips, since a single camera can't see depth.

**Concerns**
- Twisting the torso narrows the shoulders and reads as leaning **back** (S).
- Hip width from Vision is small and noisy.

**Test**
- [ ] Lean forward/back at playing distance: does it reach ±0.12 cleanly?
- [ ] Twist left/right: does S fire by accident?
- [ ] Decide: keep, retune, or disable lean forward/back in favour of walk-in-place.
EOF
)"

issue "Walk in place: sensitivity, stop delay and side effects" "testing,tuning" "$(cat <<'EOF'
Step detector: a step counts when the raised leg switches sides (`legLift` past ±0.10). Walking starts after 2 steps and stops 0.8 s after the last step.

**Test**
- [ ] Do small/natural steps register? Note how far Leg lift swings.
- [ ] Stop delay: does the character overrun? Does a slower pace make movement stutter?
- [ ] Does stepping trigger lean left/right, jump or crouch?
- [ ] Do feet stay in frame at TV distance (falls back to knees if not)?
EOF
)"

issue "Hands together (Tab) firing by accident" "testing,gesture-conflict" "$(cat <<'EOF'
`handsApart < 0.25` sends Tab.

**Seen / suspected**
- Fired repeatedly while holding the laptop.
- May fire as the wrists pass each other when crossing arms to pause.

**Test**
- [ ] Cross arms several times while disarmed – does Hands together light up?
- [ ] Normal play with hands relaxed – any stray Tabs?
- Possible fixes: lower threshold via *Set from pose*, require a short hold, or add an `armsCrossed` condition.
EOF
)"

issue "Single-arm vs both-arms-up: 1/2 may fire before 5" "testing,gesture-conflict" "$(cat <<'EOF'
*Right arm up* (1) requires the left arm down, and vice versa (2). Raising both arms rarely happens perfectly together, so the first arm up may fire 1 or 2 before *Both arms up* (5) triggers.

**Test**
- [ ] Raise both arms quickly 10 times – how often does 1 or 2 fire first?
- Possible fixes: small delay before single-arm taps, or make 5 a different pose.
EOF
)"

issue "Arm out vs arm up overlap on diagonal raises" "testing,gesture-conflict" "$(cat <<'EOF'
*Right arm out* (3) needs `rightArmOut > 0.8` and `rightArmRaise < 0.3`; *Right arm up* (1) needs `rightArmRaise > 0.3`. A diagonal arm may hit one, the other, or both in sequence. Same for left (2/4).

**Test**
- [ ] Raise each arm at 45° – which fires?
- [ ] Sweep from out to up – do both fire?
EOF
)"

issue "Crouch to interact/loot (Ctrl+A) in WoW" "testing,tuning" "$(cat <<'EOF'
Crouch (`hipRise < -0.2`) taps `CTRL+A`, the Interact keybind.

**Test**
- [ ] Ctrl+A reaches WoW and interacts / auto-loots a corpse.
- [ ] Holding A (lean left) while crouching doesn't misbehave.
- [ ] Deep step or leaning forward doesn't read as a crouch.
- [ ] Landing from a jump doesn't trigger a crouch.
EOF
)"

issue "Pause gesture (arms crossed)" "testing" "$(cat <<'EOF'
Cross arms in front of the chest for 1 s to pause/resume while armed. Output stops as soon as the gesture starts.

**Test**
- [ ] Ring appears and fills; PAUSED shows; sound plays.
- [ ] All keys released immediately – including while walking in place.
- [ ] Holding the pose doesn't repeatedly toggle (must uncross first).
- [ ] Resume works the same way.
- [ ] Game pause key (e.g. ESCAPE) is sent on pause and on resume in a game that has pause.
- [ ] Natural poses (hands on hips, arms folded resting) don't pause by accident.
EOF
)"

issue "Set from pose and neutral calibration" "testing" "$(cat <<'EOF'
Calibration now also stores a neutral value for every feature; *Set from pose* places thresholds 70% (on) / 45% (off) of the way from neutral to the captured pose.

**Test**
- [ ] Recalibrate first (older calibrations have no neutral values).
- [ ] Capture a pose for a few bindings – do the resulting thresholds feel right?
- [ ] Capturing a pose too close to neutral shows a warning instead of changing values.
EOF
)"

issue "TV setup: latency, camera and framing" "testing" "$(cat <<'EOF'
**Test**
- [ ] HDMI vs AirPlay mirroring – is AirPlay lag acceptable?
- [ ] Continuity Camera (iPhone) works while AirPlay is active.
- [ ] Best camera position (at the TV) and distance (~2.5–3 m) keeps the whole body in frame with arms raised.
- [ ] fps at that distance; lighting/backlight from windows.
- [ ] Recalibrate at the playing spot.
EOF
)"

issue "Tracking dropouts and stuck keys" "testing" "$(cat <<'EOF'
Held keys are released if tracking is lost for more than 0.3 s; shorter dropouts are ignored.

**Test**
- [ ] Step out of frame while walking – does movement stop within ~0.3 s?
- [ ] Partial occlusion (furniture, another person/dog walking past) – any stuck keys or stray presses?
- [ ] If another person is in frame, does it stick to the right one?
- [ ] Quit / ⌃⌥Space while holding a key – key released?
EOF
)"

echo "Done."
