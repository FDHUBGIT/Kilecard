extends Area2D

@onready var game_manager = %GameManager

func _on_body_entered(body: Node2D) -> void:
	if not (body is CharacterBody2D):
		return

	queue_free()
	game_manager.add_point()
