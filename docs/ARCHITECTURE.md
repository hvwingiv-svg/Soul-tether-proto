# Soul Tether — Architecture & Roadmap

## 1. Spine 2D Integration (`spine-godot`)

Movement physics (`CharacterController`) are 100% decoupled from rendering via `CharacterVisualDriver`:

- **Today (Milestone 1):** `muscle.tscn` and `healer.tscn` use `PlaceholderVisualDriver` so you can immediately feel and tune heavy vs. airy locomotion, dodge rolls, dashes, and i-frames without waiting on art exports.
- **When your Spine exports are ready (`.skel` / `.json` + `.atlas`):**
  1. Open `scenes/characters/muscle.tscn` (or `healer.tscn`).
  2. Swap the `VisualDriver` node's script from `placeholder_visual_driver.gd` to `scripts/characters/spine_visual_driver.gd`.
  3. Add a `SpineSprite` child node named `SpineSprite` and assign your imported `SpineSkeletonDataResource`.
  4. Map your Spine animation clip names in `SpineVisualDriver.animation_map` (`idle`, `run`, `jump`, `fall`, `dodge_startup`, `dodge_active`, `dodge_recovery`, `land`).
  5. Set `tether_bone_name` (e.g., `"chest"` or `"soul_anchor"`) so `SoulTether` snaps directly to that animated Spine bone (falling back to the `TetherAnchor` `Marker2D` if omitted).

> `spine_visual_driver.gd` intentionally avoids a hard compile-time `SpineSprite` class reference so the project compiles cleanly both inside `spine-godot` builds and vanilla Godot 4.7 editors.

---

## 2. Collision Layers & i-Frames

| Layer | Name | Purpose |
|---|---|---|
| 1 | `World` | Solid walls, floors, and ledges |
| 2 | `OneWayPlatform` | Jump-through platforms; temporarily masked out on `Down + Jump` |
| 3 | `Player` | Muscle & Healer bodies (do not block each other) |
| 4 | `Enemy` | Reserved for Milestone 2+ enemies & Soul Tether minor chip damage |
| 5 | `Hitbox` | Reserved for Milestone 2+ damage-dealing attack volumes |
| 6 | `Hurtbox` | Character damage receivers — automatically disabled during dodge/dash i-frames |

---

## 3. Planned Item-Gated Traversal (`TraversalAbilities`)

`resources/movement/traversal_abilities.gd` is already attached to both characters with all unlock flags set to `false` for Milestone 1:

- `has_double_jump` — Unlocked via item
- `has_wall_slide_jump` — Unlocked via item
- `has_wall_climb` — Unlocked via climbing gauntlets item
- `has_web_swing` — Unlocked via web-swinging item

---

## 4. Prototype Roadmap

1. **Milestone 1 (Current):** Asymmetric movement & traversal sandbox (Heavy Muscle vs. Airy Healer, dodge roll / air-dash with i-frames, one-way drop-through, fading Soul Tether, Companion AI, dynamic Co-op Camera).
2. **Milestone 2:** Combat & Symbiosis loop — Muscle melee combo + health pool (zero self-heal/buffs), Healer heals/buffs (strictly zero damage), training enemies, and minor Soul Tether chip damage on enemy contact.
3. **Milestone 3:** Item-gated traversal unlocks (double jump, wall slide/jump, climbing gauntlets, web swinging) & Spine 2D character rigs.
