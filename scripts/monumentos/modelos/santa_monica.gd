extends RefCounted
## Templo de Santa Mónica (Centro, 1720–1733). Huella OSM way 1342542847
## (~15 × 60 m, nave norte–sur). Famoso por su doble portada barroca con
## columnas salomónicas en el costado oriente (sobre la calle) y el San
## Cristóbal en la esquina. Contrafuertes, espadaña chica al norte. Proporciones
## aproximadas.

const C := Color(0.82, 0.7, 0.58)


func construir(k: KitMonumento) -> void:
	TemploColonial.nave(k, 14.0, 58.0, 14.5, C, 8.0)
	# doble portada en el costado oriente (cara en x = 7)
	for z: float in [-9.0, 8.0]:
		TemploColonial.portada(k, Vector3(7.0, 0, z), -90.0, 8.0, 13.0, C, true)
	# espadaña en el extremo norte
	k.muro_arcos(Vector3(0, 14.5, -28.5), 0.0, 6.0, 3.6, 0.8, [[-1.3, 1.2, 1.6], [1.3, 1.2, 1.6]], "sillar", C, 2.0)
	k.fronton(Vector3(0, 18.1, -28.5), 0.0, 6.0, 1.4, 0.8, "sillar", C)
	TemploColonial.cruz(k, Vector3(0, 19.5, -28.5), 1.5)
	if k.lejos:
		return
	# San Cristóbal en la esquina suroriente, sobre una ménsula
	k.caja(Vector3(7.3, 4.6, 28.0), Vector3(1.6, 0.6, 1.6), "liso", C.lightened(0.06), 1.0)
	k.figura(Vector3(7.3, 4.9, 28.0), 3.6, 135.0, "liso", C.lightened(0.04), "aureola")
