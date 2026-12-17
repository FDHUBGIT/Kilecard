extends Node

const EXTRA_LIFE_COST: int = 3

@onready var points_label: Label = %PointsLabel
@export var hearts : Array[Node]

var points: int = 0
var lives: int = 3
var health_locked: bool = false

func decrease_health() -> void:
	if health_locked:
		return

	lives -= 1
	_refresh_hearts()
	if lives <= 0:
		get_tree().reload_current_scene()
		return

	health_locked = true
	get_tree().create_timer(1.0).timeout.connect(_unlock_health)

func _unlock_health() -> void:
	health_locked = false

func buy_extra_life() -> bool:
	if points < EXTRA_LIFE_COST:
		return false

	var extra_heart: Node = hearts[0].duplicate()
	extra_heart.name = "Heart%d" % (hearts.size() + 1)
	hearts[0].get_parent().add_child(extra_heart)
	hearts.append(extra_heart)
	_resize_hearts_container()
	points -= EXTRA_LIFE_COST
	lives += 1
	_refresh_hearts()
	_update_points_label()
	return true

func get_extra_life_cost() -> int:
	return EXTRA_LIFE_COST

func _refresh_hearts() -> void:
	for index in hearts.size():
		if index < lives:
			hearts[index].show()
		else:
			hearts[index].hide()

func _resize_hearts_container() -> void:
	var hearts_container := hearts[0].get_parent() as HBoxContainer
	var hearts_panel := hearts_container.get_parent() as Control
	var heart_width := (hearts[0] as Control).size.x
	var spacing := hearts_container.get_theme_constant("separation")
	var required_width := hearts.size() * heart_width + (hearts.size() - 1) * spacing
	var container_width := maxf(hearts_container.size.x, required_width)
	var panel_padding := hearts_panel.size.x - hearts_container.size.x

	hearts_container.custom_minimum_size.x = container_width
	hearts_container.offset_left = -container_width / 2.0
	hearts_container.offset_right = container_width / 2.0
	hearts_panel.offset_left = hearts_panel.offset_right - container_width - panel_padding

func add_point() -> void:
	points += 1
	_update_points_label()

func _update_points_label() -> void:
	points_label.text = "Points: " + str(points)
