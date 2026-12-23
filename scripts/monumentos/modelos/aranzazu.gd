extends RefCounted
## Templo de Aránzazu (Centro, s. XVIII), junto a San Francisco. Huella OSM
## way 160308859 (~14 × 35 m). Capilla sobria por fuera (famosa por sus retablos
## churriguerescos de adentro): nave de cantera con contrafuertes, portada
## sencilla de columnas al norte, espadaña de tres vanos con campanas sobre la
## fachada. Proporciones aproximadas.

const C := Color(0.84, 0.76, 0.64)


func construir(k: KitMonumento) -> void:
	TemploColonial.nave(k, 12.0, 33.0, 12.0, C, 6.5)
	k.caja(Vector3(0, 7.0, -16.0), Vector3(13.0, 14.0, 1.2), "sillar", C, 3.0)
	TemploColonial.portada(k, Vector3(0, 0, -16.6), 0.0, 6.5, 10.5, C, false)
	# espadaña: muro con tres arcos para las campanas sobre la fachada
	var huecos := [[-2.6, 1.6, 1.8], [0.0, 1.8, 2.2], [2.6, 1.6, 1.8]]
	k.muro_arcos(Vector3(0, 14.0, -16.0), 0.0, 8.4, 4.6, 0.9, huecos, "sillar", C, 2.0)
	k.fronton(Vector3(0, 18.6, -16.0), 0.0, 8.4, 1.6, 0.9, "sillar", C)
	TemploColonial.cruz(k, Vector3(0, 20.2, -16.0), 1.6)
	if k.lejos:
		return
	for x: float in [-2.6, 0.0, 2.6]:
		k.cupula(Vector3(x, 0, -16.0), 0.5, 0.75, 15.0, 8, 3, "bronce", KitMonumento.BRONCE_OSCURO, 1.0)
