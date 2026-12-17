extends RigidBody2D

@onready var game_manager = %GameManager
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var body_collision: CollisionShape2D = $CollisionShape2D

const PATROL_SPEED: float = 80.0
const STOMP_TOLERANCE: float = 8.0

var direction: float = 1.0
var collision_radius: float
var defeated: bool = false

func _ready() -> void:
	direction = -1.0 if cos(global_rotation) < 0.0 else 1.0
	collision_radius = (body_collision.shape as CircleShape2D).radius
	can_sleep = false
	lock_rotation = true

func _physics_process(_delta: float) -> void:
	if (_has_ground_below() and not _has_ground_ahead()) or _has_wall_ahead():
		direction *= -1.0

	sprite.flip_h = direction * cos(global_rotation) < 0.0

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var current_velocity := state.linear_velocity
	current_velocity.x = direction * PATROL_SPEED
	state.linear_velocity = current_velocity

func _has_ground_ahead() -> bool:
	return _has_ground_at(direction * (collision_radius - 8.0))

func _has_ground_below() -> bool:
	return _has_ground_at(0.0)

func _has_ground_at(offset_x: float) -> bool:
	var ray_start := body_collision.global_position + Vector2(offset_x, collision_radius * 0.75)
	var ray_end := ray_start + Vector2.DOWN * (collision_radius * 0.5)
	var query := PhysicsRayQueryParameters2D.create(ray_start, ray_end)
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func _has_wall_ahead() -> bool:
	var ray_start := body_collision.global_position + Vector2(direction * (collision_radius - 1.0), 0.0)
	var ray_end := ray_start + Vector2(direction * 12.0, 0.0)
	var query := PhysicsRayQueryParameters2D.create(ray_start, ray_end)
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func _on_area_2d_body_entered(body: Node2D) -> void:
	if defeated or not (body is CharacterBody2D):
		return

	if _was_stomped_by(body):
		defeated = true
		queue_free()
		body.call("jump")
	else:
		game_manager.decrease_health()
		if body.global_position.x > global_position.x:
			body.call("jump_side", 500.0)
		else:
			body.call("jump_side", -500.0)

func _was_stomped_by(body: CharacterBody2D) -> bool:
	var player_collision := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if player_collision == null or player_collision.shape == null:
		return false

	var player_feet := player_collision.to_global(Vector2(0.0, player_collision.shape.get_rect().end.y))
	var enemy_top := body_collision.global_position.y - collision_radius
	return body.velocity.y >= 0.0 and player_feet.y <= enemy_top + STOMP_TOLERANCE
