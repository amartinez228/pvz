class_name WaveData
extends Resource

## Immutable wave definition inside LevelData.spawn_timeline.

## 1-based sequential wave number (1..LevelData.wave_count).
@export var wave_index: int = 1

## True when this wave is a flag / huge wave with banner warning and optional flag_wave_delay.
@export var is_flag_wave: bool = false

## Max duration timer in seconds relative to THIS wave's activation before forcing the next wave.
## Value 0.0 means "inherit LevelData.wave_max_interval".
@export var delay_seconds: float = 0.0

## Optional per-wave early-advance remaining-HP ratio override in [0.0, 1.0].
## Exact sentinel value -1.0 means "inherit LevelData.wave_advance_hp_ratio..wave_advance_hp_ratio_max".
@export var hp_advance_threshold: float = -1.0

## Informational / procedural fallback threat points budget for this wave.
@export var points_budget: int = 0

## Explicit ordered spawn entries executed during this wave.
@export var spawns: Array[SpawnEntry] = []


func get_total_zombie_count() -> int:
	var total: int = 0
	for entry: SpawnEntry in spawns:
		if entry != null:
			total += entry.count
	return total
