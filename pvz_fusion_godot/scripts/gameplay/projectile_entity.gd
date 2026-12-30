class_name ProjectileEntity
extends Node2D

## Visual Node2D wrapper tracking a LaneSimulator projectile in world coordinates.

var entity_id: int = -1
var projectile_id: String = ""
var projectile_data: ProjectileData = null
var faction: int = LaneSimulator.Faction.ALLY
var source_plant_id: int = -1
var vel_cell: Vector2 = Vector2.ZERO
var visual_y_offset: float = -24.0
var visual: ProjectileVisual = null


func setup(
	p_entity_id: int,
	p_data: ProjectileData,
	p_faction: int,
	p_source_plant_id: int,
	p_vel_cell: Vector2,
	p_world_pos: Vector2,
	p_visual_y_offset: float = -24.0
) -> void:
	entity_id = p_entity_id
	projectile_data = p_data
	projectile_id = p_data.id
	faction = p_faction
	source_plant_id = p_source_plant_id
	vel_cell = p_vel_cell
	visual_y_offset = p_visual_y_offset
	position = p_world_pos + Vector2(0.0, visual_y_offset)
	name = "Proj_%s_%d" % [p_data.id, p_entity_id]

	visual = ProjectileVisual.new()
	visual.name = "Visual"
	add_child(visual)
	var faction_str: String = "PLANT" if faction == LaneSimulator.Faction.ALLY else "ZOMBIE"
	var dir_x: float = vel_cell.x if absf(vel_cell.y) <= 0.01 else 1.0
	visual.setup(projectile_id, faction_str, dir_x)

	if absf(vel_cell.y) > 0.01:
		rotation = vel_cell.angle()


func sync_world_position(world_pos: Vector2) -> void:
	position = world_pos + Vector2(0.0, visual_y_offset)
