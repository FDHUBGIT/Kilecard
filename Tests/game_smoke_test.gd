extends SceneTree

const SCENES_TO_CHECK: Array[String] = [
	"res://Scenes/main_menu.tscn",
	"res://Scenes/Levels.tscn",
	"res://Scenes/ChangeLog.tscn",
	"res://Scenes/PreviousChangeLog.tscn",
	"res://Scenes/Level1.tscn",
	"res://Scenes/Level2.tscn",
]
const PLAYER_SCENE: PackedScene = preload("res://Scenes/character_scene.tscn")

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run_checks")

func _run_checks() -> void:
	print("Running KileCard smoke tests...")

	for scene_path in SCENES_TO_CHECK:
		var packed_scene := load(scene_path) as PackedScene
		if packed_scene == null:
			_fail("Could not load %s" % scene_path)
			continue

		var scene_instance := packed_scene.instantiate()
		root.add_child(scene_instance)
		await process_frame
		if scene_path == "res://Scenes/ChangeLog.tscn":
			var changelog_label := scene_instance.get_node("CanvasLayer/Panel/Label") as Label
			var expected_changelog := FileAccess.get_file_as_string("res://Scenes/generated_changelog.txt").strip_edges()
			_check(changelog_label.text == expected_changelog, "Changelog screen displays generated release notes")
			_check(scene_instance.find_child("PreviousVersions", true, false) != null, "Changelog screen links to previous releases")
		if scene_path == "res://Scenes/PreviousChangeLog.tscn":
			var history_label := scene_instance.get_node("CanvasLayer/Panel/ScrollContainer/HistoryText") as Label
			_check(history_label.text.contains("0.0.4") and history_label.text.contains("0.0.3") and history_label.text.contains("0.0.2"), "Previous changelog includes releases down to 0.0.2")
			_check(scene_instance.find_child("BackButton", true, false) != null, "Previous changelog can return to the current release")
		if scene_path == "res://Scenes/Level1.tscn":
			var level_player := scene_instance.find_child("CharacterBody2D", true, false) as CharacterBody2D
			_check(level_player != null, "Level 1 contains the player")
			if level_player != null:
				var shop := scene_instance.find_child("LifeShop", true, false)
				if not _is_smartphone_platform():
					_toggle_desktop_controls(level_player)
				var shop_action := level_player.find_child("ACTIONControl", true, false) as TextureButton
				if shop != null:
					shop.call("_on_body_exited", level_player)
				_check(shop_action != null and not shop_action.visible, "Shop action sprite starts hidden in Level 1")
				_check(shop != null, "Level 1 contains the shop")
				if shop_action != null:
					if shop != null:
						shop.call("_on_body_entered", level_player)
						_check(level_player.is_near_shop and shop_action.visible, "Shop action sprite appears near the vendor")
						shop_action.emit_signal("pressed")
						await process_frame
						_check(shop.get("shop_open") == true, "Action sprite opens the shop")
						if shop.get("shop_open") == true:
							shop.call("_close_shop")
						shop.call("_on_body_exited", level_player)
						_check(not level_player.is_near_shop and not shop_action.visible, "Shop action sprite hides after leaving")
				_test_mushroom_stomp(scene_instance, level_player, "Enemy", 0.0, "upright", 0.0)
				_test_mushroom_stomp(scene_instance, level_player, "Enemy2", PI, "upside down", 100.0)
		elif scene_path == "res://Scenes/Level2.tscn":
			var level_player := scene_instance.find_child("CharacterBody2D", true, false) as CharacterBody2D
			_check(level_player != null, "Level 2 contains the player")
			if level_player != null:
				if not _is_smartphone_platform():
					_toggle_desktop_controls(level_player)
				var shop_action := level_player.find_child("ACTIONControl", true, false) as TextureButton
				_check(shop_action != null and not shop_action.visible, "Shop action sprite stays hidden when no shop is nearby")
		scene_instance.queue_free()
		await process_frame
		print("PASS: loaded %s" % scene_path)

	var player := PLAYER_SCENE.instantiate() as CharacterBody2D
	root.add_child(player)
	await process_frame
	var mobile_controls_exist := player.find_child("MobileControls", true, false) != null
	var is_smartphone := OS.get_name() == "Android" or OS.get_name() == "iOS"
	_check(mobile_controls_exist == is_smartphone, "Touch controls appear automatically only on smartphones")
	if not is_smartphone:
		var toggle_event := InputEventKey.new()
		toggle_event.keycode = KEY_K
		toggle_event.physical_keycode = KEY_K
		toggle_event.pressed = true
		player._unhandled_input(toggle_event)
		var desktop_controls := player.find_child("MobileControls", true, false) as Control
		_check(desktop_controls != null and desktop_controls.visible, "K shows desktop touch controls")
		player._unhandled_input(toggle_event)
		_check(player.mobile_controls_layer != null and not player.mobile_controls_layer.visible, "K hides desktop touch controls")
	var left_control := player.find_child("LEFTControl", true, false) as TextureButton
	if left_control != null:
		left_control.emit_signal("button_down")
		_check(Input.is_action_pressed("left"), "Left touch control presses the movement action")
		left_control.emit_signal("button_up")
		_check(not Input.is_action_pressed("left"), "Left touch control releases the movement action")
	_check_touch_action(player, "RIGHTControl", &"right")
	_check_touch_action(player, "JUMPControl", &"jump")
	var action_button := player.find_child("ACTIONControl", true, false) as TextureButton
	if action_button != null:
		action_button.emit_signal("pressed")
		_check(player.platform_uses == 0, "Action sprite does not use cards away from the shop")

	player.usa_carta_piattaforma()
	_check(player.platform_uses == 1 and is_instance_valid(player.active_platform), "First card use creates a platform")

	var first_platform: Node = player.active_platform
	player.usa_carta_piattaforma()
	_check(player.platform_uses == 1, "Cannot create another platform while one is active")

	first_platform.queue_free()
	await process_frame
	player.usa_carta_piattaforma()
	_check(player.platform_uses == 2 and is_instance_valid(player.active_platform), "Can use the card again after the platform disappears")

	var second_platform: Node = player.active_platform
	second_platform.queue_free()
	await process_frame
	player.usa_carta_piattaforma()
	_check(player.platform_uses == 3 and is_instance_valid(player.active_platform), "Third card use creates a platform")

	var third_platform: Node = player.active_platform
	third_platform.queue_free()
	await process_frame
	player.usa_carta_piattaforma()
	_check(player.platform_uses == 3 and not is_instance_valid(player.active_platform), "Card limit stays at three for the level")

	player.queue_free()
	await process_frame
	if failures == 0:
		print("All smoke tests passed.")
		quit(0)
	else:
		push_error("%d smoke test(s) failed." % failures)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_fail(message)

func _fail(message: String) -> void:
	failures += 1
	push_error("FAIL: %s" % message)

func _check_touch_action(player: CharacterBody2D, control_name: String, action: StringName) -> void:
	var touch_button := player.find_child(control_name, true, false) as TextureButton
	_check(touch_button != null, "%s sprite exists" % control_name)
	if touch_button == null:
		return
	touch_button.emit_signal("button_down")
	_check(Input.is_action_pressed(action), "%s presses its mapped action" % control_name)
	touch_button.emit_signal("button_up")
	_check(not Input.is_action_pressed(action), "%s releases its mapped action" % control_name)

func _toggle_desktop_controls(player: CharacterBody2D) -> void:
	var toggle_event := InputEventKey.new()
	toggle_event.keycode = KEY_K
	toggle_event.physical_keycode = KEY_K
	toggle_event.pressed = true
	player._unhandled_input(toggle_event)

func _is_smartphone_platform() -> bool:
	return OS.get_name() == "Android" or OS.get_name() == "iOS"

func _test_mushroom_stomp(level: Node, player: CharacterBody2D, enemy_name: String, enemy_rotation: float, orientation: String, vertical_speed: float) -> void:
	var enemy := level.find_child(enemy_name, true, false) as RigidBody2D
	if enemy == null:
		_fail("Missing %s mushroom for stomp test" % orientation)
		return

	var enemy_collision := enemy.get_node("CollisionShape2D") as CollisionShape2D
	var enemy_circle := enemy_collision.shape as CircleShape2D
	var player_collision := player.get_node("CollisionShape2D") as CollisionShape2D
	if enemy_circle == null or player_collision.shape == null:
		_fail("Invalid collision shapes for %s mushroom stomp test" % orientation)
		return

	enemy.set_physics_process(false)
	enemy.freeze = true
	enemy.lock_rotation = false
	enemy.global_rotation = enemy_rotation
	var player_feet_offset := player_collision.to_global(Vector2(0.0, player_collision.shape.get_rect().end.y)).y - player.global_position.y
	var enemy_top := enemy_collision.global_position.y - enemy_circle.radius
	player.global_position = Vector2(enemy.global_position.x, enemy_top - player_feet_offset)
	player.velocity = Vector2(0.0, vertical_speed)
	enemy.call("_on_area_2d_body_entered", player)
	_check(enemy.get("defeated") == true, "Stomping %s mushroom defeats it" % orientation)
