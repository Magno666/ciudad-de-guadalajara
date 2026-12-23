extends Node3D

func _ready() -> void:
	var nombres := ["compacto", "sedan", "taxi", "pickup", "patrulla", "combi"]
	for i in nombres.size():
		var modelo: Node3D = load("res://escenas/vehiculos/modelos/%s.tscn" % nombres[i]).instantiate()
		modelo.position.x = (i - 2.5) * 2.6
		add_child(modelo)
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png("res://docs/arte/prueba_carros_2.png")
	get_tree().quit()
