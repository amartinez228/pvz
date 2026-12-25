class_name SpawnEntry
extends Resource

## Immutable spawn instruction within a single WaveData wave.

## ZombieData.id to spawn.
@export var zombie_id: String = ""

## Number of zombies to spawn for this entry (must be >= 1).
@export var count: int = 1

## Target lane index (0..lane_count-1), or -1 to select a valid lane dynamically at spawn time.
@export var lane: int = -1

## Delay in seconds after the wave starts before the first zombie in this entry spawns.
@export var delay_offset: float = 0.0

## Spacing in seconds between consecutive zombies when count > 1 (0.0 = spawn simultaneously).
@export var spawn_interval: float = 0.0
