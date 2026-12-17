extends StaticBody2D

@onready var timer: Timer = $Timer

func _ready() -> void:
	# Avvia il timer di 5 secondi per distruggere la piattaforma
	timer.wait_time = 5.0
	timer.one_shot = true
	timer.timeout.connect(queue_free)
	timer.start()
