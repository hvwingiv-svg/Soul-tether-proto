class_name MovementProfile
extends Resource
## Inspector-tunable movement physics & feel profile.
## Create separate .tres assets for Muscle (heavy armored knight) and Healer (light airy support)
## so movement feel can be live-tuned without touching controller code.

enum DodgeStyle {
	HEAVY_ROLL, ## Committed armored dodge roll (Dark Souls-inspired weight & recovery)
	AIRY_DASH,  ## Fast, buoyant spirit dash (zero-gravity horizontal burst)
}

@export_group("Identity")
@export var display_name: String = "Character"
@export var weight_class: String = "Medium"

@export_group("Horizontal Walk & Run")
@export_range(80.0, 700.0, 5.0) var max_run_speed: float = 300.0
## Fraction of max_run_speed considered a natural walk vs full run.
@export_range(0.25, 0.85, 0.05) var walk_speed_ratio: float = 0.50
@export_range(200.0, 5000.0, 50.0) var ground_acceleration: float = 1800.0
@export_range(200.0, 5000.0, 50.0) var ground_deceleration: float = 2000.0
@export_range(100.0, 4000.0, 50.0) var air_acceleration: float = 1200.0
@export_range(100.0, 3000.0, 50.0) var air_deceleration: float = 700.0
## Multiplier applied to acceleration when reversing direction on the ground.
@export_range(0.8, 3.0, 0.05) var turn_around_multiplier: float = 1.35

@export_group("Jump & Gravity")
@export_range(-1000.0, -200.0, 5.0) var jump_velocity: float = -520.0
## Velocity Y multiplier applied when jump is released early (variable jump height).
@export_range(0.1, 1.0, 0.05) var jump_cut_multiplier: float = 0.5
@export_range(200.0, 3500.0, 20.0) var gravity_rise: float = 1150.0
@export_range(200.0, 4000.0, 20.0) var gravity_fall: float = 1750.0
@export_range(200.0, 1600.0, 20.0) var max_fall_speed: float = 720.0
@export_range(0.0, 0.30, 0.01) var coyote_time: float = 0.11
@export_range(0.0, 0.30, 0.01) var jump_buffer_time: float = 0.12
## Brief extra hang-time gravity multiplier near the peak of a jump.
@export_range(0.0, 150.0, 5.0) var apex_velocity_threshold: float = 45.0
@export_range(0.3, 1.0, 0.05) var apex_gravity_multiplier: float = 0.72

@export_group("Climbing & Mantle")
## Base vertical climbing speed (pixels/sec).
@export_range(40.0, 320.0, 5.0) var climb_speed: float = 138.0
## Upward burst velocity when executing a BotW-style Climb-Jump lunge.
@export_range(-650.0, -140.0, 10.0) var climb_jump_velocity: float = -360.0
## Duration of the upward Climb-Jump lunge before re-latching onto the wall (seconds).
@export_range(0.10, 0.45, 0.02) var climb_jump_duration: float = 0.24
## Stamina drained per second while actively climbing up or down.
@export_range(0.0, 60.0, 1.0) var climb_stamina_per_sec: float = 16.0
## Stamina cost for a Climb-Jump upward lunge (allows last-gasp jump if > 0 stamina).
@export_range(0.0, 60.0, 1.0) var climb_jump_stamina_cost: float = 28.0
## Stamina drained per second while clinging still on a wall (0 = BotW rest-on-wall).
@export_range(0.0, 20.0, 0.5) var climb_idle_stamina_per_sec: float = 0.0
## Time taken to vault/mantle up and over a ledge top (seconds).
@export_range(0.15, 0.70, 0.02) var mantle_duration: float = 0.36
## Extra stamina recovery delay when stamina is completely depleted (exhausted state).
@export_range(0.3, 3.0, 0.1) var exhausted_regen_delay: float = 1.35

@export_group("Fall Damage")
@export var fall_damage_enabled: bool = true
## Vertical fall distance (pixels) at or above which landing deals fall damage.
@export_range(60.0, 900.0, 10.0) var fall_damage_min_height: float = 260.0
## Base HP damage taken when falling at or above fall_damage_min_height.
@export_range(0.0, 200.0, 1.0) var fall_damage_amount: float = 25.0
## Additional HP damage per 100px fallen beyond fall_damage_min_height (0 = flat damage).
@export_range(0.0, 100.0, 1.0) var fall_damage_per_100px: float = 10.0

@export_group("Dodge / Dash & i-Frames")
@export var dodge_style: DodgeStyle = DodgeStyle.HEAVY_ROLL
@export_range(150.0, 1000.0, 10.0) var dodge_speed: float = 420.0
## Total active travel duration of the roll or dash (seconds).
@export_range(0.08, 0.80, 0.01) var dodge_duration: float = 0.34
## Startup delay before i-frames activate (seconds). 0.0 for instant dash i-frames.
@export_range(0.0, 0.25, 0.01) var dodge_startup: float = 0.03
## Duration of invulnerability frames starting after dodge_startup (seconds).
@export_range(0.05, 0.60, 0.01) var iframe_duration: float = 0.24
## End-lag recovery after travel finishes before full movement/next dodge resumes (seconds).
@export_range(0.0, 0.40, 0.01) var dodge_recovery: float = 0.08
## Cooldown measured from when dodge starts (or finishes) before dodging again.
@export_range(0.1, 2.0, 0.02) var dodge_cooldown: float = 0.48
## Fraction of dodge_speed retained during recovery (0 = planted stop, 0.4 = carry momentum).
@export_range(0.0, 1.0, 0.05) var recovery_speed_retention: float = 0.25
@export var can_air_dodge: bool = false
## Gravity multiplier applied while dodging (0.0 = weightless air dash, 1.0 = grounded roll).
@export_range(0.0, 1.5, 0.05) var dodge_gravity_scale: float = 1.0

@export_group("One-Way Platforms")
@export_range(0.05, 0.50, 0.01) var drop_through_disable_time: float = 0.18

@export_group("Game Feel & Feedback")
## Seconds between heavy/light footstep impulses (used for visual gait cadence & dust).
@export_range(0.10, 0.80, 0.02) var footstep_cadence: float = 0.30
## Vertical impact speed above which landing triggers a heavy thud & camera micro-shake.
@export_range(150.0, 1200.0, 10.0) var heavy_landing_threshold: float = 450.0
@export_range(0.0, 1.0, 0.02) var landing_camera_trauma: float = 0.18
