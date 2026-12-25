class_name DataValidationResult
extends RefCounted

## Structured outcome returned by GameDataLoader parsing & validation routines.

## Populated catalog if parsing succeeded (may be null on catastrophic JSON syntax error).
var catalog: GameCatalog = null

## Blocking schema, type, bounds, or referential integrity errors.
var errors: Array[String] = []

## Non-blocking advisories (e.g. optional future scene paths not yet created in Phase 1).
var warnings: Array[String] = []


func is_valid() -> bool:
	return catalog != null and errors.is_empty()


func add_error(path: String, message: String) -> void:
	errors.append("%s: %s" % [path, message])


func add_warning(path: String, message: String) -> void:
	warnings.append("%s: %s" % [path, message])


func format_summary() -> String:
	return "DataValidationResult(valid=%s, errors=%d, warnings=%d)" % [
		str(is_valid()),
		errors.size(),
		warnings.size(),
	]
