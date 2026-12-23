extends RefCounted
## Mercado Alcalde (Centro Barranquitas; fundado en 1910, municipal, con el
## «Centro Comercial Alcalde» de los años 1970 pegado; Wikipedia). Ocupa la
## manzana entre Liceo (poniente), Pino Suárez (oriente, entrada principal en
## el 391), Herrera y Cairo (norte) y Joaquín Angulo (sur). Huella OSM way
## 547307179 (~61 × 97 m, rot = 2.3). Mercado de concreto de dos niveles: locales
## con cortinas metálicas en planta baja, franja de ventanas arriba, techos de
## dientes de sierra con tragaluces y el letrero «MERCADO ALCALDE» sobre las
## entradas. Lo exterior y los niveles son aproximados (no hay fotos con
## licencia libre descritas en detalle).

const C := Color(0.86, 0.84, 0.78)
const ALTO := 9.5


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "concreto_aparente", C, 0.6, Color(0.6, 0.6, 0.58))
	var estilo := {"paso": 3.6, "margen": 2.0, "col": Color(0.9, 0.9, 0.86), "zocalo": 0.5, "impostas": [4.2],
		"niveles": [{"y": 1.65, "h": 2.9, "w": 3.1, "cas": "metal", "marco": false},
			{"y": 6.8, "h": 2.0, "w": 3.2, "cas": "vidrio", "marco": false}]}
	var entradas := {}
	for e in EdificioHistorico.bordes(pol):
		var largo: float = e["largo"]
		var m := largo * 0.5
		var est := estilo.duplicate(true)
		est["saltar"] = [[m - 4.0, m + 4.0]]
		EdificioHistorico.fachada(k, e, est)
		k.con(e["xf"], func() -> void:
			# entrada central: vano alto con marquesina y letrero
			k.caja(Vector3(m, 2.2, 0.06), Vector3(6.0, 4.4, 0.1), "vidrio", Color(0.25, 0.25, 0.25), 2.0)
			k.caja(Vector3(m, 4.6, 1.2), Vector3(9.0, 0.3, 2.4), "concreto", C, 2.0)
			k.caja(Vector3(m, 5.6, 0.3), Vector3(12.0, 1.6, 0.5), "liso", Color(0.15, 0.36, 0.55), 2.0)
			k.texto(Vector3(m, 5.6, 0.56), Vector3.BACK, "MERCADO ALCALDE", 0.9, Color(0.97, 0.95, 0.9))
			# toldos de lona sobre los locales (de cerca)
			if not k.lejos:
				for t: float in [0.18, 0.82]:
					k.caja(Vector3(largo * t, 3.3, 0.9), Vector3(largo * 0.3, 0.08, 1.8), "liso",
						Color(0.85, 0.45, 0.2) if t < 0.5 else Color(0.2, 0.5, 0.4), 2.0)
		)
	# techos de dientes de sierra (a lo largo de z local) con tragaluces
	var caja := Rect2(pol[0], Vector2.ZERO)
	for p in pol:
		caja = caja.expand(p)
	var n := 8
	var paso := (caja.size.y - 6.0) / n
	for i in n:
		var z := caja.position.y + 3.0 + paso * i
		var perfil := PackedVector2Array([Vector2(0, 0), Vector2(paso, 0), Vector2(paso, 2.2)])
		k.extruir(perfil, Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(caja.end.x - 3.0, ALTO, z)),
			caja.size.x - 6.0, "metal", Color(0.62, 0.62, 0.6), 3.0)
		if not k.lejos:
			k.caja(Vector3(caja.get_center().x, ALTO + 1.1, z + paso - 0.05), Vector3(caja.size.x - 6.2, 2.0, 0.08), "vidrio",
				Color(1, 1, 1), 2.0)
