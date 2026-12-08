extends RigidBody3D
class_name RaycastCar

@export_group("Car")
@export var center_of_mass_on_air = Vector3.DOWN * 0.5

@export_group("Engine")
@export var acceleration_value: float = 600.0
@export var acceleration_curve: Curve
@export var max_speed: float = 20.0

@export_group("Camera")
@export var mouse_sensitivity: float = 0.05
@export var min_pitch: float = -40.0
@export var max_pitch: float = 20.0

@export_group("Skid marks")
@export var skid_marks: Array[GPUParticles3D]

@export_group("Input names")
@export var acceleration: String = "car_accelerate"
@export var deceleration: String = "car_brake"
@export var brake: String = "hand_brake"
@export var right: String = "car_right"
@export var left: String = "car_left"

@onready var phantom_camera: PhantomCamera3D = get_node_or_null("../PhantomCamera3D")

var _wheels: Array[RaycastWheel]

var _dialog_frozen := false

var _motor_input: int = 0
var _turn_input: float = 0
var _hand_brake: bool = false

var _gravity: float

func _ready() -> void:
	_wheels.append($WheelFrontLeft)
	_wheels.append($WheelFrontRight)
	_wheels.append($WheelRearLeft)
	_wheels.append($WheelRearRight)
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	Bichobicho.game_state_changed.connect(_on_game_state_changed)


func _physics_process(delta: float) -> void:
	var is_grounded: bool = false
	var _turn_input = Input.get_axis(right, left)
	
	for i in _wheels.size():
		if _wheels[i].is_colliding() && is_grounded != true:
			is_grounded = true
		
		if _wheels[i].is_steering():
			_wheels[i].update_steering_rotation(delta, _turn_input)
		
		_wheels[i].force_raycast_update()
		
		_wheels[i].rotate_wheel(linear_velocity, delta)
		
		_wheels[i].update_skid_mark(skid_marks[i], global_basis.z)
		
		if(_wheels[i].is_colliding()):
			var world_velocity = _get_point_velocity(_wheels[i].get_collision_point())
			var suspension_local_force = _wheels[i].calculate_suspension_force(world_velocity)
			var suspension_global_force_position = suspension_local_force.get_position() - global_position
			apply_force(suspension_local_force.get_force(), suspension_global_force_position)
			
			var acceleration_local_force = _wheels[i].calculate_wheel_acceleration(linear_velocity,
			acceleration_value, _motor_input, max_speed, acceleration_curve)
			var acceleration_local_force_position = acceleration_local_force.get_position() - global_position
			apply_force(acceleration_local_force.get_force(), acceleration_local_force_position)
			
			
			var tire_velocity = _get_point_velocity(_wheels[i].get_wheel_mesh().global_position)
			var traction_local_force = _wheels[i].calculate_wheel_traction(_hand_brake, _wheel_number(), tire_velocity,
			skid_marks[i], _car_weight())
			var traction_local_force_position = traction_local_force.get_position() - global_position
			apply_force(traction_local_force.get_force(), traction_local_force_position)
			

		#_wheels[i].apply_suspension_force()
		#_wheels[i].apply_wheel_acceleration(acceleration_value, _motor_input, max_speed, acceleration_curve)
		#_wheels[i].apply_wheel_traction(_hand_brake, _wheel_number(), skid_marks[i])
	
	_update_center_of_mass(is_grounded)
	
	if _dialog_frozen:
		linear_velocity = Vector3.ZERO

func _update_center_of_mass(is_grounded: bool):
	if is_grounded && center_of_mass != Vector3.ZERO:
		center_of_mass = Vector3.ZERO
	elif !is_grounded && center_of_mass != center_of_mass_on_air:
		center_of_mass = center_of_mass_on_air

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and phantom_camera:
		var rot = phantom_camera.get_third_person_rotation_degrees()
		rot.x -= event.relative.y * mouse_sensitivity
		rot.x = clampf(rot.x, min_pitch, max_pitch)
		rot.y -= event.relative.x * mouse_sensitivity
		rot.y = wrapf(rot.y, 0.0, 360.0)
		phantom_camera.set_third_person_rotation_degrees(rot)

	if event.is_action_pressed(acceleration):
		_motor_input = 1
	elif event.is_action_released(acceleration):
		_motor_input = 0
	
	if event.is_action_pressed(deceleration):
		_motor_input = -1
	elif event.is_action_released(deceleration):
		_motor_input = 0
	
	if event.is_action_pressed(brake):
		_hand_brake = true
	elif event.is_action_released(brake):
		_hand_brake = false

func _wheel_number() -> int:
	return _wheels.size()

func _get_point_velocity(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - global_position)

func _car_weight() -> float:
	return mass * _gravity

# --- Player interface (shared with all player types) ---
func move_to_position(_pos: Vector3, _rot: Vector3):
	global_position = _pos
	global_rotation = _rot

func _on_game_state_changed(new_state :Bichobicho.GameState) -> void:
	if new_state == Bichobicho.GameState.DIALOG:
		_dialog_frozen = true
	else:
		_dialog_frozen = false
