extends Node3D

enum GameState{FREE, DIALOG, PAUSED, CUTSCENE}
var current_game_state := GameState.FREE
signal game_state_changed(new_state: GameState)

var current_scene = null
var _spawnpoints: Dictionary = {}

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	current_scene = get_tree().root.get_child(-1)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("release_camera"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func set_game_state(new_state: GameState) -> void:
	current_game_state = new_state
	game_state_changed.emit(new_state)


func goto_scene(destiny_level: String, spawnpoint_id: String):
	_deferred_goto_scene.call_deferred(destiny_level, spawnpoint_id)

func _deferred_goto_scene(destiny_level: String, spawnpoint_id: String):
	current_scene.free()
	
	var packed = ResourceLoader.load(destiny_level)
	
	current_scene = packed.instantiate()
	
	get_tree().root.add_child(current_scene)
	# SpawnPoints register in _ready() which runs during add_child,
	# so by this line they're already in _spawnpoints
	
	if spawnpoint_id != "" and _spawnpoints.has(spawnpoint_id):
		var _sp = _spawnpoints[spawnpoint_id]
		get_tree().call_group("player", "move_to_position", _sp.global_position, _sp.global_rotation)
	elif spawnpoint_id != "":
		push_warning("SpawnPoint not found: " + spawnpoint_id)
	
	# deprecated -> var door = _search_door(destiny_level, origin_level)
	# if(door != null):
	# 	get_tree().call_group("player", "move_to_position", door.get_destination_position())

#func _search_door(destiny_level: String, origin_level: String) -> Door:
	#var doors = get_tree().get_nodes_in_group("door")
	#for door in doors:
		#if(door.is_your_other_side(destiny_level, origin_level)):
			#return door
	#
	#return null

func register_spawnpoint(id: String, node: Node3D) -> void:
	_spawnpoints[id] = node

func unregister_spawnpoint(id: String) -> void:
	_spawnpoints.erase(id)
