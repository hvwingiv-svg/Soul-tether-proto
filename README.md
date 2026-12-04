# Soul Tether — Prototype (Godot 4.7 + GDScript + Spine-Ready)

A 2D side-scrolling co-op action RPG prototype centered around strict **symbiotic asymmetry**:
- **Muscle (Heavy Armored Knight):** 100% offense, completely incapable of healing or buffing himself. Heavy, deliberate, *Dark Souls*-style armored weight and dodge roll.
- **Healer (Light Airy Support):** 100% healing/support, completely incapable of dealing damage. Small, swift, airy movement and spirit air-dash.
- **Soul Tether:** Visual ethereal bond linking both characters with **no max distance** — fading fainter as they separate (and structured for minor enemy chip damage in Milestone 2+).

---

## Current Milestone: Milestone 1 — Movement, Traversal & Tether Feel

### How to Run
1. Open this folder (`project.godot`) in **Godot 4.7** (with or without the `spine-godot` runtime compiled in).
2. Press **F5** (Play) to launch straight into the **Movement Gym** (`scenes/levels/movement_gym.tscn`).

### Controls

| Action | Player 1 (Keyboard / Pad 0) | Player 2 (Keyboard / Pad 1) |
|---|---|---|
| Move Left / Right | `A` / `D` or Left Stick / D-Pad | `Left` / `Right` or Left Stick / D-Pad |
| Jump (Variable Height) | `Space` / `W` or `A / Cross` | `Right Shift` / `Up` / `Enter` or `A / Cross` |
| Drop Through One-Way | `S + Space` | `Down + Right Shift` |
| Dodge Roll / Airy Dash (i-frames) | `Left Shift` / `K` or `B / RB` | `Right Ctrl` / `/` / `.` or `B / RB` |

**Solo Switch & Tuning Shortcuts**
- `Q` (or touch `SWAP`) — **Switch between Muscle & Healer** anytime (inactive character stays put where you left them; camera glides smoothly to the active character!)
- `Tab` (or touch `2P`) — Toggle optional **2P Local Co-op** mode (both characters controlled simultaneously on one zooming screen)
- `R` (or touch `RST`) — Reset both characters to spawn
- `F1` (or touch `HUD`) — Toggle live **Movement, i-Frame & Touch Tuning Overlay**

> Full Game Design Document: [`docs/GDD.md`](docs/GDD.md)

---

## Android 10-Point Multi-Touch & Edit UI Mode

- **Full 10-Point Multi-Touch:** Every touch control independently tracks its own `finger_index` (`0–9`), allowing simultaneous dual-thumbstick movement/aiming plus multiple face/extra button presses with zero dropped touches.
- **Virtual Gamepad Layout:**
  - **Left Thumbstick (`L`)** — Analog movement + hold down with `A` to drop through one-way platforms
  - **Right Thumbstick (`R`)** — Analog aim / gentle camera look-around (ready for combat/healer targeting)
  - **Face Buttons:** `A` (Jump), `B` (Dodge Roll / Airy Dash with i-frames), `X` (`p1_action_x`), `Y` (`p1_action_y`)
  - **Two Extra Buttons:** `L1` (`p1_aux_1`) and `R1` (`p1_aux_2`)
  - **Quick Touch Utility Buttons:** `AI`, `SWAP`, `RST`, `HUD`
- **Edit UI Mode (Top-Left `EDIT UI` Button):**
  - Tap **`EDIT UI`** at the very top-left corner to unlock **every single GUI element** (both thumbsticks, A/B/X/Y, L1/R1, quick utility buttons, status banner, and tuning overlay).
  - **Move / Relocate:** 1-finger drag any element anywhere on screen.
  - **Resize:** Drag the **cyan bottom-right handle**, **2-finger pinch** on Android, or use the top toolbar **Size** slider (`0.5x – 2.2x`).
  - **Spin / Rotate:** Drag the **amber top handle**, **2-finger twist** on Android, or use the top toolbar **Spin** slider / `-15°` / `0°` / `+15°` controls.
  - **Lock & Save:** Tap **`LOCK UI`** to lock everything back in place and automatically save your custom layout to `user://ui_layout.json`.

---

## Live-Tuning Character Feel (No Code Needed)

Select either profile in the Godot FileSystem dock and tweak values directly in the Inspector:
- [`resources/movement/muscle_movement.tres`](resources/movement/muscle_movement.tres) — Heavy armored knight (speed, accel/decel, jump height, fall gravity, roll startup/i-frames/recovery, footstep cadence, heavy landing shake)
- [`resources/movement/healer_movement.tres`](resources/movement/healer_movement.tres) — Small, light, airy support (snappy run, floatier jump, zero-gravity air-dash & i-frames)

---

## Project Layout

```text
├── project.godot
├── resources/movement/
│   ├── movement_profile.gd        # Inspector-tunable physics & i-frame Resource
│   ├── traversal_abilities.gd     # Item-gated unlock flags (double jump, wall jump/climb, web swing)
│   ├── muscle_movement.tres       # Heavy knight preset
│   └── healer_movement.tres       # Light airy healer preset
├── scripts/
│   ├── core/
│   │   ├── input_manager.gd       # Autoload registering P1/P2 keyboard + dual gamepad + dev actions
│   │   └── prototype_session.gd   # Wires characters, AI, tether, camera, and HUD
│   ├── characters/
│   │   ├── character_controller.gd
│   │   ├── character_visual_driver.gd      # Spine-ready abstract animation bridge
│   │   ├── placeholder_visual_driver.gd    # Milestone 1 procedural knight & healer rigs
│   │   ├── spine_visual_driver.gd          # Drop-in SpineSprite adapter + bone tether anchor
│   │   └── companion_ai.gd
│   ├── tether/soul_tether.gd
│   ├── camera/coop_camera.gd
│   ├── levels/
│   │   ├── gym_backdrop.gd
│   │   └── gym_platform.gd
│   └── ui/movement_hud.gd
└── scenes/
    ├── main.tscn
    ├── characters/ (muscle.tscn, healer.tscn)
    ├── tether/soul_tether.tscn
    └── levels/movement_gym.tscn
```

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for the **Spine 2D integration guide** and upcoming milestones.
