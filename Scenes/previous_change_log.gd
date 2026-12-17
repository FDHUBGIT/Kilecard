extends Node

const HISTORY_PATH := "res://Scenes/changelog_history.txt"

@onready var history_label: Label = $CanvasLayer/Panel/ScrollContainer/HistoryText

func _ready() -> void:
	if not FileAccess.file_exists(HISTORY_PATH):
		push_error("Previous changelog history is missing.")
		return

	var history_file := FileAccess.open(HISTORY_PATH, FileAccess.READ)
	if history_file == null:
		push_error("Could not open previous changelog history.")
		return

	history_label.text = history_file.get_as_text().strip_edges()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/ChangeLog.tscn")
