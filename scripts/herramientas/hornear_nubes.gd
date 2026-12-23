extends SceneTree
## Hornea la textura de ruido de las nubes (recursos/cielo/nubes.png, 256 px, se
## repite sin costura) que usa recursos/cielo/cielo.gdshader. Ruido propio
## (FastNoiseLite), sin assets de terceros.
##   godot --headless --path . --script res://scripts/herramientas/hornear_nubes.gd

func _init() -> void:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = 27
	n.frequency = 0.012
	n.fractal_octaves = 4
	n.fractal_gain = 0.55
	var img := n.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_L8)
	img.save_png("res://recursos/cielo/nubes.png")
	print("nubes.png listo")
	quit()
