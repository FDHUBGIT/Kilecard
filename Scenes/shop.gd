extends Area2D

@onready var game_manager = %GameManager
@onready var prompt: Label = $Prompt
@onready var shop_overlay: Control = $ShopUI/Overlay
@onready var status_label: Label = $ShopUI/Overlay/Panel/Status
@onready var buy_button: Button = $ShopUI/Overlay/Panel/BuyButton

var player_in_range: bool = false
var shop_open: bool = false

func _ready() -> void:
	
	prompt.hide()
	shop_overlay.hide()
	buy_button.text = "Buy extra life (%d points)" % game_manager.get_extra_life_cost()



	

func _input(event: InputEvent) -> void:
	if shop_open:
		if event.is_action_pressed("interact") or event.is_action_pressed("pause"):
			_close_shop()
			get_viewport().set_input_as_handled()
		return

	if not player_in_range or not event.is_action_pressed("interact"):
		return

	_open_shop()
	get_viewport().set_input_as_handled()

func _open_shop() -> void:
	shop_open = true
	prompt.hide()
	status_label.text = "Points: %d\nLives: %d" % [game_manager.points, game_manager.lives]
	shop_overlay.show()
	get_tree().paused = true

func _close_shop() -> void:
	shop_open = false
	shop_overlay.hide()
	get_tree().paused = false
	if player_in_range:
		prompt.show()

func _on_buy_pressed() -> void:
	if game_manager.buy_extra_life():
		status_label.text = "Life added!\nPoints: %d   Lives: %d" % [game_manager.points, game_manager.lives]
	else:
		status_label.text = "Not enough points.\nYou need %d points." % game_manager.get_extra_life_cost()

func _on_close_pressed() -> void:
	_close_shop()

func _on_body_entered(body: Node2D) -> void:
	if not (body is CharacterBody2D):
		return

	player_in_range = true
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		prompt.text = "Tap ACTION to enter."
	elif OS.is_debug_build():
		prompt.text = "Press F or click ACTION to enter."
	else:
		prompt.text = "Press F to enter the shop."
	prompt.show()
	if body.has_method("set_shop_action_visible"):
		body.call("set_shop_action_visible", true)

func _on_body_exited(body: Node2D) -> void:
	if not (body is CharacterBody2D):
		return

	player_in_range = false
	prompt.hide()
	if body.has_method("set_shop_action_visible"):
		body.call("set_shop_action_visible", false)
