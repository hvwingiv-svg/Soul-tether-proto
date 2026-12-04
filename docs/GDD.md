# Soul Tether — Game Design Document (GDD)

**Engine:** Godot 4.7 (Pure GDScript) · **Animation:** Spine 2D (`spine-godot`)
**Target Platforms:** Android (Primary — 10-Point Multi-Touch) & Desktop (Keyboard + Gamepad)
**Genre:** 2D Side-Scrolling Co-op Action RPG / Seamless Open-World Metroidvania
**Status:** Prototype Milestone 1 Complete → Entering Asymmetric Puzzle & Combat Prototyping

---

## 1. High Concept & Core Pillars

**Soul Tether** is a 2D side-scrolling co-op action RPG and seamless open-world Metroidvania built around **absolute symbiotic asymmetry**. Two souls—an immovable, heavily armored warrior and a fragile, airy spirit-mender—are bound together by a visible ethereal tether. Neither can survive alone:

1. **Absolute Role Asymmetry (The Core Rule):**
   - **Muscle (The Heavy Knight):** 100% offense and physical strength. Can **only deal damage** and interact with heavy world mechanisms. **Completely incapable of healing or buffing himself** (no self-heal skills, no self-buffs, no healing consumables usable by Muscle).
   - **Healer (The Airy Support):** 100% healing, buffing, shielding, and agile utility. Can heal and buff both self and Muscle, but **under no circumstance can deal any damage at all** (strictly 0 damage across all skills and interactions).
2. **Tactile Weight Contrast:** Muscle feels like a deliberate, heavy *Dark Souls* knight (one weighty footstep at a time, heavy dodge roll, high stamina commitment); Healer feels like a small, nimble, buoyant *Hollow Knight* / *Ori* spirit (snappy turns, floatier high jumps, zero-gravity air-dash).
3. **Independent Exploration & Asymmetric Puzzles:** Players are never leashed together. Both characters roam freely across a seamless open-world Metroidvania—even into separate rooms and biomes—solving puzzles that explicitly require Muscle's sheer weight/strength or Healer's small size/agility.
4. **The Soul Tether (Visual Bond + Minor Chip Damage):** An atmospheric, glowing ethereal strand linking Muscle and Healer with **no maximum length**. As the two move farther apart, the tether smoothly fades fainter. If an enemy walks through the tether, it deals **very minor chip damage**—reinforcing the soul link visually without turning the tether into a restrictive physics leash.
5. **Earned Forgiveness (The Boss 3 Resurrection Twist):** Early-game tension is anchored by **strict Shared Death** (either player dying triggers Game Over for both). Just as the players begin feeling the brutality of shared death, **Boss 3** casts a **Resurrection spell** mid-fight—and defeating Boss 3 awards that Resurrection skill to Healer.

---

## 2. World Setting, Tone & Spine 2D Art Direction

### Aesthetic Identity
A fusion of **Dark Fantasy Gothic Ruin** (*Dark Souls* × *Hollow Knight*) and **Luminous Illustrated Fantasy** (*Ori* × *Ender Lilies*):
- **Environments:** Weathered Gothic cathedrals, sunken bone-crypts, ember-lit stone shrines, bioluminescent overgrown sanctuaries, crystalline caverns, and towering web-draped canopies.
- **Visual Contrast:** Heavy muted iron, cracked stone, and deep slate shadows contrasted against vibrant cyan/violet soul-fire, warm shrine embers, and luminous ethereal magic.

### Spine 2D Character Rig Guidelines (`spine-godot`)
Both protagonists are animated as 2D skeletal rigs using **Spine** and driven via `scripts/characters/spine_visual_driver.gd`:
- **Muscle Rig:** Broad armored silhouette, layered pauldrons, heavy cape with physics constraints, deliberate weighty walk cycle (distinct foot-plant frames), heavy tucked armored roll, telegraphed weapon windups, and solid shield-brace posture. Includes a `soul_anchor` chest bone for tether attachment.
- **Healer Rig:** Compact slender silhouette (physically shorter/narrower to fit tight crawlspaces), flowing cloak/scarf with airy secondary motion, gentle hover/gliding locomotion, snappy ghostly air-dash pose, and distinct channeling poses for Heal, Empower, Shield, Stasis Pulse, and Resurrection. Includes a `soul_anchor` chest bone.
- **Zero-Coupling Architecture:** `CharacterController` emits semantic states (`idle`, `run`, `jump`, `fall`, `dodge_startup`, `dodge_active`, `dodge_recovery`, combat/cast states) so Spine animations, mix durations, and skins can be iterated freely without touching physics or combat code.

---

## 3. Play Modes, Camera & Seamless World Exploration

### 3.1 Supported Modes
1. **Online 2-Player Co-op (Primary Experience):**
   - Each player plays on their own device (Android phone/tablet or Desktop) with their own independent camera.
   - Player A controls **Muscle**; Player B controls **Healer**.
   - Both players can roam independently across the **entire seamless open-world Metroidvania**, even splitting into completely different rooms or biomes simultaneously.
2. **Solo Switch Mode (Single-Player & Prototype Testing):**
   - One player controls either **Muscle** or **Healer** and can **switch characters at any time** (`Q` on keyboard / `SWAP` touch button).
   - **Inactive Character Stays Put:** The inactive character does **not** automatically follow you around. They hold their exact position (e.g., standing on a heavy pressure plate, waiting outside a tight tunnel, or holding ground at a choke point), enabling full solo completion of asymmetric puzzles.
   - The camera smoothly glides to whichever character is currently active.
3. **Optional 2P Local Testing Mode:** Supported on desktop via shared keyboard or dual gamepads (`Tab` / `2P` toggle) for rapid local iteration.

### 3.2 Partner Awareness Across Long Distances
Because both characters can separate across rooms/biomes:
- **Always-Visible Partner HUD:** Your partner's HP bar, current status (Normal / Shielded / Downed), and an edge-of-screen directional compass marker keep both players aware of each other even when screens apart.
- **Visual Soul Tether:** Stretches smoothly toward your partner's direction and fades fainter as distance increases (down to a whisper-faint wisp at extreme range, never restricting movement).

---

## 4. Asymmetric Character Specifications

### 4.1 Muscle — The Heavy Armored Sentinel
- **Role:** 100% Damage, Tanking, Aggro Control, Heavy Physical Puzzles.
- **Hard Restriction:** Cannot heal himself, cannot buff himself, cannot use healing items.
- **Movement Profile (`muscle_movement.tres`):** Heavy *Dark Souls* armored weight—deliberate acceleration, heavy footstep cadence, lower committed jump arc, heavy fall gravity with landing micro-shake, grounded armored **Dodge Roll** with startup / i-frames / recovery.
- **Resource:** **Stamina Bar** (Souls-like: consumed by attacks, dodge rolls, and blocking; fast recovery when not blocking or attacking).
- **Core Combat Kit:**
  - `L-Stick`: Deliberate armored movement
  - `A`: Heavy Jump / One-Way Drop-Through (`Down + A`)
  - `B`: Heavy Armored Dodge Roll (with i-frames)
  - `X`: **Light Attack** (deliberate 3-hit melee combo)
  - `Y`: **Heavy / Charged Attack** (high poise damage, breaks enemy shields, smashes cracked stone puzzle walls)
  - `L1`: **Guard / Timed Parry** (mitigates damage or triggers high-reward riposte stagger—essential since Muscle cannot self-heal)
  - `R1`: **Taunt / Battle Cry** (pulls enemy aggro onto Muscle and off Healer)
  - `R-Stick`: Directional swing / heavy throw aiming & subtle camera look

### 4.2 Healer — The Airy Spirit-Mender
- **Role:** 100% Healing, Buffing, Shielding, Zero-Damage Self-Preservation, Agility & Small-Space Puzzles.
- **Hard Restriction:** Deals **strictly 0 damage** under all circumstances.
- **Movement Profile (`healer_movement.tres`):** Small, light, airy silhouette—high run speed, snappy turns, strong air control, higher floatier jump, zero-gravity **Airy Dash** (ground & air) with instant i-frames and ghost afterimages.
- **Resource:** **Independent Mana Bar** (regenerates passively over time + refillable via Mana Flasks and Shrines; no cross-feeding gimmicks) plus crisp skill cooldowns.
- **Core Support Kit:**
  - `L-Stick`: Nimble airy movement
  - `A`: High Buoyant Jump / One-Way Drop-Through (`Down + A`)
  - `B`: Airy Spirit Dash (ground & air, instant i-frames)
  - `X`: **Direct Heal** (aimed via `R-Stick` or auto-tethered toward Muscle; hold to self-heal)
  - `Y`: **Empower Buff** (boosts Muscle's attack damage & speed)
  - `L1`: **Spirit Shield / Ward** (applies a damage-absorbing barrier to Muscle or self)
  - `R1`: **Stasis / Push Pulse** (strictly **0 damage** defensive knockback or brief slow to escape when cornered)
  - **Boss 3 Unlock (Special / Hold Interaction):** **Resurrection Channel** (Healer-only—see Section 5)

---

## 5. Death, Shared Soul Fate & The Boss 3 Resurrection Twist

```mermaid
flowchart TD
    A["Act 1 (Before Boss 3): Either Muscle or Healer hits 0 HP"] --> B["Strict Shared Soul Death"]
    B --> C["Both Souls Shatter -> Respawn Together at Last Shrine"]

    D["Boss 3 Encounter"] --> E["Boss 3 Casts Resurrection Mid-Fight"]
    E --> F["Players Defeat Boss 3 -> Healer Unlocks Resurrection Skill"]

    F --> G{"Who Hits 0 HP?"}
    G -->|"Healer hits 0 HP"| B
    G -->|"Muscle hits 0 HP"| H["Downed Bleed-Out Window (Default 5.0s, Engine Slider Tunable)"]
    H --> I{"Healer Channels Resurrection in Time?"}
    I -->|"Channels to Completion (Locked in Place)"| J["Muscle Revives & Fight Continues!"]
    I -->|"Moves in Any Direction"| K["Channel Canceled!"]
    K --> H
    I -->|"Timer Expires"| B
```

### Resurrection Skill Mechanics (Post-Boss 3)
- **Narrative Payoff:** Players endure strict Shared Death throughout the first stretch of the game. Right as it begins feeling brutally unfair, **Boss 3** revives fallen minions/phases using a Resurrection spell—provoking the exact reaction *"Why can HE revive?!"* Defeating Boss 3 awards that very spell to **Healer**.
- **Channeling Risk:** Casting Resurrection **locks Healer in place** inside a vulnerable channeling animation. Moving in any direction immediately **cancels the channel** so Healer can dodge lethal attacks if needed.
- **Bleed-Out Window:** Muscle remains revivable for **5.0 seconds** (exposed as an Inspector slider, e.g., `resurrect_bleedout_seconds`, alongside `resurrect_channel_seconds`, for effortless engine-side tuning).
- **Protecting Healer Remains Sacred:** Only **Healer** can cast Resurrection. If **Healer** drops to 0 HP, it remains an **instant Shared Death** for both players all the way through endgame.

---

## 6. Asymmetric Metroidvania Traversal & Puzzle Design

Traversal relics are **asymmetric and role-specific**, turning every biome into a true two-perspective Metroidvania puzzle box:

| Character | Base Physical Traits | Item-Gated Traversal Unlocks | Signature Puzzle Interactions |
|---|---|---|---|
| **Muscle** (Heavy / Big) | Heavy armored weight, tall hitbox (`58px`), heavy smash (`Y`) | **Climbing Gauntlets** (sheer stone wall climbing), **Heavy Push/Break Gear** | Depressing **Heavy Iron Weight Plates** (Healer is too light), smashing cracked stone walls, pulling massive iron chains/counterweights, shielding Healer from hazard beams |
| **Healer** (Airy / Small) | Compact hitbox (`42px`), high jump, air-dash | **Double Jump**, **Wall Slide & Wall Jump**, **Web Swinging** | Slipping through **narrow crawlspaces & vents** Muscle can't fit through, crossing **fragile crumble bridges** that snap under Muscle's armor, reaching upper switches/levers to open gates & drop shortcuts for Muscle |

### Example Puzzle Archetypes
1. **Heavy Plate & Small Tunnel (Prototyped in Milestone 1.5):** Muscle stands on a Heavy Iron Pressure Plate to hold open a vault gate → Healer slips through the gate into a narrow 50 px-high crawlspace → Healer triggers an inner switch that permanently unlocks the main gate for Muscle.
2. **Fragile Bridge & Counterweight:** Healer crosses a brittle bridge that would shatter under Muscle, swings across a chasm with Web Swinging, and drops a stone drawbridge for Muscle.
3. **Vertical Split Gauntlet:** Muscle scales a sheer cliff via Climbing Gauntlets while Healer wall-jumps/double-jumps an opposite shaft, triggering synchronized gate levers.

---

## 7. Action-RPG Progression & Economy

Classic **Souls-Metroidvania RPG** progression anchored at **Ember Shrines** (checkpoints & fast-travel hubs):
- **Shared Soul Currency:** Defeated enemies drop Soul Essence into a shared pool (eliminating loot-greed friction in co-op) spent at Shrines.
- **Core Stats (Leveled Independently per Character):**
  - **Muscle:**
    - *Vitality* (Max HP)
    - *Endurance* (Max Stamina, Stamina Regen, Heavy Armor Equip Load)
    - *Strength* (Melee Damage, Guard Break / Poise Damage)
  - **Healer:**
    - *Mind* (Max Mana, Mana Regen)
    - *Spirit* (Heal Output, Empower Buff Strength, Shield Capacity)
    - *Agility* (Movement/Air-Dash Cooldown, Cast Speed)
- **Equippable Gear & Loadouts:**
  - **Muscle:** Heavy Weapons (Greatswords, Warhammers, Halberds), Heavy Armor Sets (Poise / Physical Defense), Shields.
  - **Healer:** Staves/Censers (casting modifiers), Cloaks/Robes (mana & mobility perks), Passive Charms/Relics.
- **Consumables:** Mana Flasks (refilled at Shrines), temporary Buff Incense, Antidotes. **Strict Rule:** Muscle can never equip or consume self-healing items.

---

## 8. Enemy & Boss Design Philosophy

Enemies are specifically designed to test the **Muscle ↔ Healer symbiosis**:
- **Frontline Bruisers / Shield Knights:** High poise and heavy telegraphed swings—require Muscle's heavy attacks, parries, and Healer's shields/heals to trade safely.
- **Flankers / Stalkers:** Actively attempt to dive past Muscle onto Healer—forcing Muscle to use **Taunt (`R1`)** and positioning while Healer uses **Airy Dash (`B`)** and **0-Damage Push/Stasis (`R1`)** to kite.
- **Attrition / Hazard Enemies:** Inflict sustained chip damage or DoT debuffs that Muscle cannot recover from alone, making Healer's presence mandatory.
- **Boss Progression (Act 1 Arc):**
  - **Boss 1 (The Sunken Warden):** Teaches core co-op rhythm—heavy telegraphed cleaves for Muscle to parry/roll + arena shockwaves forcing Healer mobility.
  - **Boss 2 (The Weaver Matriarch):** Splits player spacing across vertical platforms; rewards Healer traversal relic (e.g., Web Swinging / Double Jump).
  - **Boss 3 (The Undying Prelate):** Mid-fight casts a telegraphed **Resurrection Channel** to revive fallen acolytes / second-phase guardian—introducing the Resurrection mechanic directly through gameplay before awarding the **Resurrection Skill** to Healer upon victory.

---

## 9. Controls, Android 10-Point Multi-Touch & Edit UI Mode

- **Full 10-Point Multi-Touch (`scripts/ui/movement_hud.gd`):** Independent `finger_index` (`0–9`) tracking across **Left Thumbstick**, **Right Thumbstick**, **A / B / X / Y** face buttons, **L1 / R1** extra buttons, and quick utility buttons.
- **Top-Left `EDIT UI` Mode (`scripts/ui/editable_hud_element.gd`):** A compact `EDIT UI` toggle pinned at the very top-left corner `(8, 8)` unlocks **every single GUI element** to move/relocate (1-finger drag), resize (cyan handle, 2-finger pinch, or slider), spin/rotate (amber handle, 2-finger twist, or slider), reset individually or globally, and **LOCK** back in place with automatic persistence to `user://ui_layout.json`.
- **Desktop & Gamepad Parity:** Full keyboard + dual-gamepad bindings registered via `scripts/core/input_manager.gd`.

---

## 10. Technical Architecture (Godot 4.7)

- **Engine & Language:** Godot 4.7, pure GDScript, Android Sensor Landscape (`orientation=4`), `canvas_items` + `expand` responsive UI scaling.
- **Online Co-op Networking:** **Host-Client Architecture** via Godot High-Level Multiplayer (`ENetMultiplayerPeer` / `WebRTCMultiplayerPeer`) paired with a lightweight **Room-Code Matchmaking Relay** so Android players on cellular data or Wi-Fi connect via a short room code with zero port-forwarding. Host holds authoritative world/puzzle/boss state and saves progression.
- **Seamless Open-World Streaming:** World divided into interconnected room chunks streamed dynamically around **both** Muscle's and Healer's active coordinates (`DualAnchorChunkLoader`), allowing independent multi-biome exploration in both Online Co-op and Solo Switch modes.
- **Physics Layer Map:**
  - `1: World` · `2: OneWayPlatform` · `3: Player` · `4: Enemy` · `5: Hitbox` · `6: Hurtbox` (disabled during i-frames) · `7: PuzzleTrigger`

---

## 11. Development Milestones

1. **Milestone 1 — Movement, Multi-Touch & Asymmetric Puzzle Sandbox (Current):**
   - Heavy Muscle vs. Airy Healer movement & i-frame dodge roll/dash
   - Fading visual Soul Tether
   - Android 10-point multi-touch + full Edit UI Mode
   - Solo Switch mode (inactive partner stays put; camera tracks active character) + playable Big-Guy Weight Plate & Small-Guy Tunnel puzzles
2. **Milestone 2 — Combat, Healing & Shared Death Loop:**
   - Muscle Stamina + Light/Heavy/Parry/Taunt (`X`/`Y`/`L1`/`R1`)
   - Healer Mana + Direct Heal/Empower/Shield/0-Damage Stasis (`X`/`Y`/`L1`/`R1`)
   - Training enemies, minor Soul Tether enemy chip damage, Shared Death & Shrine respawn
3. **Milestone 3 — Spine 2D Rigs & Item-Gated Traversal:**
   - Swap placeholder drivers to `SpineVisualDriver` with Spine character exports & `soul_anchor` bone
   - Implement Double Jump, Wall Slide/Jump, Climbing Gauntlets, and Web Swinging pickups
4. **Milestone 4 — Online Host-Client Co-op & Seamless Room Streaming:**
   - Room-code relay lobby, independent cameras, partner edge-compass & HP HUD, dual-anchor chunk streaming
5. **Milestone 5 — Vertical Slice (Act 1 through Boss 3 Resurrection Twist):**
   - Shrine RPG stat leveling, equippable gear, Boss 1–3 encounters, and Boss 3 Resurrection skill unlock with tunable bleed-out & channel sliders
