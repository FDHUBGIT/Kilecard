extends CharacterBody2D

const SPEED = 400.0
const JUMP_VELOCITY = -900.0
const MAX_PLATFORM_USES: int = 3
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12
const GROUND_ACCELERATION: float = 1800.0
const AIR_ACCELERATION: float = 900.0
const GROUND_DECELERATION: float = 2200.0
const AIR_DECELERATION: float = 600.0
const INVENTORY_SLOT_COUNT: int = 4
const LEFT_BUTTON_TEXTURE: Texture2D = preload("res://Assets/Free/Menu/Buttons/Previous.png")
const RIGHT_BUTTON_TEXTURE: Texture2D = preload("res://Assets/Free/Menu/Buttons/Next.png")
const JUMP_BUTTON_TEXTURE: Texture2D = preload("res://Assets/Free/Menu/Buttons/Play.png")
const ACTION_BUTTON_TEXTURE: Texture2D = preload("res://Assets/Free/Menu/Buttons/Settings.png")
@onready var sprite_2d: AnimatedSprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@export var particle : PackedScene

const PIATTAFORMA_SCENE: PackedScene = preload("res://Scenes/piattaforma_temporanea.tscn")

var jump_count: int = 0
var platform_uses: int = 0
var active_platform: Node
var card_message_timer: Timer
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var selected_card_slot: int = 0
var inventory_slots: Array[PanelContainer] = []
var inventory_labels: Array[Label] = []
var mobile_gameplay_controls: Control
var mobile_controls_layer: CanvasLayer
var mobile_pause_button: Button
var mobile_action_button: TextureButton
var is_near_shop: bool = false

func _ready() -> void:
	card_message_timer = Timer.new()
	card_message_timer.one_shot = true
	card_message_timer.wait_time = 1.5
	add_child(card_message_timer)
	card_message_timer.timeout.connect(_update_inventory_ui)
	_build_inventory_ui()
	_build_mobile_controls()

func jump() -> void:
	velocity.y = JUMP_VELOCITY
	
func jump_side(x: float) -> void:
	velocity.y = JUMP_VELOCITY
	velocity.x = x

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_K and not _is_smartphone():
			_toggle_desktop_touch_controls()
			get_viewport().set_input_as_handled()
			return

		match event.physical_keycode:
			KEY_1:
				_select_card_slot(0)
			KEY_2:
				_select_card_slot(1)
			KEY_3:
				_select_card_slot(2)
			KEY_4:
				_select_card_slot(3)

	if event.is_action_pressed("usa_carta"):
		_use_selected_card()
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if is_on_floor():
		jump_count = 0
		coyote_timer = COYOTE_TIME
	else:
		coyote_timer = maxf(coyote_timer - delta, 0.0)
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		jump_buffer_timer = maxf(jump_buffer_timer - delta, 0.0)

	if jump_buffer_timer > 0.0 and (coyote_timer > 0.0 or jump_count < 2):
		velocity.y = JUMP_VELOCITY
		jump_buffer_timer = 0.0
		jump_count += 1
		coyote_timer = 0.0
		if jump_count == 2:
			spawn_particle()

	var direction := Input.get_axis("left", "right")
	if direction:
		var acceleration := GROUND_ACCELERATION if is_on_floor() else AIR_ACCELERATION
		velocity.x = move_toward(velocity.x, direction * SPEED, acceleration * delta)
	else:
		var deceleration := GROUND_DECELERATION if is_on_floor() else AIR_DECELERATION
		velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)

	move_and_slide()
	
	sprite_2d.flip_h = velocity.x < 0

	var next_animation: StringName
	if not is_on_floor():
		if jump_count == 1:
			next_animation = &"jumping"
		else:
			next_animation = &"double_jumping"
	else:
		if absf(velocity.x) > 1.0:
			next_animation = &"running"
		else:
			next_animation = &"default"

	if sprite_2d.animation != next_animation:
		sprite_2d.animation = next_animation
			
			
func spawn_particle() -> void:
	if particle == null:
		return
	var particle_node: Node2D = particle.instantiate()
	particle_node.position = position
	get_parent().add_child(particle_node)
	get_tree().create_timer(0.3).timeout.connect(particle_node.queue_free)

func usa_carta_piattaforma() -> void:
	if is_instance_valid(active_platform):
		_show_card_message("Wait for the platform\nto disappear")
		return

	if platform_uses >= MAX_PLATFORM_USES:
		_show_card_message("No uses left\nthis level")
		return

	if _is_standing_on_terrain():
		_show_card_message("You are on\nthe terrain")
		return

	var nuova_piattaforma: StaticBody2D = PIATTAFORMA_SCENE.instantiate()
	nuova_piattaforma.scale = Vector2(2.0, 2.0)
	var punto_spawn = global_position
	punto_spawn.y += 32 
	nuova_piattaforma.global_position = punto_spawn
	get_parent().add_child(nuova_piattaforma)
	active_platform = nuova_piattaforma
	nuova_piattaforma.tree_exited.connect(_on_active_platform_removed)
	platform_uses += 1
	_update_inventory_ui()

func _is_standing_on_terrain() -> bool:
	var foot_y := collision_shape.global_position.y + collision_shape.shape.get_rect().end.y
	var foot_x := collision_shape.global_position.x
	var ray_start := Vector2(foot_x, foot_y - 2.0)
	var ray_end := Vector2(foot_x, foot_y + 8.0)
	var query := PhysicsRayQueryParameters2D.create(ray_start, ray_end)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit["collider"] is TileMapLayer

func _show_card_message(message: String) -> void:
	inventory_labels[0].text = message
	card_message_timer.start()

func _on_active_platform_removed() -> void:
	active_platform = null
	_update_inventory_ui()

func _build_inventory_ui() -> void:
	var canvas_layer := CanvasLayer.new()
	canvas_layer.layer = 5
	add_child(canvas_layer)

	var inventory_bar := HBoxContainer.new()
	inventory_bar.anchor_left = 0.5
	inventory_bar.anchor_right = 0.5
	if _is_smartphone():
		inventory_bar.anchor_top = 0.0
		inventory_bar.anchor_bottom = 0.0
		inventory_bar.offset_left = -160.0
		inventory_bar.offset_top = 122.0
		inventory_bar.offset_right = 160.0
		inventory_bar.offset_bottom = 174.0
	else:
		inventory_bar.anchor_top = 1.0
		inventory_bar.anchor_bottom = 1.0
		inventory_bar.offset_left = -270.0
		inventory_bar.offset_top = -76.0
		inventory_bar.offset_right = 270.0
		inventory_bar.offset_bottom = -12.0
	inventory_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	inventory_bar.add_theme_constant_override("separation", 4 if _is_smartphone() else 8)
	canvas_layer.add_child(inventory_bar)

	for slot_index in INVENTORY_SLOT_COUNT:
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(76.0, 52.0) if _is_smartphone() else Vector2(126.0, 60.0)
		slot_panel.gui_input.connect(_on_inventory_slot_gui_input.bind(slot_index))
		inventory_bar.add_child(slot_panel)
		inventory_slots.append(slot_panel)

		var slot_label := Label.new()
		slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot_label.mouse_filter = Control.MOUSE_FILTER_PASS
		slot_label.add_theme_font_size_override("font_size", 10 if _is_smartphone() else 13)
		slot_panel.add_child(slot_label)
		inventory_labels.append(slot_label)

	_update_inventory_ui()

func _build_mobile_controls(force_show: bool = false) -> void:
	if not force_show and not _should_show_touch_controls():
		return

	mobile_controls_layer = CanvasLayer.new()
	mobile_controls_layer.layer = 6
	mobile_controls_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(mobile_controls_layer)

	var screen_controls := Control.new()
	screen_controls.name = "MobileControls"
	screen_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_controls.mouse_filter = Control.MOUSE_FILTER_PASS
	mobile_controls_layer.add_child(screen_controls)

	mobile_gameplay_controls = Control.new()
	mobile_gameplay_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mobile_gameplay_controls.mouse_filter = Control.MOUSE_FILTER_PASS
	screen_controls.add_child(mobile_gameplay_controls)

	var left_button := _create_sprite_button(mobile_gameplay_controls, "LEFT", LEFT_BUTTON_TEXTURE, Vector2(64.0, 64.0), false, false, 16.0, 16.0)
	left_button.button_down.connect(_press_game_action.bind(&"left"))
	left_button.button_up.connect(_release_game_action.bind(&"left"))

	var right_button := _create_sprite_button(mobile_gameplay_controls, "RIGHT", RIGHT_BUTTON_TEXTURE, Vector2(64.0, 64.0), false, false, 88.0, 16.0)
	right_button.button_down.connect(_press_game_action.bind(&"right"))
	right_button.button_up.connect(_release_game_action.bind(&"right"))

	var jump_button := _create_sprite_button(mobile_gameplay_controls, "JUMP", JUMP_BUTTON_TEXTURE, Vector2(68.0, 68.0), true, false, 16.0, 16.0)
	jump_button.button_down.connect(_press_game_action.bind(&"jump"))
	jump_button.button_up.connect(_release_game_action.bind(&"jump"))

	mobile_action_button = _create_sprite_button(mobile_gameplay_controls, "ACTION", ACTION_BUTTON_TEXTURE, Vector2(68.0, 68.0), true, false, 92.0, 16.0)
	mobile_action_button.visible = is_near_shop
	mobile_action_button.pressed.connect(_on_mobile_action_pressed)

	mobile_pause_button = _create_mobile_text_button(screen_controls, "PAUSE", Vector2(60.0, 48.0), true, true, 16.0, 16.0)
	mobile_pause_button.pressed.connect(_toggle_mobile_pause)

	var pause_panel := get_tree().root.find_child("PausePanel", true, false) as Control
	if pause_panel != null:
		pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS

	var resume_button := get_tree().root.find_child("Resume", true, false) as Button
	if resume_button != null:
		resume_button.pressed.connect(_restore_mobile_controls)

func _create_mobile_text_button(parent: Control, button_text: String, button_size: Vector2, align_right: bool, align_top: bool, edge_offset: float, vertical_offset: float) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = button_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color(0.05, 0.06, 0.08, 0.58)
	normal_style.border_color = Color(1.0, 1.0, 1.0, 0.75)
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(12)
	button.add_theme_stylebox_override("normal", normal_style)

	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color(0.28, 0.34, 0.42, 0.9)
	button.add_theme_stylebox_override("pressed", pressed_style)

	button.anchor_left = 1.0 if align_right else 0.0
	button.anchor_right = button.anchor_left
	button.anchor_top = 0.0 if align_top else 1.0
	button.anchor_bottom = button.anchor_top
	if align_right:
		button.offset_right = -edge_offset
		button.offset_left = button.offset_right - button_size.x
	else:
		button.offset_left = edge_offset
		button.offset_right = edge_offset + button_size.x
	if align_top:
		button.offset_top = vertical_offset
		button.offset_bottom = vertical_offset + button_size.y
	else:
		button.offset_bottom = -vertical_offset
		button.offset_top = button.offset_bottom - button_size.y

	parent.add_child(button)
	return button

func _create_sprite_button(parent: Control, button_name: String, button_texture: Texture2D, button_size: Vector2, align_right: bool, align_top: bool, edge_offset: float, vertical_offset: float) -> TextureButton:
	var button := TextureButton.new()
	button.name = "%sControl" % button_name
	button.texture_normal = button_texture
	button.texture_pressed = button_texture
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.custom_minimum_size = button_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.modulate = Color(1.0, 1.0, 1.0, 0.9)
	button.button_down.connect(_set_sprite_button_pressed.bind(button, true))
	button.button_up.connect(_set_sprite_button_pressed.bind(button, false))
	_set_button_anchors(button, button_size, align_right, align_top, edge_offset, vertical_offset)

	var label := Label.new()
	label.text = button_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(label)

	parent.add_child(button)
	return button

func _set_button_anchors(button: Control, button_size: Vector2, align_right: bool, align_top: bool, edge_offset: float, vertical_offset: float) -> void:
	button.anchor_left = 1.0 if align_right else 0.0
	button.anchor_right = button.anchor_left
	button.anchor_top = 0.0 if align_top else 1.0
	button.anchor_bottom = button.anchor_top
	if align_right:
		button.offset_right = -edge_offset
		button.offset_left = button.offset_right - button_size.x
	else:
		button.offset_left = edge_offset
		button.offset_right = edge_offset + button_size.x
	if align_top:
		button.offset_top = vertical_offset
		button.offset_bottom = vertical_offset + button_size.y
	else:
		button.offset_bottom = -vertical_offset
		button.offset_top = button.offset_bottom - button_size.y

func _set_sprite_button_pressed(button: TextureButton, pressed: bool) -> void:
	button.modulate = Color(0.65, 0.75, 0.95, 1.0) if pressed else Color(1.0, 1.0, 1.0, 0.9)

func _is_smartphone() -> bool:
	return OS.get_name() == "Android" or OS.get_name() == "iOS"

func _should_show_touch_controls() -> bool:
	return _is_smartphone()

func _toggle_desktop_touch_controls() -> void:
	if mobile_controls_layer == null:
		_build_mobile_controls(true)
	else:
		mobile_controls_layer.visible = not mobile_controls_layer.visible

func set_shop_action_visible(is_visible: bool) -> void:
	is_near_shop = is_visible
	if is_instance_valid(mobile_action_button):
		mobile_action_button.visible = is_visible

func _on_inventory_slot_gui_input(event: InputEvent, slot_index: int) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_select_card_slot(slot_index)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_card_slot(slot_index)

func _select_card_slot(slot_index: int) -> void:
	selected_card_slot = slot_index
	_update_inventory_ui()
	get_viewport().set_input_as_handled()

func _use_selected_card() -> void:
	if selected_card_slot == 0:
		usa_carta_piattaforma()

func _on_mobile_action_pressed() -> void:
	if is_near_shop:
		_send_interact_action()

func _press_game_action(action: StringName) -> void:
	Input.action_press(action)

func _release_game_action(action: StringName) -> void:
	Input.action_release(action)

func _send_interact_action() -> void:
	var press_event := InputEventAction.new()
	press_event.action = &"interact"
	press_event.pressed = true
	Input.parse_input_event(press_event)

	var release_event := InputEventAction.new()
	release_event.action = &"interact"
	release_event.pressed = false
	Input.parse_input_event(release_event)

func _toggle_mobile_pause() -> void:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		push_error("Cannot toggle mobile pause without an active scene.")
		return

	var pause_panel := current_scene.find_child("PausePanel", true, false) as Control
	if pause_panel == null:
		push_error("Cannot find the pause panel for mobile controls.")
		return

	var is_paused := not get_tree().paused
	get_tree().paused = is_paused
	pause_panel.visible = is_paused
	mobile_gameplay_controls.visible = not is_paused
	mobile_pause_button.text = "RESUME" if is_paused else "PAUSE"

func _restore_mobile_controls() -> void:
	get_tree().paused = false
	var current_scene := get_tree().current_scene
	if current_scene != null:
		var pause_panel := current_scene.find_child("PausePanel", true, false) as Control
		if pause_panel != null:
			pause_panel.hide()
	if mobile_gameplay_controls != null:
		mobile_gameplay_controls.show()
	if mobile_pause_button != null:
		mobile_pause_button.text = "PAUSE"

func _update_inventory_ui() -> void:
	for slot_index in INVENTORY_SLOT_COUNT:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.04, 0.05, 0.08, 0.38)
		style.border_color = Color(1.0, 0.82, 0.3, 1.0) if slot_index == selected_card_slot else Color(0.55, 0.6, 0.68, 0.9)
		style.set_border_width_all(3 if slot_index == selected_card_slot else 1)
		style.set_content_margin_all(4.0)
		inventory_slots[slot_index].add_theme_stylebox_override("panel", style)

		if slot_index == 0:
			var availability := "%d/%d uses left" % [MAX_PLATFORM_USES - platform_uses, MAX_PLATFORM_USES]
			if is_instance_valid(active_platform):
				availability = "platform active"
			elif platform_uses >= MAX_PLATFORM_USES:
				availability = "no uses left"
			if _is_smartphone():
				availability = "%d left" % (MAX_PLATFORM_USES - platform_uses)
				if is_instance_valid(active_platform):
					availability = "ACTIVE"
				elif platform_uses >= MAX_PLATFORM_USES:
					availability = "USED"
				inventory_labels[slot_index].text = "1 PLATFORM\n%s" % availability
			else:
				inventory_labels[slot_index].text = "1  Temporary Platform\nE to use  |  %s" % availability
		else:
			inventory_labels[slot_index].text = "%d  %s" % [slot_index + 1, "EMPTY" if _is_smartphone() else "Empty"]
