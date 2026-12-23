extends RefCounted
## Cine Variedades, hoy CRÍTICO (Laboratorio de Arte Variedades): Ocampo 120,
## esquina con Av. Juárez. Abrió el 4 de junio de 1940 («Mujer o demonio»), ya
## con aire acondicionado; sala de luneta y dos balcones para unas 3,296
## personas; cerró en 1996 y el Ayuntamiento lo compró en 2000 (Cinema
## Treasures, The Guadalajara Reporter). ART DÉCO, con lo decorado en las
## partes altas. Huella OSM way 158308187 (~31 × 56 m, ochave al noreste),
## rot = 0.4: fachada al norte (-z local, Av. Juárez) y al oriente (+x, Ocampo).
## Torre escalonada en la esquina, franjas verticales, marquesina y letrero.
## Decoración: aproximada (de su estilo, no de un plano).

const C := Color(0.9, 0.86, 0.76)
const ALTO := 16.0


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "liso", C, 0.0, Color(0.58, 0.56, 0.52))
	var norte := EdificioHistorico.borde_hacia(pol, Vector3.FORWARD)
	var oriente := EdificioHistorico.borde_hacia(pol, Vector3.RIGHT)
	for e in [norte, oriente]:
		var largo: float = e["largo"]
		var es_norte: bool = e == norte
		k.con(e["xf"], func() -> void:
			# pretil escalonado (art déco): tres escalones al centro
			for i in 3:
				var w := largo * (0.6 - 0.18 * i)
				k.caja(Vector3(largo * 0.5, ALTO + 0.7 + 1.4 * i, -0.3), Vector3(w, 1.4, 0.6), "liso", C.lightened(0.04 * i), 2.0)
			# franjas verticales en lo alto y cornisas horizontales
			var n := int(largo / 2.0)
			for i in n + 1:
				k.caja(Vector3(1.0 + (largo - 2.0) * i / n, ALTO - 3.0, 0.15), Vector3(0.3, 6.0, 0.3), "liso", C.lightened(0.08), 1.0)
			for y: float in [5.2, ALTO - 6.2]:
				k.caja(Vector3(largo * 0.5, y, 0.2), Vector3(largo, 0.35, 0.45), "liso", Color(0.7, 0.45, 0.35), 2.0)
			if es_norte:
				# acceso con marquesina, letreros y vanos verticales
				k.caja(Vector3(largo * 0.5, 2.5, 0.06), Vector3(largo * 0.5, 5.0, 0.1), "vidrio", Color(1, 1, 1), 2.0)
				k.caja(Vector3(largo * 0.5, 5.6, 2.0), Vector3(largo * 0.7, 0.4, 4.0), "liso", Color(0.25, 0.25, 0.28), 2.0)
				k.texto(Vector3(largo * 0.5, 6.4, 4.05), Vector3.BACK, "CRÍTICO", 0.8, Color(0.95, 0.8, 0.3))
				k.texto(Vector3(largo * 0.5, 8.7, 0.32), Vector3.BACK, "VARIEDADES", 1.5, Color(0.55, 0.3, 0.2))
				for s: float in [-1.0, 1.0]:
					k.vano(Vector3(largo * 0.5 + s * 6.0, 9.0, 0.32), Vector3.BACK, 1.2, 4.0, "vidrio")
			else:
				EdificioHistorico.fachada(k, e, {"paso": 5.0, "margen": 3.0, "col": C,
					"niveles": [{"y": 2.4, "h": 2.4, "w": 1.8, "cas": "puerta", "marco": false}]})
		)
	# torre en la esquina noreste (ochave) con remate escalonado
	var esq := Vector2(-INF, INF)
	for p in pol:
		if p.x - p.y > esq.x - esq.y:
			esq = p
	var t := Vector3(esq.x - 3.5, 0, esq.y + 3.5)
	for i in 4:
		var l := 5.0 - i * 0.9
		k.caja(t + Vector3(0, ALTO + 1.0 + i * 1.6, 0), Vector3(l, 2.0 + 1.6 * i if i == 0 else 1.6, l), "liso", C.lightened(0.05), 2.0)
	k.barra(t + Vector3(0, ALTO + 7.2, 0), t + Vector3(0, ALTO + 10.0, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
