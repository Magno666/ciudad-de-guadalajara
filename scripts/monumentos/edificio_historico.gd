class_name EdificioHistorico
extends RefCounted
## Piezas comunes de los EDIFICIOS históricos del Centro (palacios, casonas,
## museos, mercados) para los modelos de scripts/monumentos/modelos/. Parten de
## la huella REAL (OSM o huella ML del mapa, `k.huella()`), así que la masa y la
## colisión coinciden con la planta del edificio y con el hueco que dejó la
## exclusión en los cuadros. Todo con KitMonumento (una malla, un material).
##
## Fachada en un borde de la huella: marco local con x a lo largo del borde
## (u, de 0 a largo), y arriba, z hacia AFUERA (la calle). Así cada modelo
## describe la fachada en metros sin pensar en el giro del borde.


## Bordes de un polígono (planta local x, z): [{"a", "b": Vector2, "largo",
## "n": Vector3 hacia afuera, "xf": Transform3D del marco de fachada}].
## El marco va de a a b con z hacia afuera (se voltea el sentido si hace falta).
static func bordes(pol: PackedVector2Array) -> Array:
	pol = sin_colineales(pol)
	var r: Array = []
	var horario := KitMonumento._area(pol) < 0.0
	for i in pol.size():
		var a := pol[i]
		var b := pol[(i + 1) % pol.size()]
		var d := b - a
		if d.length() < 0.5:
			continue
		var n2 := Vector2(d.y, -d.x).normalized()
		if horario:
			n2 = -n2
		var n := Vector3(n2.x, 0, n2.y)
		var x := Vector3(d.x, 0, d.y).normalized()
		if x.cross(Vector3.UP).dot(n) < 0.0:  # que z = x × arriba quede hacia afuera
			var t := a
			a = b
			b = t
			x = -x
		r.append({"a": a, "b": b, "largo": d.length(), "n": n,
			"xf": Transform3D(Basis(x, Vector3.UP, n), Vector3(a.x, 0, a.y))})
	return r


## Quita los vértices casi alineados (las huellas de OSM parten un muro recto
## en dos o tres tramos; la fachada debe ir de punta a punta).
static func sin_colineales(pol: PackedVector2Array, tol_grados := 4.0) -> PackedVector2Array:
	var p := pol.duplicate()
	var cambio := true
	while cambio and p.size() > 3:
		cambio = false
		for i in p.size():
			var a := p[(i - 1 + p.size()) % p.size()]
			var b := p[i]
			var c := p[(i + 1) % p.size()]
			if (b - a).length() < 0.01 or (c - b).length() < 0.01 \
					or absf(rad_to_deg((b - a).angle_to(c - b))) < tol_grados:
				p.remove_at(i)
				cambio = true
				break
	return p


## El borde más largo cuya normal se parece más a `dir` (para hallar la fachada
## principal de una huella: dir = hacia la calle).
static func borde_hacia(pol: PackedVector2Array, dir: Vector3, largo_min := 6.0) -> Dictionary:
	var mejor := {}
	var puntos := -INF
	for e in bordes(pol):
		if e["largo"] < largo_min:
			continue
		var p: float = (e["n"] as Vector3).dot(dir.normalized()) * 100.0 + e["largo"] * 0.2
		if p > puntos:
			puntos = p
			mejor = e
	return mejor


## Masa del edificio: prisma de la huella de -3 m (zócalo por el relieve) a
## `alto`, azotea plana, cornisa corrida y colisión de muros en todo el borde.
static func masa(k: KitMonumento, pol: PackedVector2Array, alto: float, casilla: String, col: Color,
		cornisa := 0.45, col_azotea := Color(0.72, 0.68, 0.62), uvm := 3.0) -> void:
	k.prisma(pol, -3.0, alto, casilla, col, uvm, "liso", col_azotea)
	k.col_muros(pol, -1.0, alto)
	if cornisa > 0.0:
		for e in bordes(pol):
			k.con(e["xf"], func() -> void:
				k.caja(Vector3(e["largo"] * 0.5, alto - 0.25, 0.0), Vector3(e["largo"] + cornisa, 0.5, cornisa * 2.0), "liso",
					col.lightened(0.08), 2.0)
			)


## Fachada sobre el borde `e` (de bordes()). estilo:
##   "paso": m entre ejes de vanos; "margen": m libres en cada punta;
##   "niveles": [{"y": centro, "h": alto, "w": ancho, "cas": "vidrio"|"ventana_arco"|
##       "puerta", "balcon": bool, "fronton": bool, "marco": bool}];
##   "impostas": [y, …] (molduras corridas); "pilastras": [y0, y1] o [];
##   "col": color de marcos y molduras; "zocalo": alto del rodapié (0 = sin);
##   "saltar": [[u0, u1], …] tramos sin vanos (portadas);
##   "lejos_vanos": false = la versión lejana no lleva vanos (edificios enormes).
static func fachada(k: KitMonumento, e: Dictionary, estilo: Dictionary) -> void:
	var largo: float = e["largo"]
	var paso: float = estilo.get("paso", 4.0)
	var margen: float = estilo.get("margen", 1.5)
	var col: Color = estilo.get("col", KitMonumento.CANTERA)
	var saltar: Array = estilo.get("saltar", [])
	var util := largo - 2.0 * margen
	var n := int(floor(util / paso))
	if n < 1:
		return
	var sobra := (util - n * paso) * 0.5
	var us: Array[float] = []
	for i in n:
		var u := margen + sobra + paso * (i + 0.5)
		var libre := true
		for s in saltar:
			if u > float(s[0]) and u < float(s[1]):
				libre = false
		if libre:
			us.append(u)
	k.con(e["xf"], func() -> void:
		if not k.lejos:
			for y in estilo.get("impostas", []):
				k.caja(Vector3(largo * 0.5, float(y), 0.0), Vector3(largo, 0.3, 0.4), "liso", col, 2.0)
			var zh: float = estilo.get("zocalo", 0.0)
			if zh > 0.0:
				k.caja(Vector3(largo * 0.5, zh * 0.5 - 0.5, 0.0), Vector3(largo, zh + 1.0, 0.36), "liso", col.darkened(0.12), 2.0)
			var pil: Array = estilo.get("pilastras", [])
			if pil.size() == 2:
				for i in n + 1:
					var u := margen + sobra + paso * i
					k.caja(Vector3(u, (float(pil[0]) + float(pil[1])) * 0.5, 0.0), Vector3(0.6, float(pil[1]) - float(pil[0]), 0.36),
						"liso", col, 2.0)
		if k.lejos and not estilo.get("lejos_vanos", true):
			return
		for u in us:
			for nv in estilo.get("niveles", []):
				vano(k, Vector3(u, float(nv["y"]), 0.0), float(nv["w"]), float(nv["h"]), nv.get("cas", "vidrio"), col,
					nv.get("marco", true), nv.get("balcon", false), nv.get("fronton", false))
	)


## Vano en el marco de fachada (c = centro, en z = 0 del muro, mira a +z):
## recuadro de cantera, vidrio/puerta, cornisa o frontoncito y balcón con reja.
static func vano(k: KitMonumento, c: Vector3, w: float, h: float, cas: String, col: Color, marco := true,
		balcon := false, fronton := false) -> void:
	if k.lejos:
		k.vano(c, Vector3.BACK, w, h, cas, col)
		return
	if marco:
		k.caja(c + Vector3(0, 0, 0.02), Vector3(w + 0.5, h + 0.5, 0.12), "liso", col.lightened(0.06), 1.0)
	k.vano(c + Vector3(0, 0, 0.08), Vector3.BACK, w, h, cas, col)
	var arriba := c.y + h * 0.5 + 0.25
	if fronton:
		k.fronton(Vector3(c.x, arriba + 0.15, 0.12), 0.0, w + 0.9, 0.7, 0.24, "liso", col.lightened(0.06))
		k.caja(Vector3(c.x, arriba + 0.08, 0.14), Vector3(w + 1.0, 0.16, 0.3), "liso", col.lightened(0.06), 1.0)
	elif marco:
		k.caja(Vector3(c.x, arriba + 0.1, 0.12), Vector3(w + 0.9, 0.2, 0.3), "liso", col.lightened(0.06), 1.0)
	if balcon:
		var y0 := c.y - h * 0.5
		k.caja(Vector3(c.x, y0 - 0.1, 0.45), Vector3(w + 0.9, 0.2, 0.9), "liso", col.lightened(0.04), 1.0)
		TemploColonial.reja(k, Vector3(c.x - w * 0.5 - 0.4, 0, 0.86), Vector3(c.x + w * 0.5 + 0.4, 0, 0.86), y0, 1.0, 0.18)
		for s: float in [-1.0, 1.0]:
			TemploColonial.reja(k, Vector3(c.x + (w * 0.5 + 0.4) * s, 0, 0.05), Vector3(c.x + (w * 0.5 + 0.4) * s, 0, 0.86), y0, 1.0, 0.3)
	elif cas == "vidrio" and c.y < 4.0:
		# reja de ventana en planta baja
		TemploColonial.reja(k, Vector3(c.x - w * 0.5, 0, 0.18), Vector3(c.x + w * 0.5, 0, 0.18), c.y - h * 0.5, h, 0.16)


## Balaustrada corrida sobre la cornisa (en el marco de fachada), de u0 a u1.
static func balaustrada(k: KitMonumento, u0: float, u1: float, y: float, col: Color, alto := 1.0) -> void:
	k.caja(Vector3((u0 + u1) * 0.5, y + 0.1, -0.2), Vector3(u1 - u0, 0.2, 0.5), "liso", col, 2.0)
	k.caja(Vector3((u0 + u1) * 0.5, y + alto - 0.08, -0.2), Vector3(u1 - u0, 0.16, 0.5), "liso", col, 2.0)
	if k.lejos:
		k.caja(Vector3((u0 + u1) * 0.5, y + alto * 0.5, -0.25), Vector3(u1 - u0, alto - 0.3, 0.2), "liso", col.darkened(0.1), 2.0)
		return
	var n := int((u1 - u0) / 0.5)
	for i in n + 1:
		var u := lerpf(u0 + 0.2, u1 - 0.2, float(i) / maxf(1.0, n))
		k.cilindro(Vector3(u, y + 0.2, -0.2), 0.11, 0.08, 0.0, alto - 0.36, 4, "liso", col, 1.0, false)
	# pilares cada ~4 m
	var m := maxi(1, int((u1 - u0) / 4.0))
	for i in m + 1:
		k.caja(Vector3(lerpf(u0 + 0.25, u1 - 0.25, float(i) / m), y + alto * 0.5, -0.2), Vector3(0.5, alto, 0.5), "liso", col, 1.0)


## Portada neoclásica en el marco de fachada, centrada en u: dos pares de
## columnas (o pilastras) de 0 a `alto`, entablamento y frontón; puerta de arco.
static func portada(k: KitMonumento, u: float, ancho: float, alto: float, col: Color, columnas := true,
		puerta_w := 2.8, puerta_h := 4.8, fronton := true) -> void:
	k.caja(Vector3(u, alto * 0.5, 0.25), Vector3(ancho, alto, 0.5), "sillar", col, 2.0)
	k.vano(Vector3(u, puerta_h * 0.5, 0.5), Vector3.BACK, puerta_w, puerta_h, "puerta", col)
	for s: float in [-1.0, 1.0]:
		for dx: float in [ancho * 0.5 - 0.6, ancho * 0.5 - 1.7]:
			var p := Vector3(u + dx * s, 0, 0.85)
			if columnas:
				k.columna(p, alto - 0.6, 0.3, "liso", col.lightened(0.08))
			else:
				k.caja(p + Vector3(0, (alto - 0.6) * 0.5, -0.2), Vector3(0.7, alto - 0.6, 0.4), "liso", col.lightened(0.08), 1.0)
		k.col_caja(Vector3(u + (ancho * 0.5 - 1.15) * s, alto * 0.5, 0.85), Vector3(2.0, alto, 0.7))
	k.caja(Vector3(u, alto - 0.3, 0.6), Vector3(ancho + 0.4, 0.6, 1.2), "liso", col.lightened(0.06), 1.5)
	if fronton:
		k.fronton(Vector3(u, alto, 0.6), 0.0, ancho + 0.4, ancho * 0.22, 1.1, "liso", col.lightened(0.06))


## Asta bandera con bandera de México (tres franjas) en el marco de fachada.
static func asta(k: KitMonumento, c: Vector3, alto := 6.0) -> void:
	k.barra(c, c + Vector3(0, alto, 0), 0.06, 4, "metal", Color(0.85, 0.85, 0.85))
	if k.lejos:
		return
	var cols := [Color(0.0, 0.42, 0.25), Color(0.95, 0.95, 0.95), Color(0.8, 0.1, 0.15)]
	for i in 3:
		k.caja(c + Vector3(0.45 + 0.5 * i, alto - 0.75, 0), Vector3(0.5, 1.4, 0.03), "liso", cols[i], 1.0)


## Casona alrededor de un patio: crujías de `ala` m de fondo en el rectángulo
## (x0, z0)–(x1, z1), patio con piso de cantera, corredor de arcos en sus
## cuatro lados y una fuente. Colisión de cada crujía.
static func casona(k: KitMonumento, x0: float, z0: float, x1: float, z1: float, alto: float, ala: float,
		casilla: String, col: Color, niveles_patio := 1) -> void:
	var alas := [[x0, z0, x1, z0 + ala], [x0, z1 - ala, x1, z1], [x0, z0 + ala, x0 + ala, z1 - ala], [x1 - ala, z0 + ala, x1, z1 - ala]]
	for a in alas:
		k.prisma(KitMonumento.rect(a[0], a[1], a[2], a[3]), -3.0, alto, casilla, col, 3.0, "liso", Color(0.7, 0.62, 0.55))
		k.col_caja(Vector3((a[0] + a[2]) * 0.5, alto * 0.5, (a[1] + a[3]) * 0.5), Vector3(a[2] - a[0], alto, a[3] - a[1]))
	var px0 := x0 + ala
	var px1 := x1 - ala
	var pz0 := z0 + ala
	var pz1 := z1 - ala
	if px1 - px0 < 4.0 or pz1 - pz0 < 4.0 or k.lejos:
		return
	k.tapa_plana(KitMonumento.rect(px0, pz0, px1, pz1), 0.05, "cantera_gris_piso", Color(1, 1, 1), 3.0)
	var c := Vector3((px0 + px1) * 0.5, 0.05, (pz0 + pz1) * 0.5)
	k.cilindro(c, 1.1, 1.1, 0.0, 0.6, 8, "sillar", col, 1.0)
	k.cilindro(c, 0.9, 0.9, 0.5, 0.55, 8, "agua", Color(1, 1, 1), 1.0)
	k.col_cilindro(c, 1.1, 0.7)
	# corredor de arcos (2.4 m adentro de cada crujía)
	var g := 2.4
	var lados := [[Vector3(c.x, 0, pz0 + g), 0.0, px1 - px0 - 2.0 * g], [Vector3(c.x, 0, pz1 - g), 180.0, px1 - px0 - 2.0 * g],
		[Vector3(px0 + g, 0, c.z), -90.0, pz1 - pz0 - 2.0 * g], [Vector3(px1 - g, 0, c.z), 90.0, pz1 - pz0 - 2.0 * g]]
	var h := minf(alto / niveles_patio, 5.0)
	for l in lados:
		var ancho: float = l[2]
		if ancho < 3.0:
			continue
		var n := maxi(1, int(round(ancho / 3.2)))
		var paso := ancho / n
		for nv in niveles_patio:
			var huecos := []
			for i in n:
				huecos.append([-ancho * 0.5 + paso * (i + 0.5), paso - 0.7, h * 0.55])
			k.muro_arcos(l[0] + Vector3(0, h * nv, 0), l[1], ancho + 0.6, h, 0.45, huecos, "sillar", col.lightened(0.05), 2.0)
		for i in n + 1:
			var p: Vector3 = l[0] + KitMonumento.giro_y(l[1]).basis * Vector3(-ancho * 0.5 + paso * i, 0, 0)
			k.col_caja(p + Vector3(0, h * 0.5, 0), Vector3(0.6, h, 0.6), l[1])
	for y in niveles_patio:
		k.caja(Vector3(c.x, h * (y + 1) - 0.1, pz0 + g * 0.5), Vector3(px1 - px0, 0.2, g), "liso", col, 2.0, true)
		k.caja(Vector3(c.x, h * (y + 1) - 0.1, pz1 - g * 0.5), Vector3(px1 - px0, 0.2, g), "liso", col, 2.0, true)
		k.caja(Vector3(px0 + g * 0.5, h * (y + 1) - 0.1, c.z), Vector3(g, 0.2, pz1 - pz0 - 2.0 * g), "liso", col, 2.0, true)
		k.caja(Vector3(px1 - g * 0.5, h * (y + 1) - 0.1, c.z), Vector3(g, 0.2, pz1 - pz0 - 2.0 * g), "liso", col, 2.0, true)
