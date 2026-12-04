# Soul Tether — Spine 2D Animation & Rigging Guide

**Engine:** Godot 4.7 (`spine-godot` 4.2 runtime) · **Frame Rate:** `30 fps`  
**Skeleton Blueprints:** `assets/spine/muscle.spine.json` · `assets/spine/healer.spine.json`  
**Runtime Drivers:** `scripts/characters/spine_visual_driver.gd` (Spine 2D) · `scripts/characters/articulated_visual_driver.gd` (Procedural Articulated Fallback)

---

## 1. Aesthetic Separation & Silhouette Standards

Soul Tether enforces strict visual and kinetic contrast between the two bound protagonists. Never blend Gothic iron heaviness into Healer, nor ethereal levitation into Muscle.

| Parameter | Muscle (`muscle.spine.json`) | Healer (`healer.spine.json`) |
|---|---|---|
| **Aesthetic Lane** | **Dark Fantasy Gothic Ruin** (*Dark Souls* iron, weathered slate, ember highlights, tattered crimson cloak) | **Luminous Illustrated Fantasy** (*Ori* × *Ender Lilies* alabaster silk, celeste trim, glowing cyan/violet spirit ribbon) |
| **Collision Capsule** | `58 px` tall × `32 px` wide (`radius = 16`) | `42 px` tall × `22 px` wide (`radius = 11`) |
| **Spine Origin (`root`)** | `(0, 0)` at ground contact between sabatons | `(0, 0)` at ground contact directly below `hover_root` |
| **Soul Tether Bone** | `soul_anchor` at world `(0, +34)` Spine Y-up → `(0, -34)` Godot Y-down | `soul_anchor` at world `(0, +24)` Spine Y-up → `(0, -24)` Godot Y-down |
| **Motion Philosophy** | Heavy anticipation, deliberate foot-plant dwell, recoil settle, high follow-through inertia | Zero-weight buoyancy, snappy directional leans, continuous sinusoidal secondary waves |
| **Secondary Cloth** | Heavy low-frequency cloak (`cloak_1..3`) with strong gravity pull | Featherlight flowing scarf (`scarf_1..4`) & bell robe (`robe_hem`) |

> **Coordinate Convention:** Spine 4.x uses **Y-up** (`+Y` is skyward). Godot 2D uses **Y-down** (`-Y` is skyward). `spine-godot` flips the Y axis automatically when rendering `SpineSprite` and when querying `bone.get_world_y()`, so authoring `soul_anchor` at `y = +34` (Muscle) and `y = +24` (Healer) maps directly to the `TetherAnchor` Marker2D positions `(0, -34)` and `(0, -24)` in `scenes/characters/muscle.tscn` and `scenes/characters/healer.tscn`.

---

## 2. Skeleton Hierarchies & Secondary Physics

### 2.1 Muscle (`assets/spine/muscle.spine.json` — 16 Bones, 16 Slots)

```text
root (0, 0)
└── hip (0, 24)
    ├── leg_L (-6, 0)         [back armored leg]
    ├── leg_R (+6, 0)         [front armored leg]
    └── torso (0, 2, rot 90)
        ├── soul_anchor (10, -1)   [Soul Tether chest attachment]
        ├── head (20, 0)           [greathelm + additive visor_glow]
        ├── pauldron_L (16, 11)
        │   └── arm_L (4, -1)
        │       └── shield_slot (15, 0)   [tower_shield]
        ├── pauldron_R (16, -11)
        │   └── arm_R (4, 1)
        │       └── weapon_slot (17, 0)   [greatsword]
        └── cloak_1 (16, 9)
            └── cloak_2 (15, 0)
                └── cloak_3 (15, 0)
```

- **Recommended Spine 4.2 Physics Constraint (`cloak_1..3`):** `Inertia = 0.65`, `Strength = 85`, `Damping = 0.72`, `Gravity = -1.6`, `Wind = 0.25`, `Rotate = 1.0`.

### 2.2 Healer (`assets/spine/healer.spine.json` — 14 Bones, 14 Slots)

```text
root (0, 0)
└── hover_root (0, 12)
    ├── robe_hem (0, 2, rot -90)   [billowing bell-robe lower hem]
    └── torso (0, 0, rot 90)
        ├── soul_anchor (12, 0)    [Soul Tether spirit core attachment]
        ├── head (16, 0)           [hooded head + additive spirit_eyes]
        │   └── hood (4, 4)        [trailing pointed cowl tail]
        ├── arm_L (13, 5)          [back casting sleeve]
        ├── arm_R (13, -5)         [front casting sleeve]
        │   └── censer_slot (12, 0) [orbiting spirit censer + additive glow]
        └── scarf_1 (14, 5)
            └── scarf_2 (12, 0)
                └── scarf_3 (12, 0)
                    └── scarf_4 (11, 0)
```

- **Recommended Spine 4.2 Physics Constraint (`scarf_1..4`):** `Inertia = 0.85`, `Strength = 55`, `Damping = 0.45`, `Gravity = -0.30`, `Wind = 0.90`, `Rotate = 1.0`.

---

## 3. Frame Timing Charts (30 fps)

All frame counts below match the exact runtime timings defined in `resources/movement/muscle_movement.tres`, `resources/movement/healer_movement.tres`, `scripts/combat/muscle_combat.gd`, and `scripts/combat/healer_combat.gd`.

### 3.1 Muscle — Frame Timing Chart (13 Animations @ 30 fps)

| Animation | Loop | Total Frames | Duration (s) | Anticipation | Active / Peak | Recovery / Settle | Spine Events (`frame`) | Gameplay Sync Reference |
|---|---:|---:|---:|---|---|---|---|---|
| `idle` | Yes | 60 f | `2.000 s` | `f0–f15` (inhale) | `f15–f30` (chest peak) | `f30–f60` (exhale settle) | — | Neutral heavy breathing |
| `run` | Yes | 23 f | `0.767 s` | `f0–f2` / `f11–f13` (heel strike) | `f3–f10` / `f14–f21` (drive) | `f21–f23` (wrap) | `footstep_heavy` (`f0`, `f11`) | `footstep_cadence = 0.38 s` × 2 |
| `jump` | No | 12 f | `0.400 s` | `f0–f2` (heavy crouch) | `f2–f6` (launch thrust) | `f6–f12` (apex tuck) | — | `jump_velocity = -505` |
| `fall` | Yes | 12 f | `0.400 s` | — | `f0–f12` (braced descent) | — | — | `gravity_fall = 2150` |
| `dodge_startup` | No | 2 f | `0.067 s` | `f0–f2` (shoulder drop) | — | — | — | `dodge_startup = 0.04 s` |
| `dodge_active` | No | 11 f | `0.367 s` | — | `f0–f11` (360° tucked roll) | — | `roll_iframe_start` (`f0`), `roll_iframe_end` (`f8`) | `dodge_duration = 0.42 s`, `iframe = 0.26 s` |
| `dodge_recovery` | No | 5 f | `0.167 s` | — | `f0–f2` (knee plant) | `f2–f5` (rise to stance) | `footstep_heavy` (`f0`) | `dodge_recovery = 0.14 s` |
| `wall_climb` | Yes | 20 f | `0.667 s` | `f0–f3` / `f10–f13` (grip) | `f3–f10` / `f13–f20` (pull) | — | `footstep_heavy` (`f0`, `f10`) | Climbing Gauntlets (`155 px/s`) |
| `attack_light` | No | 12 f | `0.400 s` | `f0–f3` (`0.100 s`) | `f3–f7` (`0.133 s` slash) | `f7–f12` (`0.167 s`) | `hit_active` (`f3`), `hit_end` (`f7`) | `LIGHT_WINDUPS[0]=0.09`, `ACTIVE=0.12`, `REC=0.16` |
| `attack_heavy` | No | 21 f | `0.700 s` | `f0–f8` (`0.267 s` hoist) | `f8–f12` (`0.133 s` slam) | `f12–f21` (`0.300 s` recoil) | `hit_active` (`f8`), `land_shockwave` (`f11`), `hit_end` (`f12`) | `HEAVY_WINDUP=0.26`, `ACTIVE=0.15`, `REC=0.30` |
| `guard` | Yes | 18 f | `0.600 s` | `f0–f2` (lock shield) | `f2–f18` (braced hold) | — | `parry_window` (`f0`) | `PARRY_WINDOW_SECONDS = 0.22 s` |
| `taunt` | No | 22 f | `0.733 s` | `f0–f5` (gather breath) | `f5–f16` (war cry flare) | `f16–f22` (lower blade) | `taunt_roar` (`f6`) | `TAUNT_RADIUS = 360 px` |
| `downed` | Yes | 36 f | `1.200 s` | — | `f0–f36` (kneel on sword) | — | — | Post-Boss 3 bleed-out (`5.0 s`) |

### 3.2 Healer — Frame Timing Chart (12 Animations @ 30 fps)

| Animation | Loop | Total Frames | Duration (s) | Anticipation | Active / Peak | Recovery / Settle | Spine Events (`frame`) | Gameplay Sync Reference |
|---|---:|---:|---:|---|---|---|---|---|
| `idle` | Yes | 54 f | `1.800 s` | `f0–f14` (rise) | `f14–f27` (hover crest) | `f27–f54` (buoyant dip) | — | Serene hover & censer sway |
| `run` | Yes | 12 f | `0.400 s` | — | `f0–f12` (gliding sprint) | — | `footstep_airy` (`f0`, `f6`) | `footstep_cadence = 0.20 s` × 2 |
| `jump` | No | 11 f | `0.367 s` | `f0–f1` (elastic dip) | `f1–f4` (buoyant lift) | `f4–f11` (float apex) | — | `jump_velocity = -565` |
| `fall` | Yes | 14 f | `0.467 s` | — | `f0–f14` (billow descent) | — | — | `max_fall_speed = 540` |
| `dodge_active` | No | 6 f | `0.200 s` | `f0` (instant snap) | `f0–f4` (ghost streak) | `f4–f6` (re-materialize) | `dash_afterimage` (`f0`, `f2`, `f4`) | `dodge_duration = 0.19 s`, `startup = 0.0 s` |
| `wall_slide` | Yes | 12 f | `0.400 s` | — | `f0–f12` (tucked wall graze) | — | — | Capped wall slide (`135 px/s`) |
| `web_swing` | Yes | 16 f | `0.533 s` | — | `f0–f16` (pendulum lean) | — | — | Silk tether arc (`WebAnchor`) |
| `cast_heal` | No | 12 f | `0.400 s` | `f0–f3` (`0.100 s` draw) | `f3–f6` (`0.100 s` flick) | `f6–f12` (`0.200 s` settle) | `cast_release` (`f3`) | Direct Heal (`X` tap) / Self-Heal (`X` hold) |
| `cast_buff` | No | 16 f | `0.533 s` | `f0–f5` (`0.167 s` lift) | `f5–f10` (`0.167 s` bless) | `f10–f16` (`0.200 s`) | `cast_release` (`f5`) | Empower Buff (`Y`, `8.0 s` buff) |
| `cast_shield` | No | 14 f | `0.467 s` | `f0–f4` (`0.133 s` cross) | `f4–f7` (`0.100 s` open) | `f7–f14` (`0.233 s`) | `cast_release` (`f4`) | Spirit Shield / Ward (`L1`) |
| `cast_stasis` | No | 13 f | `0.433 s` | `f0–f3` (`0.100 s` tuck) | `f3–f5` (`0.067 s` pulse) | `f5–f13` (`0.267 s`) | `stasis_burst` (`f3`) | Stasis Push (`R1`, `0 damage`, `220 px`) |
| `channel_resurrect` | Yes | 30 f | `1.000 s` | — | `f0–f30` (levitating ritual) | — | `channel_pulse` (`f0`, `f15`) | Boss 3 Resurrection (`2.2 s` locked channel) |

---

## 4. Spine Mix-Duration Matrices

Set `default_mix_duration` in `SpineVisualDriver` to **`0.12 s`** (Muscle) and **`0.09 s`** (Healer), then configure the explicit overrides below via `SpineAnimationStateData.set_mix(from, to, duration)` so combat snaps remain razor-sharp while locomotion settles feel organic.

### 4.1 Muscle Mix-Duration Matrix (Seconds)

| From \ To | `idle` | `run` | `jump` | `fall` | `dodge_startup` | `dodge_active` | `dodge_recovery` | `wall_climb` | `attack_light` | `attack_heavy` | `guard` | `taunt` | `downed` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **`idle`** | — | `0.12` | `0.05` | `0.10` | `0.03` | `0.03` | `0.10` | `0.08` | `0.04` | `0.06` | `0.05` | `0.08` | `0.14` |
| **`run`** | `0.16` | — | `0.05` | `0.10` | `0.03` | `0.03` | `0.10` | `0.08` | `0.04` | `0.06` | `0.05` | `0.08` | `0.14` |
| **`jump`** | `0.12` | `0.10` | — | `0.14` | `0.04` | `0.04` | `0.10` | `0.06` | `0.05` | `0.07` | `0.06` | `0.10` | `0.12` |
| **`fall`** | `0.08` | `0.08` | `0.05` | — | `0.03` | `0.03` | `0.08` | `0.06` | `0.05` | `0.07` | `0.05` | `0.10` | `0.10` |
| **`dodge_startup`** | `0.06` | `0.06` | `0.04` | `0.06` | — | `0.02` | `0.06` | `0.06` | `0.04` | `0.06` | `0.04` | `0.08` | `0.08` |
| **`dodge_active`** | `0.10` | `0.10` | `0.06` | `0.08` | `0.04` | — | `0.04` | `0.08` | `0.06` | `0.08` | `0.06` | `0.10` | `0.10` |
| **`dodge_recovery`** | `0.16` | `0.14` | `0.06` | `0.10` | `0.04` | `0.04` | — | `0.10` | `0.05` | `0.07` | `0.05` | `0.10` | `0.12` |
| **`wall_climb`** | `0.12` | `0.12` | `0.05` | `0.08` | `0.04` | `0.04` | `0.10` | — | `0.06` | `0.08` | `0.08` | `0.10` | `0.12` |
| **`attack_light`** | `0.14` | `0.12` | `0.06` | `0.10` | `0.03` | `0.03` | `0.08` | `0.10` | `0.05` | `0.06` | `0.05` | `0.10` | `0.12` |
| **`attack_heavy`** | `0.20` | `0.16` | `0.08` | `0.12` | `0.04` | `0.04` | `0.10` | `0.10` | `0.08` | `0.08` | `0.08` | `0.12` | `0.14` |
| **`guard`** | `0.12` | `0.10` | `0.05` | `0.08` | `0.03` | `0.03` | `0.08` | `0.08` | `0.04` | `0.06` | — | `0.08` | `0.12` |
| **`taunt`** | `0.16` | `0.14` | `0.06` | `0.10` | `0.04` | `0.04` | `0.10` | `0.10` | `0.06` | `0.08` | `0.06` | — | `0.14` |
| **`downed`** | `0.22` | `0.20` | `0.12` | `0.14` | `0.10` | `0.10` | `0.16` | `0.16` | `0.14` | `0.16` | `0.14` | `0.18` | — |

### 4.2 Healer Mix-Duration Matrix (Seconds)

| From \ To | `idle` | `run` | `jump` | `fall` | `dodge_active` | `wall_slide` | `web_swing` | `cast_heal` | `cast_buff` | `cast_shield` | `cast_stasis` | `channel_resurrect` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **`idle`** | — | `0.08` | `0.04` | `0.08` | `0.02` | `0.05` | `0.05` | `0.04` | `0.06` | `0.05` | `0.03` | `0.12` |
| **`run`** | `0.12` | — | `0.04` | `0.08` | `0.02` | `0.05` | `0.05` | `0.04` | `0.06` | `0.05` | `0.03` | `0.12` |
| **`jump`** | `0.10` | `0.08` | — | `0.12` | `0.02` | `0.04` | `0.04` | `0.04` | `0.06` | `0.05` | `0.03` | `0.10` |
| **`fall`** | `0.08` | `0.08` | `0.04` | — | `0.02` | `0.04` | `0.04` | `0.04` | `0.06` | `0.05` | `0.03` | `0.10` |
| **`dodge_active`** | `0.08` | `0.06` | `0.04` | `0.06` | — | `0.04` | `0.04` | `0.04` | `0.06` | `0.05` | `0.03` | `0.10` |
| **`wall_slide`** | `0.10` | `0.08` | `0.03` | `0.06` | `0.02` | — | `0.04` | `0.04` | `0.06` | `0.05` | `0.03` | `0.10` |
| **`web_swing`** | `0.10` | `0.08` | `0.04` | `0.06` | `0.02` | `0.04` | — | `0.05` | `0.06` | `0.05` | `0.04` | `0.12` |
| **`cast_*` (all 4)** | `0.12` | `0.09` | `0.04` | `0.08` | `0.02` | `0.05` | `0.05` | `0.04` | `0.06` | `0.05` | `0.03` | `0.10` |
| **`channel_resurrect`** | `0.14` | `0.08` | `0.04` | `0.06` | `0.02` | `0.06` | `0.06` | `0.06` | `0.08` | `0.06` | `0.04` | — |

> **Design Rule:** Transitions **out of** `channel_resurrect` into `run`, `jump`, or `dodge_active` use `0.02–0.08 s` blends so canceling Resurrection to survive a boss swipe feels instantaneous.

---

## 5. Step-by-Step Spine 4.x → Godot 4.7 Import Workflow

This workflow matches `scripts/characters/spine_visual_driver.gd` with **zero changes required** in `CharacterController`, `SoulTether`, `MuscleCombat`, or `HealerCombat`.

### Step 1 — Author & Pack in Spine 4.2 Editor
1. Open Spine `4.2.x` and run **Import Data…** on `assets/spine/muscle.spine.json` (or `healer.spine.json`) to create the working `.spine` project.
2. Assign final painted limb PNGs to the `images/muscle/` or `images/healer/` folder matching the slot attachment names defined in the `default` skin.
3. Optional polish: add Spine 4.2 Physics Constraints on `cloak_1..3` (Muscle) and `scarf_1..4` (Healer) using the parameters in Section 2.
4. Export with **JSON + Texture Packer**:
   - Format: **JSON**, extension **`.spine-json`** (required by `spine-godot` importer), non-essential data unchecked for production builds.
   - Atlas: **Premultiplied Alpha (PMA) = ON**, `Power of two = ON`, `Max size = 2048×2048`, `Filter = Linear`.
   - Output into `assets/spine/exports/muscle/` (`muscle.spine-json`, `muscle.atlas`, `muscle.png`) and `assets/spine/exports/healer/` (`healer.spine-json`, `healer.atlas`, `healer.png`).

### Step 2 — Create `SpineSkeletonDataResource` in Godot 4.7 (`spine-godot`)
1. Open the project in the `spine-godot` 4.7 build; Godot auto-imports `.spine-json` (`SpineSkeletonFileResource`) and `.atlas` (`SpineAtlasResource`).
2. In the FileSystem dock, right-click `assets/spine/exports/muscle/` → **New Resource… → `SpineSkeletonDataResource`** → save as `muscle_skeleton_data.tres`.
3. Assign `Skeleton File Res = muscle.spine-json` and `Atlas Res = muscle.atlas`.
4. Under **Animation Mixes**, add the key mix overrides from Section 4 (or set `Default Mix = 0.12` for Muscle / `0.09` for Healer).
5. Repeat for `healer_skeleton_data.tres`.

### Step 3 — Wire `SpineVisualDriver` on Character Scenes
1. Open `scenes/characters/muscle.tscn` (or `healer.tscn`).
2. Select the `VisualDriver` node and swap its script from `ArticulatedVisualDriver` (or `PlaceholderVisualDriver`) to `res://scripts/characters/spine_visual_driver.gd`.
3. Add a child **`SpineSprite`** node under `VisualDriver` named `SpineSprite` (matching `spine_sprite_path = NodePath("SpineSprite")`), assign `Skeleton Data Res = muscle_skeleton_data.tres` (or `healer_skeleton_data.tres`), and keep `position = Vector2.ZERO` (feet origin).
4. Keep the existing `TetherAnchor` (`Marker2D`) child node as fallback, and verify `tether_bone_name = "soul_anchor"` on `VisualDriver` so `SpineVisualDriver.get_tether_anchor_global_position()` snaps `SoulTether` directly to the animated chest bone every frame.
5. Configure the Inspector `animation_map` and `looping_states` on `SpineVisualDriver`:

**Muscle `SpineVisualDriver` Inspector Settings:**
```gdscript
default_mix_duration = 0.12
tether_bone_name = "soul_anchor"
animation_map = {
	&"idle": "idle",
	&"run": "run",
	&"jump": "jump",
	&"fall": "fall",
	&"dodge_startup": "dodge_startup",
	&"dodge_active": "dodge_active",
	&"dodge_recovery": "dodge_recovery",
	&"wall_climb": "wall_climb",
	&"attack_light": "attack_light",
	&"attack_heavy": "attack_heavy",
	&"guard": "guard",
	&"taunt": "taunt",
	&"downed": "downed",
}
looping_states = [&"idle", &"run", &"fall", &"wall_climb", &"guard", &"downed"]
```

**Healer `SpineVisualDriver` Inspector Settings:**
```gdscript
default_mix_duration = 0.09
tether_bone_name = "soul_anchor"
animation_map = {
	&"idle": "idle",
	&"run": "run",
	&"jump": "jump",
	&"fall": "fall",
	&"dodge_active": "dodge_active",
	&"wall_slide": "wall_slide",
	&"web_swing": "web_swing",
	&"cast_heal": "cast_heal",
	&"cast_buff": "cast_buff",
	&"cast_shield": "cast_shield",
	&"cast_stasis": "cast_stasis",
	&"channel_resurrect": "channel_resurrect",
}
looping_states = [&"idle", &"run", &"fall", &"wall_slide", &"web_swing", &"channel_resurrect"]
```

> **Note on `animation_map` Defaults:** `SpineVisualDriver`'s default dictionary uses `"dodge_start"`, `"dodge"`, and `"dodge_recover"`. Updating `animation_map` in the Inspector as shown above maps directly to the canonical names in `muscle.spine.json` and `healer.spine.json` (`dodge_startup`, `dodge_active`, `dodge_recovery`) without editing driver code.

### Step 4 — Connecting Spine Events & Upper-Body Combat Overlay
- **Spine Event Callbacks:** Connect `SpineSprite.animation_event` to trigger SFX/VFX on exact authored frames (`footstep_heavy`, `hit_active`, `land_shockwave`, `parry_window`, `taunt_roar`, `dash_afterimage`, `cast_release`, `stasis_burst`, `channel_pulse`).
- **Track Layering:** Locomotion runs on **Track `0`** (`animation_track = 0`). One-shot upper-body combat/cast overlays (`attack_light`, `cast_heal`, `cast_buff`, `cast_shield`, `cast_stasis`) can optionally be played on **Track `1`** with `set_empty_animation(1, 0.12)` queued after completion so Healer can cast while gliding mid-air without snapping her lower robe.

---

## 6. Pre-Merge Animation QA Checklist

- [ ] Both `.spine-json` files load with zero missing-bone or missing-attachment warnings in Godot 4.7.
- [ ] Facing flips (`skeleton.set_scale_x(±1.0)`) mirror armor, sword, shield, hood, and scarf cleanly without inverting additive glow layers.
- [ ] `SoulTether` attaches seamlessly to the animated `soul_anchor` bone across idle breathing, heavy stomps, 360° dodge rolls, downed kneels, web swings, and resurrection levitation.
- [ ] Muscle's `attack_light` / `attack_heavy` `hit_active` events align within ±1 frame (`33 ms`) of `MuscleCombat`'s `AttackPhase.ACTIVE` window.
- [ ] Healer's silhouette fits cleanly inside `50 px`-high crawlspaces (`height <= 42 px` in `idle`/`run`) while Muscle's `58 px` silhouette is unmistakably blocked.
- [ ] `ArticulatedVisualDriver` remains 100% functional as a zero-dependency visual rig on vanilla Godot 4.7 builds without the `spine-godot` module compiled in.
