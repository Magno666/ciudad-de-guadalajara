extends RefCounted
## Teatro Diana (Av. 16 de Septiembre 710; abrió como Cine Diana el 20 de julio
## de 1965, arq. Julio de la Peña; la Universidad de Guadalajara lo compró en
## 2001 y lo reabrió como teatro el 4 de febrero de 2005, con 2,345 butacas;
## Wikipedia). Conserva la gradería, el vestíbulo (murales «El Sol» y «La
## Luna» de José María Servín) y las escaleras del cine. Huella OSM way
## 1361276331 (height = 30, ~63 × 45 m), rot = -16.8; la fachada da al oriente
## (+x local), a 16 de Septiembre. Volumen moderno: sala alta, caja escénica de
## ~30 m al fondo, vestíbulo de cristal con marquesina y el letrero.
## Fachada y marquesina: aproximadas (no hay descripción publicada).

const C := Color(0.84, 0.82, 0.78)
const ALTO := 17.0


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "concreto", C, 0.6, Color(0.55, 0.55, 0.55))
	var caja := Rect2(pol[0], Vector2.ZERO)
	for p in pol:
		caja = caja.expand(p)
	# caja escénica al poniente (-x), hasta 30 m
	var cx := caja.position.x + 12.0
	k.caja(Vector3(cx, 23.5 - 1.0, caja.get_center().y), Vector3(22.0, 15.0, caja.size.y - 10.0), "concreto", C.darkened(0.06), 3.0)
	# el vestíbulo es el saliente que llega a la avenida (el borde a +x más
	# al oriente); el muro alto de la sala queda detrás de los locales
	var frente := {}
	var sala := {}
	for e in EdificioHistorico.bordes(pol):
		if (e["n"] as Vector3).x > 0.9:
			if frente.is_empty() or (e["a"] as Vector2).x > (frente["a"] as Vector2).x:
				frente = e
			if sala.is_empty() or e["largo"] > sala["largo"]:
				sala = e
	if frente.is_empty():
		return
	var largo: float = frente["largo"]
	var m := largo * 0.5
	k.con(frente["xf"], func() -> void:
		# vestíbulo de cristal a doble altura entre aletas verticales
		k.caja(Vector3(m, 4.5, 0.1), Vector3(largo - 1.2, 9.0, 0.2), "vidrio", Color(1, 1, 1), 2.5)
		for i in 5:
			k.caja(Vector3(0.6 + (largo - 1.2) * i / 4.0, ALTO * 0.5, 0.5), Vector3(0.35, ALTO, 1.0), "concreto", C.lightened(0.08), 2.0)
		# marquesina y letrero
		k.caja(Vector3(m, 9.4, 2.5), Vector3(largo + 4.0, 0.5, 5.0), "concreto", C.lightened(0.04), 2.0)
		k.caja(Vector3(m, 11.4, 1.2), Vector3(largo + 2.0, 2.2, 0.4), "liso", Color(0.1, 0.1, 0.12), 2.0)
		k.texto(Vector3(m, 11.4, 1.42), Vector3.BACK, "TEATRO DIANA", 1.1, Color(0.95, 0.85, 0.4))
		k.col_caja(Vector3(m, 9.4, 2.5), Vector3(largo + 4.0, 0.5, 5.0))
	)
	if not sala.is_empty() and sala != frente:
		k.con(sala["xf"], func() -> void:
			# letrero grande en lo alto del muro de la sala (se ve sobre los locales)
			k.caja(Vector3(sala["largo"] * 0.5, 13.5, 0.25), Vector3(sala["largo"] - 4.0, 3.4, 0.5), "liso", Color(0.1, 0.1, 0.12), 2.0)
			k.texto(Vector3(sala["largo"] * 0.5, 13.5, 0.52), Vector3.BACK, "TEATRO DIANA", 2.4, Color(0.95, 0.85, 0.4))
		)
	# costados: muro liso con franjas
	for e in EdificioHistorico.bordes(pol):
		if e != frente and e != sala and e["largo"] > 10.0:
			k.con(e["xf"], func() -> void:
				for y: float in [6.0, 12.0]:
					k.caja(Vector3(e["largo"] * 0.5, y, 0.05), Vector3(e["largo"], 0.4, 0.2), "liso", C.lightened(0.06), 2.0)
			)
