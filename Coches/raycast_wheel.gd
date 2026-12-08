extends RayCast3D
class_name RaycastWheel

@export_group("Suspension")
@export var spring_strength: float = 5000.0
@export var spring_damping: float = 200.0
@export var suspension_rest_distance: float = 0.5

@export_group("Forces towards ground")
@export var over_extend: float = 0.2

@export_group("Wheel data")
@export var wheel_radius: float = 0.45
@export var is_motor: bool = false
@export var steering: bool = false
@export var tire_turn_speed: float = 2.0
@export var tire_max_turn_degrees: float = 25.0

@export_group("Deceleration")
@export var deceleration: float = 200
@export var motor_deceleration_threshold: float = 0.1

@export_group("Forward traction")
@export var use_projected_vector: bool = false
@export var z_traction: float = 0.05

@export_group("Side traction")
@export var grip_curve: Curve
@export var hand_brake_x_traction: float = 0.01
@export var not_hand_brake_x_traction: float = 0.1
@export var grip_threshold: float = 0.2

var _skid_mark_floor_offset: float = 0.01

var _mesh: Node3D
var _gravity: float
var _is_slipping: bool = false
var _current_x_traction: float

func _ready() -> void:
	enabled = false
	_mesh = $Wheel
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	_current_x_traction = not_hand_brake_x_traction

func calculate_suspension_force(world_velocity: Vector3) -> LocalForce:
	if(!is_colliding()):
		return LocalForce.new()
	
	target_position.y = -(suspension_rest_distance + wheel_radius + over_extend)
	
	var collision_point = get_collision_point()
	var spring_direction_up = global_transform.basis.y
	var spring_length = global_position.distance_to(collision_point) - wheel_radius
	var offset = suspension_rest_distance - spring_length
	
	_mesh.position.y = -spring_length
	
	var spring_force = spring_strength * offset
	
	var relative_velocity = spring_direction_up.dot(world_velocity)
	var spring_damping_force = spring_damping * relative_velocity
	
	var force_vector = (spring_force - spring_damping_force) * get_collision_normal()
	
	var force_apply_point = _mesh.global_position
	
	return LocalForce.new(force_vector, force_apply_point)

func apply_suspension_force():
	if(!is_colliding()):
		return
	
	target_position.y = -(suspension_rest_distance + wheel_radius + over_extend)
	
	var collision_point = get_collision_point()
	var spring_direction_up = global_transform.basis.y
	var spring_length = global_position.distance_to(collision_point) - wheel_radius
	var offset = suspension_rest_distance - spring_length
	
	_mesh.position.y = -spring_length
	
	var spring_force = spring_strength * offset
	
	var world_velocity = _get_point_velocity(collision_point)
	var relative_velocity = spring_direction_up.dot(world_velocity)
	var spring_damping_force = spring_damping * relative_velocity
	
	var force_vector = (spring_force - spring_damping_force) * get_collision_normal()
	
	var force_apply_point = _mesh.global_position
	var force_position_offset = force_apply_point - get_parent().global_position
	
	get_parent().apply_force(force_vector, force_position_offset)

func rotate_wheel(linear_velocity: Vector3, delta_time: float):
	var forward_direction = -global_basis.z
	var car_velocity = forward_direction.dot(linear_velocity)
	_mesh.rotate_x((-car_velocity * delta_time) / wheel_radius)

func calculate_wheel_acceleration(linear_velocity: Vector3, acceleration: float,
motor_input: int, max_speed: float, acceleration_curve: Curve) -> LocalForce:
	if(!is_colliding()):
		return LocalForce.new()
	
	var forward_direction = -global_basis.z
	var car_velocity = forward_direction.dot(linear_velocity)
	var force_apply_point = _mesh.global_position
	
	if(is_motor and motor_input):
		var speed_ratio = car_velocity / max_speed
		var acceleration_curve_ratio = acceleration_curve.sample_baked(speed_ratio)
		var force_vector = forward_direction * acceleration * motor_input * acceleration_curve_ratio
		var projected_force_vector: Vector3 = (force_vector - get_collision_normal() * force_vector.dot(get_collision_normal()))
		
		if(use_projected_vector):
			return LocalForce.new(projected_force_vector, force_apply_point)
		else:
			return LocalForce.new(force_vector, force_apply_point)
	
	#Para que desacelere él
	elif(abs(car_velocity) > motor_deceleration_threshold and !motor_input):
		var drag_force_vector = global_basis.z * deceleration * signf(car_velocity)
		return LocalForce.new(drag_force_vector, force_apply_point)
	
	return LocalForce.new()

func apply_wheel_acceleration(acceleration: float, motor_input: int, max_speed: float, acceleration_curve: Curve):
	var forward_direction = -global_basis.z
	var car_velocity = forward_direction.dot(get_parent().linear_velocity)
	_mesh.rotate_x((-car_velocity * get_parent().get_process_delta_time()) / wheel_radius)
	
	if(!is_colliding()):
		return
	
	var force_apply_point = _mesh.global_position
	var force_position = force_apply_point - get_parent().global_position
	
	if(is_motor and motor_input):
		var speed_ratio = car_velocity / max_speed
		var acceleration_curve_ratio = acceleration_curve.sample_baked(speed_ratio)
		var force_vector = forward_direction * acceleration * motor_input * acceleration_curve_ratio
		var projected_vector: Vector3 = (force_vector - get_collision_normal() * force_vector.dot(get_collision_normal()))
		
		if(use_projected_vector):
			get_parent().apply_force(projected_vector, force_position)
		else:
			get_parent().apply_force(force_vector, force_position)
	
	#Para que desacelere él
	elif(abs(car_velocity) > motor_deceleration_threshold and !motor_input):
		var drag_force_vector = global_basis.z * deceleration * signf(car_velocity)
		get_parent().apply_force(drag_force_vector, force_position)

func update_steering_rotation(delta: float, turn_input: float):
	var turn_value = turn_input * tire_turn_speed
	
	if(turn_value):
		rotation.y = clampf(rotation.y + turn_value * delta, deg_to_rad(-tire_max_turn_degrees),
			deg_to_rad(tire_max_turn_degrees))
	else:
		rotation.y = move_toward(rotation.y, 0, tire_turn_speed * delta)

func update_skid_mark(skid_mark: GPUParticles3D, car_global_basis_z: Vector3):
	if(!is_colliding() && skid_mark.emitting):
		skid_mark.emitting = false
		return
	
	if !_is_slipping && skid_mark.emitting:
		skid_mark.emitting = false
	elif _is_slipping && !skid_mark.emitting:
		skid_mark.emitting = true
	
	skid_mark.global_position = get_collision_point() + Vector3.UP * _skid_mark_floor_offset
	skid_mark.look_at(skid_mark.global_position + car_global_basis_z)

func calculate_wheel_traction(hand_brake: bool, wheel_number: int, tire_velocity: Vector3,
skid_mark: GPUParticles3D, car_weight: float) -> LocalForce:
	var steer_side_direction = global_basis.x
	var steering_x_velocity = steer_side_direction.dot(tire_velocity)
	
	var grip_factor = absf(steering_x_velocity/tire_velocity.length())
	var x_traction = grip_curve.sample_baked(grip_factor)
	
	if !hand_brake && grip_factor < grip_threshold:
		_is_slipping = false
	
	if hand_brake:
		_is_slipping = true
		x_traction = hand_brake_x_traction
	elif _is_slipping:
		x_traction = not_hand_brake_x_traction
	
	var x_force = -steer_side_direction * steering_x_velocity * x_traction * (car_weight / wheel_number)
	
	var local_forward_velocity = -global_basis.z.dot(tire_velocity)
	var z_force = get_parent().global_basis.z * local_forward_velocity * z_traction * (car_weight/wheel_number)
	
	return LocalForce.new(x_force + z_force, _mesh.global_position)

func apply_wheel_traction(hand_brake:bool, wheel_number: int, skid_mark: GPUParticles3D):
	if(!is_colliding()):
		if skid_mark.emitting:
			skid_mark.emitting = false
		return
	
	var steer_side_direction = global_basis.x
	var tire_velocity = _get_point_velocity(_mesh.global_position)
	var steering_x_velocity = steer_side_direction.dot(tire_velocity)
	
	var grip_factor = absf(steering_x_velocity/tire_velocity.length())
	var x_traction = grip_curve.sample_baked(grip_factor)
	
	skid_mark.global_position = get_collision_point() + Vector3.UP * 0.01
	skid_mark.look_at(skid_mark.global_position + get_parent().global_basis.z)
	
	if !hand_brake && grip_factor < 0.2:
		_is_slipping = false
		skid_mark.emitting = false
	
	if hand_brake:
		_is_slipping = true
		x_traction = hand_brake_x_traction
		if !skid_mark.emitting:
			skid_mark.emitting = true
	elif _is_slipping:
		x_traction = not_hand_brake_x_traction
	
	var x_force = -steer_side_direction * steering_x_velocity * x_traction * ((get_parent().mass * _gravity)/wheel_number)
	
	var local_forward_velocity = -global_basis.z.dot(tire_velocity)
	var z_force = get_parent().global_basis.z * local_forward_velocity * z_traction * ((get_parent().mass * _gravity)/wheel_number)
	
	var force_position = _mesh.global_position - get_parent().global_position
	
	get_parent().apply_force(x_force, force_position)
	get_parent().apply_force(z_force, force_position)

func _get_point_velocity(point: Vector3) -> Vector3:
	return get_parent().linear_velocity + get_parent().angular_velocity.cross(point - get_parent().global_position)

func is_steering() -> bool:
	return steering

func get_wheel_mesh() -> Node3D:
	return _mesh
