extends RefCounted
## Panteón de Belén (Panteón de Santa Paula; arq. Manuel Gómez Ibarra,
## 1848–1850; cerrado a entierros en 1896; hoy museo con recorridos nocturnos
## de leyendas; Wikipedia, Azteca Jalisco). Calle Belén, junto al Hospital
## Civil. Barda de cantera; corredores PONIENTE y NORTE con 50 arcos cada uno,
## de orden jónico, con gavetas (unas 1,600) atrás; tumbas y mausoleos bajo
## árboles viejos y, al centro del primer patio, la capilla con la PIRÁMIDE
## «egipcia» revestida de cerámica de Sayula y cuatro plañideras en las
## esquinas (OSM way 1250384241, ~10.7 m de lado).
## Huellas OSM: 0 = el panteón (landuse way 132668469, ~147 × 146 m), 1 = la
## pirámide. Ancla en la pirámide, rot = 3.9. La portada va al poniente
## (calle Belén). Alturas, tumbas y árboles: aproximados (generados).

const C := Color(0.8, 0.72, 0.6)
const BARDA := 4.6
const PIRAMIDE := 10.7


func construir(k: KitMonumento) -> void:
	var pol := k.huella(0)
	if pol.is_empty():
		return
	var poniente := EdificioHistorico.borde_hacia(pol, Vector3.LEFT)
	var norte := EdificioHistorico.borde_hacia(pol, Vector3.FORWARD)
	for e in EdificioHistorico.bordes(pol):
		var largo: float = e["largo"]
		var es_poniente: bool = e == poniente
		k.con(e["xf"], func() -> void:
			# barda (hacia adentro, -z del marco); en el poniente deja la portada
			var tramos := [[0.0, largo]]
			if es_poniente:
				tramos = [[0.0, largo * 0.5 - 3.0], [largo * 0.5 + 3.0, largo]]
			for t in tramos:
				var u0: float = t[0]
				var u1: float = t[1]
				k.caja(Vector3((u0 + u1) * 0.5, BARDA * 0.5 - 1.0, -0.4), Vector3(u1 - u0, BARDA + 2.0, 0.8), "sillar", C, 2.5)
				k.col_caja(Vector3((u0 + u1) * 0.5, BARDA * 0.5, -0.4), Vector3(u1 - u0, BARDA, 0.8))
				if not k.lejos:
					k.caja(Vector3((u0 + u1) * 0.5, BARDA + 0.12, -0.4), Vector3(u1 - u0, 0.25, 1.1), "liso", C.lightened(0.06), 2.0)
			if e == poniente or e == norte:
				_corredor(k, largo, es_poniente)
			if es_poniente:
				_portada(k, largo * 0.5)
		)
	_piramide(k)
	if not k.lejos:
		_tumbas(k, pol)


## Corredor de 50 arcos jónicos con gavetas atrás, a 6 m adentro de la barda.
func _corredor(k: KitMonumento, largo: float, con_portada: bool) -> void:
	var fondo := 6.0
	var n := 50
	var u0 := 8.0
	var u1 := largo - 8.0
	var paso := (u1 - u0) / n
	# techo del corredor y gavetas sobre el muro de la barda
	k.caja(Vector3((u0 + u1) * 0.5, 5.4, -fondo * 0.5 - 0.8), Vector3(u1 - u0, 0.5, fondo), "liso", C.lightened(0.04), 2.0)
	if not k.lejos:
		k.caja(Vector3((u0 + u1) * 0.5, 2.6, -0.85), Vector3(u1 - u0, 4.6, 0.1), "piso", C.darkened(0.12), 0.9)
	if k.lejos:
		k.caja(Vector3((u0 + u1) * 0.5, 2.6, -fondo - 0.8), Vector3(u1 - u0, 5.2, 0.4), "arcada", C.lightened(0.05), 3.0)
		return
	var huecos := []
	for i in n:
		var u := u0 + paso * (i + 0.5)
		if con_portada and absf(u - largo * 0.5) < 3.5:
			continue
		huecos.append([u - (u0 + u1) * 0.5, paso - 0.55, 3.6])
	k.muro_arcos(Vector3((u0 + u1) * 0.5, 0, -fondo - 0.8), 180.0, u1 - u0, 5.2, 0.5, huecos, "sillar", C.lightened(0.05), 2.0)
	for i in n + 1:
		var u := u0 + paso * i
		if con_portada and absf(u - largo * 0.5) < 3.0:
			continue
		if not k.lejos:
			k.columna(Vector3(u, 0, -fondo - 1.2), 3.6, 0.2, "liso", C.lightened(0.08))
		k.col_caja(Vector3(u, 2.6, -fondo - 0.9), Vector3(0.55, 5.2, 0.7))


## Portada de acceso: arco de medio punto entre pilastras, frontón y cruz.
func _portada(k: KitMonumento, u: float) -> void:
	k.muro_arcos(Vector3(u, 0, 0.2), 0.0, 9.0, 7.5, 1.2, [[0.0, 4.0, 3.6]], "sillar", C.lightened(0.04), 2.0)
	for s: float in [-1.0, 1.0]:
		k.col_caja(Vector3(u + s * 3.25, 3.75, 0.2), Vector3(2.5, 7.5, 1.2))
		if not k.lejos:
			k.columna(Vector3(u + s * 3.4, 0, 1.1), 6.6, 0.32, "liso", C.lightened(0.08))
	k.caja(Vector3(u, 7.2, 0.6), Vector3(9.6, 0.6, 1.6), "liso", C.lightened(0.07), 1.5)
	k.fronton(Vector3(u, 7.5, 0.6), 0.0, 9.6, 2.2, 1.2, "sillar", C.lightened(0.05))
	TemploColonial.cruz(k, Vector3(u, 9.7, 0.6), 1.5)
	if not k.lejos:
		TemploColonial.reja(k, Vector3(u - 2.0, 0, 0.2), Vector3(u + 2.0, 0, 0.2), 0.0, 2.2, 0.2)


## La capilla con la pirámide «egipcia»: basamento, cuerpo con puerta, pirámide
## de cerámica de Sayula y cuatro plañideras en las esquinas.
func _piramide(k: KitMonumento) -> void:
	var l := PIRAMIDE
	k.caja(Vector3(0, -0.4, 0), Vector3(l + 3.0, 1.4, l + 3.0), "sillar", C, 2.0)
	k.caja(Vector3(0, 2.6, 0), Vector3(l, 5.2, l), "sillar", C.lightened(0.03), 2.5)
	k.col_caja(Vector3(0, 2.6, 0), Vector3(l, 5.2, l))
	k.col_caja(Vector3(0, 0.15, 0), Vector3(l + 3.0, 0.3, l + 3.0), 0.0, true)
	k.caja(Vector3(0, 5.35, 0), Vector3(l + 0.6, 0.3, l + 0.6), "liso", C.lightened(0.08), 1.5)
	k.cilindro(Vector3(0, 5.5, 0), l * 0.5 * sqrt(2.0), 0.0, 0.0, 9.5, 4, "azulejo_aa", Color(1, 1, 1), 1.5, false, 45.0)
	if k.lejos:
		return
	k.vano(Vector3(0, 1.9, -l * 0.5 - 0.02), Vector3.FORWARD, 1.8, 3.0, "puerta", C)
	k.vano(Vector3(-l * 0.5 - 0.02, 1.9, 0), Vector3.LEFT, 1.8, 3.0, "puerta", C)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.caja(Vector3(sx * (l * 0.5 + 0.8), 0.6, sz * (l * 0.5 + 0.8)), Vector3(1.0, 0.9, 1.0), "sillar", C, 1.0)
			k.figura(Vector3(sx * (l * 0.5 + 0.8), 1.05, sz * (l * 0.5 + 0.8)), 1.7, rad_to_deg(atan2(sx, sz)), "sillar",
				C.lightened(0.1))


## Tumbas, cruces, mausoleos y árboles en cuadrícula (estable por posición).
func _tumbas(k: KitMonumento, pol: PackedVector2Array) -> void:
	var caja := Rect2(pol[0], Vector2.ZERO)
	for p in pol:
		caja = caja.expand(p)
	var adentro := Geometry2D.offset_polygon(pol, -14.0)
	if adentro.is_empty():
		return
	var zona: PackedVector2Array = adentro[0]
	var x := caja.position.x
	while x < caja.end.x:
		var z := caja.position.y
		while z < caja.end.y:
			var p := Vector2(x, z)
			z += 4.5
			if not Geometry2D.is_point_in_polygon(p, zona) or p.length() < PIRAMIDE + 4.0:
				continue
			if absf(p.y) < 2.0 or absf(p.x) < 2.0:
				continue  # andadores en cruz hacia la pirámide
			var h := absi(hash(Vector2i(int(x), int(p.y)))) % 100
			if h < 18:
				# árbol viejo
				k.cilindro(Vector3(p.x, 0, p.y), 0.35, 0.25, 0.0, 4.0, 5, "liso", Color(0.38, 0.3, 0.22), 1.0, false)
				k.esfera(Vector3(p.x, 6.0, p.y), 3.2, 7, "pasto", Color(0.45, 0.6, 0.35))
				k.col_cilindro(Vector3(p.x, 0, p.y), 0.4, 4.0)
			elif h < 26:
				# mausoleo con frontón
				k.caja(Vector3(p.x, 1.3, p.y), Vector3(2.4, 2.6, 3.0), "sillar", C.lightened(0.05), 1.5)
				k.fronton(Vector3(p.x, 2.6, p.y + 1.4), 0.0, 2.6, 0.9, 0.3, "liso", C.lightened(0.1))
				k.vano(Vector3(p.x, 1.1, p.y + 1.52), Vector3.BACK, 0.9, 1.8, "puerta", C)
				k.col_caja(Vector3(p.x, 1.3, p.y), Vector3(2.4, 2.6, 3.0))
			elif h < 80:
				# lápida con cabecera (algunas con cruz)
				var tono := C.darkened(0.05 * (h % 4))
				k.caja(Vector3(p.x, 0.25, p.y), Vector3(1.0, 0.5, 2.1), "sillar", tono, 1.0)
				k.caja(Vector3(p.x, 0.75, p.y - 0.95), Vector3(1.0, 1.0, 0.2), "liso", tono.lightened(0.06), 1.0)
				if h % 3 == 0:
					TemploColonial.cruz(k, Vector3(p.x, 1.25, p.y - 0.95), 0.7)
				k.col_caja(Vector3(p.x, 0.4, p.y), Vector3(1.0, 0.8, 2.1))
		x += 4.0
