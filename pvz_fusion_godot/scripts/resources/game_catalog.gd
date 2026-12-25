class_name GameCatalog
extends Resource

## Root immutable data catalog aggregating all validated PlantData, ProjectileData,
## FusionRecipe, ZombieData, and LevelData resources.
## Supports single-file .tres snapshotting via ResourceSaver / ResourceLoader.

## External JSON/catalog schema version validated by GameDataLoader.
@export var schema_version: int = 1

## Optional metadata dictionary (source notes, game version reference, extraction status).
@export var metadata: Dictionary = {}

## All plant species (base plants and fused hybrids).
@export var plants: Array[PlantData] = []

## All projectile definitions referenced by plants or zombie abilities.
@export var projectiles: Array[ProjectileData] = []

## All plant fusion recipes.
@export var recipes: Array[FusionRecipe] = []

## All zombie archetypes (standard and hybrid).
@export var zombies: Array[ZombieData] = []

## All level definitions.
@export var levels: Array[LevelData] = []
