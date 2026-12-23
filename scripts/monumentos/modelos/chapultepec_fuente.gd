extends RefCounted
## Fuente del camellón de Av. Chapultepec (OSM way 435030732): plato de cantera
## con brocal del mismo material; una de las ocho de los cruceros del Paseo
## Chapultepec (guadalajara.cc). Medidas estimadas.

const C := KitMonumento.CANTERA_ROSA


func construir(k: KitMonumento) -> void:
	Fuente.vaso_redondo(k, Vector3.ZERO, 4.1, 0.55, 0.4, C, k.lados(20))
	# plato central de cantera sobre fuste
	k.torno([Vector2(0.35, 0.0), Vector2(0.25, 0.9), Vector2(1.5, 1.15), Vector2(1.5, 1.3), Vector2(1.3, 1.3), Vector2(0.0, 1.2)],
		k.lados(14), "liso", C.lightened(0.05), 1.0, 0.0, false)
	if not k.lejos:
		k.torno([Vector2(1.35, 1.25), Vector2(0.0, 1.25)], 14, "agua", Color.WHITE, 2.0)
		k.barra(Vector3(0, 1.25, 0), Vector3(0, 2.3, 0), 0.05, 4, "agua", Color.WHITE)
	k.col_cilindro(Vector3.ZERO, 4.1, 0.6)
