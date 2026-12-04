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

@export_group("Horizontal Run")
@export var max_run_speed: float = 300.0
@export var ground_acceleration: float = 1800.0
@export var ground_deceleration: float = 2000.0
@export var air_acceleration: float = 1200.0
@export var air_deceleration: float = 700.0
## Multiplier applied to acceleration when reversing direction on the ground.
@export var turn_around_multiplier: float = 1.35

@export_group("Jump & Gravity")
@export var jump_velocity: float = -520.0
## Velocity Y multiplier applied when jump is released early (variable jump height).
@export_range(0.1, 1.0, 0.05) var jump_cut_multiplier: float = 0.5
@export var gravity_rise: float = 1150.0
@export var gravity_fall: float = 1750.0
@export var max_fall_speed: float = 720.0
@export var coyote_time: float = 0.11
@export var jump_buffer_time: float = 0.12
## Brief extra hang-time gravity multiplier near the peak of a jump.
@export var apex_velocity_threshold: float = 45.0
@export_range(0.3, 1.0, 0.05) var apex_gravity_multiplier: float = 0.72

@export_group("Dodge / Dash & i-Frames")
@export var dodge_style: DodgeStyle = DodgeStyle.HEAVY_ROLL
@export var dodge_speed: float = 420.0
## Total active travel duration of the roll or dash (seconds).
@export var dodge_duration: float = 0.34
## Startup delay before i-frames activate (seconds). 0.0 for instant dash i-frames.
@export var dodge_startup: float = 0.03
## Duration of invulnerability frames starting after dodge_startup (seconds).
@export var iframe_duration: float = 0.24
## End-lag recovery after travel finishes before full movement/next dodge resumes (seconds).
@export var dodge_recovery: float = 0.08
## Cooldown measured from when dodge starts (or finishes) before dodging again.
@export var dodge_cooldown: float = 0.48
## Fraction of dodge_speed retained during recovery (0 = planted stop, 0.4 = carry momentum).
@export_range(0.0, 1.0, 0.05) var recovery_speed_retention: float = 0.25
@export var can_air_dodge: bool = false
## Gravity multiplier applied while dodging (0.0 = weightless air dash, 1.0 = grounded roll).
@export_range(0.0, 1.5, 0.05) var dodge_gravity_scale: float = 1.0

@export_group("One-Way Platforms")
@export var drop_through_disable_time: float = 0.18

@export_group("Game Feel & Feedback")
## Seconds between heavy/light footstep impulses (used for visual gait cadence & dust).
@export var footstep_cadence: float = 0.30
## Vertical impact speed above which landing triggers a heavy thud & camera micro-shake.
@export var heavy_landing_threshold: float = 450.0
@export var landing_camera_trauma: float = 0.18
