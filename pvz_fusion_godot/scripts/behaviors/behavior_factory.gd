class_name BehaviorFactory
extends RefCounted

## Data-driven component factory mapping string behavior/ability IDs from
## res://data/game_data.json to modular EntityBehavior Node instances.


static func create_plant_behavior(behavior_id: String) -> EntityBehavior:
	match behavior_id:
		"shoot_projectile":
			return PlantShootBehavior.new()
		"produce_sun":
			return PlantProduceSunBehavior.new()
		"defensive_wall":
			return PlantDefensiveWallBehavior.new()
		"armed_landmine":
			return PlantArmedLandmineBehavior.new()
		"instant_explode":
			return PlantInstantExplodeBehavior.new()
		"explode_on_death":
			return PlantExplodeOnDeathBehavior.new()
		"cherry_heal":
			return PlantCherryHealBehavior.new()
		"spawn_potato_on_damage":
			return PlantSpawnPotatoOnDamageBehavior.new()
		"sun_on_damage":
			return PlantSunOnDamageBehavior.new()
		"sun_on_spawn":
			return PlantSunOnSpawnBehavior.new()
		"sun_on_death":
			return PlantSunOnDeathBehavior.new()
		"sun_on_explode":
			return PlantSunOnExplodeBehavior.new()
		"spawn_mines_on_explode":
			return PlantSpawnMinesOnExplodeBehavior.new()
		"radial_burst_on_death":
			return PlantRadialBurstBehavior.new()
		"dynamic_attack_rate":
			return PlantDynamicAttackRateBehavior.new()
		"regrow_or_heal":
			return ExtraBehaviors.PlantRegrowBehavior.new()
		"slow_aura":
			return ExtraBehaviors.PlantSlowAuraBehavior.new()
		"explode_on_bite":
			return ExtraBehaviors.PlantExplodeOnBiteBehavior.new()
		"damage_reflect":
			return ExtraBehaviors.PlantDamageReflectBehavior.new()
		"knockback_pulse":
			return ExtraBehaviors.PlantKnockbackPulseBehavior.new()
		"sun_on_hit":
			return ExtraBehaviors.PlantSunOnHitBehavior.new()
		"sun_on_kill":
			return ExtraBehaviors.PlantSunOnKillBehavior.new()
		"chomp_devour":
			return PlantChompBehavior.new()
		_:
			push_warning("BehaviorFactory: unknown plant behavior '%s'." % behavior_id)
			return null


static func create_zombie_ability(ability_id: String) -> EntityBehavior:
	match ability_id:
		"eat_plant":
			return ZombieEatPlantBehavior.new()
		"armor_absorb":
			return ZombieArmorAbsorbBehavior.new()
		"vault_first_plant":
			return ZombieVaultBehavior.new()
		"shoot_projectile":
			return ZombieShootBehavior.new()
		"enrage_on_armor_break":
			return ZombieEnrageBehavior.new()
		"explode_on_death":
			return ExtraBehaviors.ZombieExplodeOnDeathBehavior.new()
		"shield_block":
			return ExtraBehaviors.ZombieShieldBlockBehavior.new()
		"summon_on_death":
			return ExtraBehaviors.ZombieSummonOnDeathBehavior.new()
		"drop_sun_on_death":
			return ExtraBehaviors.ZombieDropSunOnDeathBehavior.new()
		_:
			push_warning("BehaviorFactory: unknown zombie ability '%s'." % ability_id)
			return null
