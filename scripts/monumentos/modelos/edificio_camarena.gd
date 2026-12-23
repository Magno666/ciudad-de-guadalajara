extends RefCounted
## Edificio Camarena (Morelos 147/161, esquina con Ángela Peralta, junto al
## Templo de San Agustín y al lado del Teatro Degollado). Ecléctico afrancesado
## del ing. Luis Ugarte Vizcaíno (c. 1904) para la familia Gómez Camarena; lo
## compró el Estado en 1984; hoy Escuela Judicial del Poder Judicial (Wikipedia,
## revisionesgdl). TRES niveles: abajo y en medio columnas adosadas de cantera
## con ventanas rectangulares entre ellas, arriba ventanas de medio punto; al
## centro un gran arco con guirnalda; balaustrada corrida y remate central con
## «LEX» (de los años 80). Huella OSM way 1250892665 (~62 × 24 m, rot = 2.5):
## fachada al norte (-z local, Morelos) y al oriente (+x, Ángela Peralta).

const C := Color(0.86, 0.8, 0.7)
const ALTO := 16.5


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "cantera_gris", C, 0.5)
	var est := {"paso": 3.8, "margen": 1.4, "col": C.lightened(0.06), "zocalo": 0.9, "impostas": [5.4, 10.8],
		"pilastras": [0.0, 10.8],
		"niveles": [{"y": 2.8, "h": 3.0, "w": 1.6, "cas": "vidrio"},
			{"y": 8.1, "h": 3.0, "w": 1.5, "cas": "vidrio", "balcon": true},
			{"y": 13.5, "h": 2.8, "w": 1.4, "cas": "ventana_arco"}]}
	var norte := EdificioHistorico.borde_hacia(pol, Vector3.FORWARD)
	var oriente := EdificioHistorico.borde_hacia(pol, Vector3.RIGHT)
	for e in [norte, oriente]:
		var largo: float = e["largo"]
		var m := largo * 0.5
		var es: Dictionary = est.duplicate(true)
		if e == norte:
			es["saltar"] = [[m - 3.2, m + 3.2]]
		EdificioHistorico.fachada(k, e, es)
		k.con(e["xf"], func() -> void:
			EdificioHistorico.balaustrada(k, 0.4, largo - 0.4, ALTO, C.lightened(0.08))
		)
	k.con(norte["xf"], func() -> void:
		var m: float = norte["largo"] * 0.5
		# gran arco central de dos pisos con guirnalda
		k.muro_arcos(Vector3(m, 0, 0.35), 0.0, 6.4, 10.8, 0.7, [[0.0, 4.2, 6.6]], "cantera_gris", C.lightened(0.04), 2.0)
		k.caja(Vector3(m, 3.2, 0.05), Vector3(4.2, 6.4, 0.1), "vidrio", Color(1, 1, 1), 2.0)
		k.vano(Vector3(m, 2.3, 0.12), Vector3.BACK, 2.6, 4.4, "puerta", C)
		if not k.lejos:
			var guirnalda := []
			var radios := []
			for i in 13:
				var t := float(i) / 12.0
				guirnalda.append(Vector3(m - 2.6 + 5.2 * t, 9.6 - sin(t * PI) * 0.9, 0.8))
				radios.append(0.16)
			k.tubo(guirnalda, radios, 5, "liso", C.lightened(0.1), 1.0)
		# remate central con «LEX»
		var remate := PackedVector2Array([Vector2(-3.5, 0), Vector2(3.5, 0), Vector2(3.5, 1.2), Vector2(1.5, 2.6), Vector2(-1.5, 2.6),
			Vector2(-3.5, 1.2)])
		k.extruir(remate, Transform3D(Basis.IDENTITY, Vector3(m, ALTO + 0.9, -0.5)), 0.7, "cantera_gris", C.lightened(0.05), 2.0)
		k.texto(Vector3(m, ALTO + 1.75, 0.22), Vector3.BACK, "LEX", 0.9, Color(0.28, 0.24, 0.2))
	)
