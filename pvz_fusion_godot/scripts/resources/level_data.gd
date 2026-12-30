class_name LevelData
extends Resource

## Immutable data definition for a playable Adventure or Challenge level.

## 1-based level index (e.g. 1 = Adventure 1-1).
@export var level_number: int = 1

## Initial sun currency granted at level start (PvZ Fusion 4.2 Day Adventure default: 500).
@export var starting_sun: int = 500

## Total number of waves in the level (must match spawn_timeline.size() when timeline is populated).
@export var wave_count: int = 0

## Ordered list of wave definitions comprising this level.
@export var spawn_timeline: Array[WaveData] = []

## Global scaling multiplier applied to wave budget / zombie threat scaling (must be > 0.0).
@export var difficulty_multiplier: float = 1.0

## PlantData IDs unlocked upon clearing this level (or available in progression).
@export var unlocked_plants: Array[String] = []

## Stable string identifier (e.g. "adventure_1_1").
@export var level_id: String = ""

## Player-facing stage title (e.g. "Day 1-1: First Fusions").
@export var display_name: String = ""

## Lawn biome preset key (e.g. "day_lawn", "night_lawn", "pool_lawn").
@export var biome: String = "day_lawn"

## Playable lawn row count (default 5 for Day/Night lawn).
@export var lane_count: int = 5

## Playable lawn column count (default 9).
@export var col_count: int = 9

## Grace period in seconds from level start before Wave 1 activates (PvZ Fusion 4.2: 15.0s).
@export var first_wave_delay: float = 15.0

## Lower bound of dynamic wave-advancement remaining-HP ratio trigger (PvZ Fusion 4.2: 0.40).
## Wave advances early (clamped to wave_early_advance_delay after wave_min_interval) when remaining
## weighted wave HP (body + armor1 + second_armor_hp_weight * armor2) drops below a roll in
## [wave_advance_hp_ratio, wave_advance_hp_ratio_max] of the wave's initial weighted HP.
@export var wave_advance_hp_ratio: float = 0.40

## Upper bound of dynamic wave-advancement remaining-HP ratio trigger (PvZ Fusion 4.2: 0.65).
@export var wave_advance_hp_ratio_max: float = 0.65

## Minimum elapsed seconds in a wave before HP-threshold early advancement can fire (PvZ Fusion 4.2: 4.2s).
@export var wave_min_interval: float = 4.2

## Countdown clamp in seconds once HP-threshold early advancement triggers (PvZ Fusion 4.2: 1.8s).
@export var wave_early_advance_delay: float = 1.8

## Maximum elapsed seconds in a wave before the next wave activates regardless of remaining HP (PvZ Fusion 4.2: 30.0s).
@export var wave_max_interval: float = 30.0

## Additional banner/buildup delay in seconds before a flag (huge) wave spawns (PvZ Fusion 4.2: 5.0s).
@export var flag_wave_delay: float = 5.0

## Interval in seconds between natural sky sun drops (PvZ Fusion 4.2 Day: 7.5s; 0.0 disables sky sun).
@export var sun_drop_interval: float = 7.5

## Weight applied to ZombieData.second_armor_hp in wave HP depletion checks (PvZ Fusion 4.2: 0.2).
@export var second_armor_hp_weight: float = 0.2

## Whitelist of ZombieData IDs allowed to appear in this level (used by preview & procedural waves).
@export var allowed_zombies: Array[String] = []

## Optional 1-based wave indices that guarantee a glowing Plant Food zombie (supports levels > 20 waves).
@export var plant_food_waves: Array[int] = []


func get_wave(one_based_wave_index: int) -> WaveData:
	var idx: int = one_based_wave_index - 1
	if idx < 0 or idx >= spawn_timeline.size():
		return null
	return spawn_timeline[idx]


func get_effective_wave_max_delay(wave: WaveData) -> float:
	if wave != null and wave.delay_seconds > 0.0:
		return wave.delay_seconds
	return wave_max_interval


func get_effective_hp_threshold(wave: WaveData) -> float:
	if wave != null and wave.hp_advance_threshold >= 0.0:
		return wave.hp_advance_threshold
	return wave_advance_hp_ratio


func get_effective_hp_threshold_max(wave: WaveData) -> float:
	if wave != null and wave.hp_advance_threshold >= 0.0:
		return wave.hp_advance_threshold
	return wave_advance_hp_ratio_max
