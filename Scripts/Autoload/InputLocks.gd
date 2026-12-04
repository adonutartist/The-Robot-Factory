extends Node
var _locks: Dictionary = {}

func acquire(reason: StringName) -> void:
	_locks[reason] = true

func release(reason: StringName) -> void:
	_locks.erase(reason)

func is_locked() -> bool:
	return not _locks.is_empty()
