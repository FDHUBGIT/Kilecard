extends Node

const GENERATED_CHANGELOG_PATH := "res://Scenes/generated_changelog.txt"

@onready var changelog_label: Label = $CanvasLayer/Panel/Label

func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/main_menu.tscn")

func _on_previous_versions_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/PreviousChangeLog.tscn")

func _ready() -> void:
	if not FileAccess.file_exists(GENERATED_CHANGELOG_PATH):
		return

	var changelog_file := FileAccess.open(GENERATED_CHANGELOG_PATH, FileAccess.READ)
	if changelog_file == null:
		push_error("Could not open generated changelog.")
		return

	var changelog_text := changelog_file.get_as_text().strip_edges()
	if not changelog_text.is_empty():
		changelog_label.text = changelog_text
