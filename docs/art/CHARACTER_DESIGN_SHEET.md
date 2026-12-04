# Soul Tether — Character Design Sheet & Art Bible

**Engine:** Godot 4.7 · **Animation:** Spine 2D (`spine-godot`) · **Primary Display:** Android Mobile (10-Point Multi-Touch) & Desktop
**Asset Directory:** `assets/art/characters/` · **Runtime Bridge:** `scripts/characters/spine_visual_driver.gd`

---

## 1. Aesthetic Lane Purity (Strict Style Separation)

Soul Tether's visual identity hinges on **deliberate contrast** between two unmuddled lanes:

| Aesthetic Lane | Assigned Characters | Material Language | Forbidden Cross-Over |
|---|---|---|---|
| **Gothic Dark Fantasy** (*Dark Souls* × *Hollow Knight*) | **Muscle**, **Iron Shield Bruiser**, **Shadow Stalker**, **The Undying Prelate**, **Prelate Acolyte** | Hammered/weathered steel, rusted iron, pitted bronze, obsidian vestments, torn crimson/plum cloth, burnished cathedral gold, ember/crimson glows | Never give Gothic steel pastel pearlescence, fairy wings, or soft airy gradients |
| **Luminous Spirit Fantasy** (*Ori* × *Ender Lilies*) | **Healer** (and Soul Tether / Spirit VFX) | Pearl-white silk, moon-silver folds, ethereal cyan light ribbons, violet inner shadow, delicate moon-gold filigree, buoyant hovering light | Never give Healer rust, dark iron plates, sharp weapons, blood/crimson accents, or heavy boots |

---

## 2. Silhouette Architecture & Exact Height Ratios

Every character is readable by **pure black silhouette alone** at mobile gameplay zoom (`1.0×`–`1.25×`). All gameplay origins sit at **feet/ground contact (`y = 0`)**.

| Character | Gameplay Height (`body_height` / Capsule) | Width Ratio vs. Height | Silhouette Geometry | Asset File & Dimensions |
|---|---|---|---|---|
| **Muscle** (Heavy Armored Sentinel) | **`58px`** (`CapsuleShape2D r=16, h=58`) | Broad trapezoid (`0.56:1`) | Heavy rectangular blockiness, oversized curved pauldrons, tall greathelm, anchored greatsword & tower shield | `assets/art/characters/muscle_sheet.svg` (`512×256`) |
| **Healer** (Airy Spirit-Mender) | **`42px`** (`CapsuleShape2D r=11, h=42`) | Slender bell (`0.42:1`) | **0.724× Muscle's height** — fits cleanly under **`50px` narrow crawlspaces** Muscle cannot enter; pointed hood, hovering bell cloak, trailing cyan ribbon scarf | `assets/art/characters/healer_sheet.svg` (`512×256`) |
| **Iron Shield Bruiser** | **`66px`** (`body_height = 66.0`) | Hulking fortress (`0.65:1`) | Slightly taller/wider than Muscle; horned greathelm + massive front-facing spiked tower shield telegraphing frontal guard | `assets/art/characters/enemy_shield_bruiser.svg` (`256×256`) |
| **Shadow Stalker** | **`50px`** (`body_height = 50.0`) | Aggressive diagonal triangle | Low forward-crouched void hunter; swept jagged bat-wings + pointed rear hood tail + twin curved daggers | `assets/art/characters/enemy_shadow_stalker.svg` (`256×256`) |
| **Boss 3: The Undying Prelate** | **`88px`** (`body_height = 88.0`) | Towering vertical cathedral spire | **1.52× Muscle's height**; tall pointed mitre crown, floating fractured golden halo, winged gilded pauldrons, towering resurrection staff | `assets/art/characters/boss_undying_prelate.svg` (`320×320`) |
| **Prelate Acolyte** | **`54px`** (`body_height = 54.0`) | Slender devotional pillar | Hooded cultist silhouette carrying a lit triple-taper candelabrum, visibly bound by a golden-violet soul thread | `assets/art/characters/prelate_acolyte.svg` (`192×192`) |

### Key Gameplay Proportion Rules
- **Muscle vs. Healer Ratio (`58px` : `42px` = `1.38 : 1`):** Both sheets (`muscle_sheet.svg` and `healer_sheet.svg`) preserve this exact visual scale ratio in their left-panel full silhouettes (`196px` vs `142px`) so sprite imports maintain consistent pixel density.
- **Tether Anchor Elevation:** Muscle `TetherAnchor` sits at `y = -34px` (`58.6%` of height); Healer `TetherAnchor` sits at `y = -24px` (`57.1%` of height). Both align directly onto each character's chest `soul_anchor` emblem.

---

## 3. Master Hex Color Palettes

### 3.1 Muscle — Heavy Armored Sentinel
| Role | Hex | Usage |
|---|---|---|
| Steel Highlight | `#A6B0C4` | Top bevels on greathelm, pauldrons, chest plastron, sword fuller |
| Weathered Steel Mid | `#758096` / `#586175` | Primary cuirass, greaves, tower shield face |
| Deep Iron Shadow | `#2A303E` / `#141821` | Back limbs, recessed joints, crisp outer ink linework |
| Tattered Cloak Crimson | `#7D303E` / `#52202A` / `#2C1017` | Billowing cape folds and waist tabard |
| Ember Trim & Visor | `#FFB963` / `#F59C42` / `#B85A1E` | Glowing T-visor core (`#FFF2B8` hotspot), belt buckle, shield filigree |
| Oiled Leather | `#4F372C` / `#261914` | Heavy belt, greatsword grip wrap |
| i-Frame / Dodge Tint | `#8CF0FF` (alpha `0.65`) | Matches `SpineVisualDriver.set_invulnerable()` |

### 3.2 Healer — Airy Spirit-Mender
| Role | Hex | Usage |
|---|---|---|
| Pearl Robe Light | `#FFFFFF` / `#E4F2FF` | Primary hooded cowl, outer bell cloak, sleeves |
| Moon-Silver Shade | `#B0D0F0` / `#96BCE3` | Cloak folds, shoulder mantle, crisp cool contour (`#4C6496`) |
| Ethereal Cyan Glow | `#D6FFFF` / `#70EBFA` / `#5AD9F0` | Trailing scarf, cloak hem light trim, spirit eyes, censer flame |
| Spirit Violet Lining | `#B6A0FF` / `#765DC4` / `#4A3685` | Inner hood shadow, under-robe, soul core filigree ring |
| Moon-Gold Filigree | `#FFF7DC` / `#E6CFA0` / `#9E8860` | Ornate crescent spirit censer & suspension chain |

### 3.3 Enemies & Boss 3 Cast
| Character | Primary Body | Deep Shadow | Trim / Accent | Emissive Telegraph |
|---|---|---|---|---|
| **Shield Bruiser** | `#5A6073` / `#353A4A` (Dark Iron) | `#1B1E29` / `#10121A` | `#8A452C` (Rust), `#BDAA88` / `#8C795A` (Tarnished Bronze) | `#FF3B2E` / `#FFD0B8` (Crimson Visor) |
| **Shadow Stalker** | `#4A2A66` / `#29163B` (Void Plum) | `#170E24` / `#090510` | `#9A89C4` / `#DDD4F5` (Shadow Steel Blades) | `#FF243D` / `#FF9EB0` (Crimson Eyes & Razor Edge) |
| **The Undying Prelate** | `#2C1A3D` / `#1A0E26` (Obsidian) | `#0C0612` / `#6B287D` (Royal Plum Stole) | `#FFF2B2` / `#EBBD52` / `#B88225` (Cathedral Gold) | `#FFD966` + `#C25EFF` (Resurrection Gold-Violet) |
| **Prelate Acolyte** | `#331E47` / `#1D102B` (Cultist Cassock) | `#0E0717` | `#F5ECDC` / `#D4C2A3` (Bone Mask), `#B88732` (Brass) | `#FF9E3B` (Candles), `#FFE680` + `#D16BFF` (Binding Thread) |

---

## 4. Spine 2D Bone, Slot & Animation Naming Conventions

All skeletal rigs export to `spine-godot` (`SpineSkeletonDataResource`) and interface cleanly with `scripts/characters/spine_visual_driver.gd`.

### 4.1 Canonical Bone Hierarchy
```text
root                       (Feet origin y=0; flips horizontally via skeleton.set_scale_x)
└── hip                    (Center of mass & squash/stretch / roll pivot)
    ├── torso
    │   └── chest
    │       ├── soul_anchor       <-- REQUIRED: Exact Soul Tether attachment bone
    │       ├── head
    │       │   ├── visor_glow    (Muscle) / hood_tip (Healer)
    │       ├── cape_1            (Secondary physics chain root — cloak or scarf)
    │       │   └── cape_2
    │       │       └── cape_3
    │       ├── shoulder_front
    │       │   └── arm_front_upper
    │       │       └── arm_front_lower
    │       │           └── weapon_slot   <-- Greatsword (Muscle) / Spirit Censer (Healer)
    │       └── shoulder_back
    │           └── arm_back_upper
    │               └── arm_back_lower
    │                   └── shield_slot   <-- Tower Shield (Muscle) / Casting Hand (Healer)
    ├── leg_front_upper
    │   └── leg_front_lower
    └── leg_back_upper
        └── leg_back_lower
```

### 4.2 Required Spine Slot Names (Draw Order: Back → Front)
1. `cape_slot` (weighted across `cape_1`, `cape_2`, `cape_3` for cloak/scarf flow)
2. `arm_back_slot` / `shield_slot` (swaps behind/in front on guard animation)
3. `leg_back_slot`
4. `torso_slot`
5. `soul_core_slot` (attached to `soul_anchor`; additive glow layer on Healer)
6. `leg_front_slot`
7. `head_slot`
8. `pauldron_front_slot` (Muscle) / `mantle_slot` (Healer)
9. `arm_front_slot`
10. `weapon_slot` (supports RPG gear skin swaps: Greatswords/Warhammers for Muscle; Censers/Staves for Healer)

### 4.3 Semantic Animation Map (`SpineVisualDriver.animation_map`)
| Semantic State | Spine Animation Name | Loop | Rig Motion Notes |
|---|---|---|---|
| `idle` | `idle` | Yes | Muscle: grounded slow breathing; Healer: buoyant hover bob |
| `run` | `run` | Yes | Muscle: deliberate heavy stomp cadence; Healer: rapid airy glide |
| `jump` | `jump` | No | Muscle: compressed heavy launch; Healer: upward stretched float |
| `fall` | `fall` | Yes | `cape_1..3` lifts upward; Healer robe flares softly |
| `dodge_startup` | `dodge_start` | No | Muscle: heavy tuck anticipation; Healer: instant lean windup |
| `dodge_active` | `dodge` | No | Muscle: full tucked armored roll; Healer: horizontal ghost dash |
| `dodge_recovery` | `dodge_recover` | No | Muscle: grounded knee-brace recovery; Healer: smooth hover settle |
| `land` | `land` | No | Heavy compression + dust burst (Muscle) vs. soft tap (Healer) |
| Combat / Support | `attack_light_1..3`, `attack_heavy`, `guard`, `parry`, `taunt` (Muscle) · `cast_heal`, `cast_buff`, `cast_shield`, `cast_stasis`, `channel_resurrect` (Healer) | No / Hold | `channel_resurrect` locks Healer feet-planted in glowing elevation pose |

### 4.4 Modular SVG Part Regions (Right Panel of `512×256` Sheets)
- **`muscle_sheet.svg`:** `part_greathelm` (`230,16,56×60`), `part_cuirass` (`296,14,78×80`), `part_pauldrons` (`228,94,64×78`), `part_greaves` (`300,100,82×80`), `part_cloak` (`228,178,86×70`), `part_greatsword` (`392,14,48×228`), `part_tower_shield` (`448,48,58×156`).
- **`healer_sheet.svg`:** `part_hood_cowl` (`222,18,78×66`), `part_layered_cloak` (`314,14,90×114`), `part_soul_core` (`422,18,76×76`), `part_sleeve_hand` (`228,94,66×42`), `part_ethereal_scarf` (`222,142,164×94`), `part_spirit_censer` (`416,108,82×136`).

---

## 5. Visual Readability & Combat Telegraph Rules

1. **Foreground vs. Gothic Backdrop Separation:** Environments stay within dark desaturated values (`#0F121A`–`#2E3545`). **Muscle** maintains crisp `#A6B0C4` steel rim-lights + `#F59C42` amber visor beacon; **Healer** stays bright pearl-cyan (`#E4F2FF` / `#70EBFA`) so both protagonists never vanish on dim phone screens.
2. **Strict Role & Threat Color Coding:**
   - **Warm Amber (`#F59C42`)** = Muscle's visor, heavy armor trim, Ember Shrines, Guard Break sparks.
   - **Cool Cyan + Soft Violet (`#70EBFA` / `#B6A0FF`)** = Healer, Soul Tether, healing/ward/stasis support (strictly 0-damage friendly magic).
   - **Crimson (`#FF243D` / `#FF3B2E`)** = Hostile enemy eyes, visors, and melee lethal windups (`Shield Bruiser`, `Shadow Stalker`).
   - **Cathedral Gold + Corrupted Violet (`#FFD966` / `#C25EFF`)** = Boss 3's **Resurrection Channel** and the Acolyte's binding thread — creating immediate visual continuity when Healer unlocks Resurrection after defeating The Undying Prelate.
3. **Zero Text & Clean Alpha:** All character `.svg` files use transparent backgrounds, explicit `width`/`height`/`viewBox`, zero external URLs, and layered vector gradients (no `feGaussianBlur` filters) for deterministic Godot 4.7 ThorVG rasterization.
