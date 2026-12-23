extends RefCounted
## Antiguo Hospital Civil de Guadalajara «Fray Antonio Alcalde» (Real Hospital
## de San Miguel de Belén: primera piedra en 1787, abrió el 3 de mayo de 1794;
## lo fundó el obispo Fray Antonio Alcalde; hoy hospital escuela de la UdeG;
## Wikipedia). Planta RADIAL ideada por los betlemitas: crujías en estrella
## que salen de un centro, con patios-jardín entre ellas, y el Templo de
## Nuestra Señora de Belén al frente, entre las dos alas de la fachada sur
## (calle Hospital).
## Huellas OSM (el orden importa): 0 = templo de Belén (way 547305513) y las
## crujías del hospital (ways 691796728/30/31/33/34/35), ~190 × 115 m, rot = 3.4.
## En coordenadas locales (+z = sur) el templo va de x −19.5 a −2.4 y las dos
## alas de la fachada sur llegan a z = 58.2 (poniente: x −112..−19.4; oriente:
## x −2.7..80.1).
## Un nivel alto (9 m, OSM height=9): muros de cantera amarilla con pilastras,
## imposta y cornisa, ventanas de arco con marco; portada neoclásica de dos
## cuerpos con columnas pareadas y frontón al centro del ala oriente. Templo:
## fachada neoclásica de cantera (portada con columnas y frontón, ventana
## coral), una torre y cúpula sobre tambor con linternilla.
## Proporciones de la portada, del templo, la torre y la cúpula: aproximadas.

const C := Color(0.9, 0.8, 0.6)            # cantera amarilla de los muros
const CANTERA := Color(0.84, 0.74, 0.6)    # molduras, pilastras, portadas
const ALTO := 9.0
const PORTADA_ANCHO := 15.0


func construir(k: KitMonumento) -> void:
	var hs: Array = k.datos.get("huellas_locales", [])
	if hs.is_empty():
		return
	# borde de la fachada sur del ala ORIENTE (la más al oriente que mira al sur)
	var portada := {}
	for i in range(1, hs.size()):
		for e in EdificioHistorico.bordes(hs[i]):
			if (e["n"] as Vector3).z > 0.9 and e["largo"] > 40.0:
				var cx: float = ((e["a"] as Vector2).x + (e["b"] as Vector2).x) * 0.5
				if portada.is_empty() or cx > float(portada["cx"]):
					portada = e.duplicate()
					portada["cx"] = cx
	var est := {"paso": 4.6, "margen": 2.0, "col": CANTERA, "zocalo": 1.2, "lejos_vanos": false,
		"impostas": [ALTO - 1.6], "pilastras": [0.0, ALTO - 0.6],
		"niveles": [{"y": 4.2, "h": 3.8, "w": 1.8, "cas": "ventana_arco"}]}
	for i in range(1, hs.size()):
		var pol: PackedVector2Array = hs[i]
		EdificioHistorico.masa(k, pol, ALTO, "sillar", C, 0.55, Color(0.72, 0.66, 0.58))
		for e in EdificioHistorico.bordes(pol):
			if e["largo"] <= 8.0:
				continue
			var este := est
			if not portada.is_empty() and (e["a"] as Vector2).is_equal_approx(portada["a"]) \
					and (e["b"] as Vector2).is_equal_approx(portada["b"]):
				este = est.duplicate()
				var m: float = e["largo"] * 0.5
				este["saltar"] = [[m - PORTADA_ANCHO * 0.5 - 1.0, m + PORTADA_ANCHO * 0.5 + 1.0]]
			EdificioHistorico.fachada(k, e, este)
	if not portada.is_empty():
		k.con(portada["xf"], func() -> void: _portada(k, portada["largo"] * 0.5))
	_templo(k, hs[0])


## Portada neoclásica del hospital (marco de fachada: x a lo largo, z afuera).
func _portada(k: KitMonumento, m: float) -> void:
	var alto := ALTO + 4.5
	# cuerpo saliente de cantera más alto que el ala
	k.caja(Vector3(m, alto * 0.5 - 0.5, 0.5), Vector3(PORTADA_ANCHO, alto + 1.0, 1.0), "sillar", CANTERA, 3.0)
	k.col_caja(Vector3(m, alto * 0.5, 0.5), Vector3(PORTADA_ANCHO, alto, 1.0))
	# primer cuerpo: columnas pareadas y entablamento (el frontón va en el ático)
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.0)), func() -> void:
		EdificioHistorico.portada(k, m, 11.0, 8.6, CANTERA.lightened(0.06), true, 3.4, 5.8, false)
	)
	# segundo cuerpo (ático) con ventana coral, frontón y cruz
	k.caja(Vector3(m, 8.6 + 2.6, 1.2), Vector3(7.0, 4.0, 0.6), "sillar", CANTERA.lightened(0.04), 2.0)
	k.caja(Vector3(m, 8.6 + 4.75, 1.3), Vector3(7.8, 0.4, 0.8), "liso", CANTERA.lightened(0.08), 1.0)
	k.fronton(Vector3(m, 8.6 + 4.95, 1.3), 0.0, 7.8, 1.6, 0.6, "liso", CANTERA.lightened(0.08))
	TemploColonial.cruz(k, Vector3(m, 8.6 + 6.5, 1.3), 1.4)
	if k.lejos:
		return
	k.vano(Vector3(m, 8.6 + 2.4, 1.52), Vector3.BACK, 1.8, 2.6, "ventana_arco", CANTERA)
	for s: float in [-1.0, 1.0]:
		k.caja(Vector3(m + 2.6 * s, 8.6 + 2.4, 1.55), Vector3(0.6, 3.6, 0.3), "liso", CANTERA.lightened(0.08), 1.0)
		k.esfera(Vector3(m + (PORTADA_ANCHO * 0.5 - 0.5) * s, alto + 0.4, 0.6), 0.45, 6, "liso", CANTERA.lightened(0.08))
	k.texto(Vector3(m, alto - 0.9, 1.05), Vector3.BACK, "HOSPITAL CIVIL", 0.55, Color(0.3, 0.25, 0.2))


## Templo de Nuestra Señora de Belén: nave a lo largo de su huella, fachada al sur.
func _templo(k: KitMonumento, t: PackedVector2Array) -> void:
	var c := Vector2.ZERO
	for p in t:
		c += p
	c /= t.size()
	var largo := 0.0
	var ancho := INF
	for e in EdificioHistorico.bordes(t):
		largo = maxf(largo, e["largo"])
		ancho = minf(ancho, e["largo"])
	# marco de TemploColonial: fachada en z = −largo/2 mirando a −z (girado 180° = sur)
	k.con(KitMonumento.giro_y(180.0, Vector3(c.x, 0, c.y)), func() -> void:
		var zf := -largo * 0.5
		var alto_nave := 14.0
		TemploColonial.nave(k, ancho - 1.6, largo, alto_nave, CANTERA, 6.5)
		# muro de fachada (hastial) de cantera
		k.caja(Vector3(0, 8.0, zf - 0.6), Vector3(ancho, 20.0, 1.2), "sillar", CANTERA, 3.0)
		k.col_caja(Vector3(0, 9.0, zf - 0.6), Vector3(ancho, 18.0, 1.2))
		# portada neoclásica de dos cuerpos (columnas lisas, sin salomónicas)
		TemploColonial.portada(k, Vector3(0, 0, zf - 1.2), 0.0, ancho * 0.62, 15.0, CANTERA, false)
		# cornisa y frontón triangular de remate
		k.caja(Vector3(0, 18.2, zf - 0.9), Vector3(ancho + 0.6, 0.5, 1.6), "liso", CANTERA.lightened(0.06), 1.5)
		k.fronton(Vector3(0, 18.45, zf - 0.9), 0.0, ancho + 0.4, 3.4, 1.4, "sillar", CANTERA.lightened(0.03))
		TemploColonial.cruz(k, Vector3(0, 21.8, zf - 0.9), 1.8)
		# torre campanario en la esquina oriente de la fachada (x local negativo tras el giro)
		var lado := minf(5.4, ancho * 0.3)
		TemploColonial.torre(k, Vector3(-(ancho * 0.5 - lado * 0.5), 0, zf + lado * 0.5 - 0.2), lado, 18.0, 1, CANTERA,
			"cupulin", "azulejo_amarillo", Color.WHITE)
		# cúpula sobre tambor octagonal (crucero, cerca del presbiterio)
		TemploColonial.cupula(k, Vector3(0, alto_nave + 0.2, largo * 0.5 - ancho * 0.55), ancho * 0.4, 4.0, "cupula", CANTERA)
		if not k.lejos:
			for s: float in [-1.0, 1.0]:
				k.esfera(Vector3(s * (ancho * 0.5 - 0.4), 18.9, zf - 0.9), 0.5, 6, "liso", CANTERA.lightened(0.08))
	)
