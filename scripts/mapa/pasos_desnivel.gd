class_name PasosDesnivel
extends RefCounted
## Pasos a desnivel en el generador de cuadros (scripts/herramientas/generar_cuadros.gd):
## puentes vehiculares (losa, barandal, pilas), rampas (terraplén con muros) y
## pasos deprimidos/túneles (trinchera con muros y parapeto, piso abajo, parte
## techada con techo y portales). El terreno (dibujo y colisión) se corta donde
## la trinchera está abierta. Los datos vienen del importador (mapa/desnivel.py):
## en cada tramo de calle "y" = [dy inicio, dy fin] sobre el terreno, "nv" =
## nivel, "cr" = cruces con otro nivel, "m" = inglete; y en el cuadro "dv" = los
## tramos de trinchera (de este cuadro o vecinos) que lo tocan.
## Parámetros: "desnivel" en mapa/config_mapa.json. Ver docs/pasos_desnivel.md.

var g: Object               # el generador (sus _h, _nrm, _tri, _v, CASILLAS…)
var c: Dictionary           # config "desnivel"
var huecos: Array[PackedVector2Array] = []   # trinchera abierta (coords locales del cuadro)
var _cajas: Array[Rect2] = []
var _col_concreto := Color(0.64, 0.63, 0.6)
var _col_muro := Color(0.58, 0.57, 0.54)
var _col_abajo := Color(0.42, 0.41, 0.4)
var stats := {"tramos": 0, "pilas": 0, "huecos": 0}
var K: Dictionary            # constantes del generador (Y_CALLE, PRINCIPALES…)


func _init(gen: Object, config: Dictionary) -> void:
	g = gen
	c = config
	K = gen.get_script().get_script_constant_map()


func hay_huecos() -> bool:
	return not huecos.is_empty()


## ¿El tramo de calle va a desnivel (lo dibuja esta clase en vez de _cinta/_banquetas)?
static func es_desnivel(tramo: Dictionary) -> bool:
	if not tramo.has("y"):
		return false
	var y: Array = tramo["y"]
	return int(tramo.get("nv", 0)) != 0 or absf(float(y[0])) > 0.05 or absf(float(y[1])) > 0.05


## Lee los huecos de trinchera del cuadro ("dv").
func preparar(d: Dictionary, origen: Vector2) -> void:
	huecos.clear()
	_cajas.clear()
	for t: Dictionary in d.get("dv", []):
		var y: Array = t["y"]
		if float(y[0]) >= -0.02 and float(y[1]) >= -0.02:
			continue
		var e := _esquinas(t, origen, false)
		if e.is_empty():
			continue
		for iv in _abiertos(t):
			var q := PackedVector2Array([e[0].lerp(e[1], iv.x), e[0].lerp(e[1], iv.y), e[3].lerp(e[2], iv.y), e[3].lerp(e[2], iv.x)])
			if g._area(q) < 0.01:
				continue
			if Geometry2D.is_polygon_clockwise(q):
				q.reverse()
			huecos.append(q)
			var r := Rect2(q[0], Vector2.ZERO)
			for p in q:
				r = r.expand(p)
			_cajas.append(r)
	stats["huecos"] += huecos.size()


## Esquinas [izq inicio, izq fin, der fin, der inicio] del tramo (con inglete).
## `alargar`: sin inglete y casi al ras, se alarga media anchura (como _cinta) para
## tapar la junta con la calle que sigue.
func _esquinas(t: Dictionary, origen: Vector2, alargar: bool) -> PackedVector2Array:
	var s: Array = t["s"]
	var p0 := Vector2(s[0], s[1]) - origen
	var p1 := Vector2(s[2], s[3]) - origen
	var largo := p0.distance_to(p1)
	if largo < 0.05:
		return PackedVector2Array()
	var u := (p1 - p0) / largo
	var n := Vector2(-u.y, u.x) * float(t["w"]) * 0.5
	var m: Array = t.get("m", [0.0, 0.0, 0.0, 0.0])
	var y: Array = t["y"]
	var e0 := 0.0
	var e1 := 0.0
	if alargar:
		if float(m[0]) == 0.0 and float(m[1]) == 0.0 and absf(float(y[0])) < 0.3:
			e0 = float(t["w"]) * 0.5
		if float(m[2]) == 0.0 and float(m[3]) == 0.0 and absf(float(y[1])) < 0.3:
			e1 = float(t["w"]) * 0.5
	return PackedVector2Array([p0 + n + u * (float(m[0]) - e0), p1 + n + u * (float(m[2]) + e1),
		p1 - n + u * (float(m[3]) + e1), p0 - n + u * (float(m[1]) - e0)])


## Intervalos [t0, t1] (Vector2) abiertos al cielo: todo, menos lo techado de un túnel.
func _abiertos(t: Dictionary) -> Array[Vector2]:
	var res: Array[Vector2] = []
	var cr: Array = t.get("cr", []) if int(t.get("nv", 0)) < 0 else []
	var a := 0.0
	for iv in cr:
		if float(iv[0]) > a + 1e-3:
			res.append(Vector2(a, float(iv[0])))
		a = maxf(a, float(iv[1]))
	if a < 1.0 - 1e-3:
		res.append(Vector2(a, 1.0))
	return res


func _en(tv: float, ivs: Array) -> bool:
	for iv in ivs:
		if tv >= float(iv[0]) and tv <= float(iv[1]):
			return true
	return false


# ------------------------------------------------------------------ terreno

## Piso del cuadro con la trinchera recortada (en vez de _suelo). Celda por
## celda; las que tocan un hueco se recortan exacto.
func suelo(st: SurfaceTool, k: Vector2i, origen: Vector2, natural: bool) -> int:
	var cas: Vector2 = g.CASILLAS["pasto" if natural else "patio"]
	var cas_monte: Vector2 = g.CASILLAS["pasto"]
	var m: float = float(g.tex.get("monte_m", 12.0)) if natural else float(g.tex["patio_m"])
	var tris := 0
	for tri in _tris_terreno(k):
		var p3: Array = []
		var ns: Array = []
		var uv: Array = []
		for q: Vector2 in tri:
			p3.append(Vector3(q.x, g._h(q), q.y))
			ns.append(g._nrm(q))
			uv.append((q + origen) / m)
		var cara := absf((p3[1] - p3[0]).cross(p3[2] - p3[0]).normalized().y)
		g._tri_suave(st, p3, ns, uv, Color.WHITE, cas_monte if cara < K["PENDIENTE_MONTE"] else cas)
		tris += 1
	return tris


## Colisión del piso con la trinchera recortada (ConcavePolygonShape3D en vez del
## HeightMapShape3D: solo en los cuadros con hueco).
func colision_suelo(k: Vector2i) -> CollisionShape3D:
	var dy := float(g.rel.get("alto_colision_piso_m", 0.1))
	var caras := PackedVector3Array()
	for tri in _tris_terreno(k):
		for q: Vector2 in tri:
			caras.append(Vector3(q.x, g._h(q) + dy, q.y))
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = true
	forma.set_faces(caras)
	var cs := CollisionShape3D.new()
	cs.name = "Terreno"
	cs.shape = forma
	return cs


## Triángulos del terreno (rejilla del relieve, diagonal NE–SO) menos los huecos.
func _tris_terreno(_k: Vector2i) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var n: int = Relieve.muestras_por_lado()
	var paso: float = g._paso
	for f in n - 1:
		for cc in n - 1:
			var q00 := Vector2(cc * paso, f * paso)
			var q10 := q00 + Vector2(paso, 0)
			var q01 := q00 + Vector2(0, paso)
			var q11 := q00 + Vector2(paso, paso)
			for tri in [PackedVector2Array([q00, q10, q01]), PackedVector2Array([q10, q11, q01])]:
				res.append_array(recortar(tri))
	return res


## Triángulo menos los huecos -> triángulos. Si un hueco queda entero adentro
## (el recorte daría un polígono con agujero), se parte el triángulo en 4 y se repite.
func recortar(tri: PackedVector2Array, nivel := 0) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var caja := Rect2(tri[0], Vector2.ZERO)
	for q in tri:
		caja = caja.expand(q)
	var piezas: Array[PackedVector2Array] = [tri]
	var toco := false
	for h in huecos.size():
		if not _cajas[h].intersects(caja):
			continue
		toco = true
		var nuevas: Array[PackedVector2Array] = []
		for p in piezas:
			var adentro := true
			for q in huecos[h]:
				if not Geometry2D.is_point_in_polygon(q, p):
					adentro = false
					break
			if adentro:
				if nivel >= 4:
					return res  # (muy chico: se deja el hueco sin ese pedacito)
				var a := tri[0]
				var b := tri[1]
				var c3 := tri[2]
				var ab := (a + b) * 0.5
				var bc := (b + c3) * 0.5
				var ca := (c3 + a) * 0.5
				for sub in [PackedVector2Array([a, ab, ca]), PackedVector2Array([ab, b, bc]),
						PackedVector2Array([ca, bc, c3]), PackedVector2Array([ab, bc, ca])]:
					res.append_array(recortar(sub, nivel + 1))
				return res
			for r: PackedVector2Array in Geometry2D.clip_polygons(p, huecos[h]):
				nuevas.append(r)
		piezas = nuevas
		if piezas.is_empty():
			return res
	if not toco:
		res.append(tri)
		return res
	for p in piezas:
		if p.size() == 3:
			if g._area(p) > 1e-4:
				res.append(p)
			continue
		var idx := Geometry2D.triangulate_polygon(p)
		for i in range(0, idx.size(), 3):
			var t := PackedVector2Array([p[idx[i]], p[idx[i + 1]], p[idx[i + 2]]])
			if g._area(t) > 1e-4:
				res.append(t)
	return res


## Polígono (área: plaza, parque) menos los huecos -> triángulos.
func recortar_poligono(pol: PackedVector2Array) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var idx := Geometry2D.triangulate_polygon(pol)
	for i in range(0, idx.size(), 3):
		res.append_array(recortar(PackedVector2Array([pol[idx[i]], pol[idx[i + 1]], pol[idx[i + 2]]])))
	return res


## ¿El punto local cae en un hueco de trinchera?
func en_hueco(p: Vector2) -> bool:
	for h in huecos.size():
		if _cajas[h].has_point(p) and Geometry2D.is_point_in_polygon(p, huecos[h]):
			return true
	return false


# ------------------------------------------------------------------ tramos

## Dibuja un tramo a desnivel (arroyo, losa/barandal/pilas o muros/techo) y mete
## su colisión en `paredes`.
func tramo(st: SurfaceTool, t: Dictionary, origen: Vector2, paredes: PackedVector3Array) -> void:
	var e := _esquinas(t, origen, true)
	if e.is_empty():
		return
	stats["tramos"] += 1
	var s: Array = t["s"]
	var p0 := Vector2(s[0], s[1]) - origen
	var p1 := Vector2(s[2], s[3]) - origen
	var largo := p0.distance_to(p1)
	var y: Array = t["y"]
	var y0 := float(y[0])
	var y1 := float(y[1])
	var nv := int(t.get("nv", 0))
	var cr: Array = t.get("cr", [])
	var principal: bool = t["t"] in K["PRINCIPALES"]
	var ys: float = K["Y_PRINCIPAL"] if principal else K["Y_CALLE"]
	var cas_calle: Vector2 = g.CASILLAS["avenida" if principal else "calle"]
	var cas_liso: Vector2 = g.CASILLAS["liso"]
	var arriba := maxf(y0, y1) > 0.3 or nv > 0
	var abajo := minf(y0, y1) < -0.05 or nv < 0
	var losa := float(c.get("losa_m", 1.1))
	var baran := float(c.get("barandal_m", 1.0))
	var grueso := float(c.get("ancho_barandal_m", 0.3))
	var despeje := float(c.get("despeje_tunel_m", 5.0))
	var parapeto := float(c.get("parapeto_trinchera_m", 1.0))
	var metros: float = float(g.tex["largo_raya_calle_m"])
	# cortes a lo largo: rejilla del relieve (~paso) y las orillas de lo techado
	var ts: Array[float] = [0.0, 1.0]
	var n_div := maxi(1, ceili(largo / g._paso))
	for i in range(1, n_div):
		ts.append(float(i) / n_div)
	if nv < 0:
		for iv in cr:
			for v in iv:
				if float(v) > 1e-3 and float(v) < 1.0 - 1e-3:
					ts.append(float(v))
	ts.sort()
	var techado := func(tm: float) -> bool: return nv < 0 and _en(tm, cr)
	# a lo largo: t del tramo -> punto de la orilla izquierda / derecha
	for i in ts.size() - 1:
		var ta: float = ts[i]
		var tb: float = ts[i + 1]
		if tb - ta < 1e-4:
			continue
		var la := e[0].lerp(e[1], ta)
		var lb := e[0].lerp(e[1], tb)
		var ra := e[3].lerp(e[2], ta)
		var rb := e[3].lerp(e[2], tb)
		var dya := lerpf(y0, y1, ta)
		var dyb := lerpf(y0, y1, tb)
		var yla: float = g._h(la) + dya + ys
		var ylb: float = g._h(lb) + dyb + ys
		var yra: float = g._h(ra) + dya + ys
		var yrb: float = g._h(rb) + dyb + ys
		var LA := Vector3(la.x, yla, la.y)
		var LB := Vector3(lb.x, ylb, lb.y)
		var RA := Vector3(ra.x, yra, ra.y)
		var RB := Vector3(rb.x, yrb, rb.y)
		# arroyo (raya: u de 0 a 1 a lo ancho, v a lo largo)
		var va := ta * largo / metros
		var vb := tb * largo / metros
		_quad(st, LA, LB, RB, RA, [Vector2(0, va), Vector2(0, vb), Vector2(1, vb), Vector2(1, va)], Vector3.UP, Color.WHITE, cas_calle)
		paredes.append_array([LA, LB, RB, LA, RB, RA])
		var cubierto: bool = techado.call((ta + tb) * 0.5)
		for lado in 2:
			var a3 := LA if lado == 0 else RA
			var b3 := LB if lado == 0 else RB
			var a2 := la if lado == 0 else ra
			var b2 := lb if lado == 0 else rb
			var centro := (LA + LB + RA + RB) * 0.25
			var afuera := Vector3(a3.x + b3.x - 2.0 * centro.x, 0, a3.z + b3.z - 2.0 * centro.z).normalized()
			var ha: float = g._h(a2)
			var hb: float = g._h(b2)
			if arriba:
				# barandal (parapeto de concreto) con su colisión
				var ia := a3 - afuera * grueso
				var ib := b3 - afuera * grueso
				var up := Vector3.UP * baran
				_quad(st, ia, ib, ib + up, ia + up, [], -afuera, _col_concreto, cas_liso)
				_quad(st, ia + up, ib + up, b3 + up, a3 + up, [], Vector3.UP, _col_concreto, cas_liso)
				paredes.append_array([ia, ib, ib + up, ia, ib + up, ia + up])
				# cara de afuera: del barandal hasta abajo de la losa (o hasta el terreno en la rampa)
				var fa := maxf(a3.y - losa, ha) if nv > 0 else ha
				var fb := maxf(b3.y - losa, hb) if nv > 0 else hb
				var a_bajo := Vector3(a3.x, fa, a3.z)
				var b_bajo := Vector3(b3.x, fb, b3.z)
				_quad(st, a_bajo, b_bajo, b3 + up, a3 + up, [], afuera, _col_concreto, cas_liso)
				if nv <= 0:
					paredes.append_array([a_bajo, b_bajo, b3 + up, a_bajo, b3 + up, a3 + up])
			elif abajo:
				var techo := despeje
				if cubierto:
					# muro hasta el techo
					var ta3 := Vector3(a3.x, a3.y + techo, a3.z)
					var tb3 := Vector3(b3.x, b3.y + techo, b3.z)
					_quad(st, a3, b3, tb3, ta3, [], -afuera, _col_muro, cas_liso)
					paredes.append_array([a3, b3, tb3, a3, tb3, ta3])
				else:
					# muro de la trinchera hasta el terreno + parapeto arriba
					var ga := Vector3(a3.x, ha, a3.z)
					var gb := Vector3(b3.x, hb, b3.z)
					var up := Vector3.UP * parapeto
					if ha > a3.y + 0.01 or hb > b3.y + 0.01:
						_quad(st, a3, b3, gb, ga, [], -afuera, _col_muro, cas_liso)
						paredes.append_array([a3, b3, gb, a3, gb, ga])
					var oa := ga + afuera * grueso
					var ob := gb + afuera * grueso
					_quad(st, ga, gb, gb + up, ga + up, [], -afuera, _col_concreto, cas_liso)
					_quad(st, ga + up, gb + up, ob + up, oa + up, [], Vector3.UP, _col_concreto, cas_liso)
					_quad(st, oa, ob, ob + up, oa + up, [], afuera, _col_concreto, cas_liso)
					paredes.append_array([ga, gb, gb + up, ga, gb + up, ga + up])
		if arriba and nv > 0:
			# panza de la losa (se ve desde la calle de abajo)
			var d := Vector3.DOWN * losa
			if LA.y - losa > g._h(la) + 0.1 or RB.y - losa > g._h(rb) + 0.1:
				_quad(st, LA + d, LB + d, RB + d, RA + d, [], Vector3.DOWN, _col_abajo, cas_liso)
		if abajo and cubierto:
			var tv := Vector3.UP * despeje
			_quad(st, LA + tv, LB + tv, RB + tv, RA + tv, [], Vector3.DOWN, _col_abajo, cas_liso)
			paredes.append_array([LA + tv, LB + tv, RB + tv, LA + tv, RB + tv, RA + tv])
	# portales: donde lo techado se abre, cara del techo al terreno
	if nv < 0:
		for iv in cr:
			for k in 2:
				var tm := float(iv[k])
				if tm <= 1e-3 or tm >= 1.0 - 1e-3:
					continue
				var l := e[0].lerp(e[1], tm)
				var r := e[3].lerp(e[2], tm)
				var dy := lerpf(y0, y1, tm)
				var lt := Vector3(l.x, g._h(l) + dy + ys + despeje, l.y)
				var rt := Vector3(r.x, g._h(r) + dy + ys + despeje, r.y)
				var lg := Vector3(l.x, g._h(l), l.y)
				var rg := Vector3(r.x, g._h(r), r.y)
				if lg.y <= lt.y and rg.y <= rt.y:
					continue
				var dir := (e[1] - e[0]).normalized() * (-1.0 if k == 0 else 1.0)
				_quad(st, lt, rt, rg, lg, [], Vector3(dir.x, 0, dir.y), _col_muro, cas_liso)
	if nv > 0:
		_pilas(st, t, e, largo, y0, y1, ys, losa, cr, paredes)


## Pilas bajo la losa, cada pila_cada_m, fuera de las calles de abajo.
func _pilas(st: SurfaceTool, t: Dictionary, e: PackedVector2Array, largo: float, y0: float, y1: float, ys: float,
		losa: float, cr: Array, paredes: PackedVector3Array) -> void:
	var cada := float(c.get("pila_cada_m", 24.0))
	var ancho := float(c.get("ancho_pila_m", 1.4))
	var w := float(t["w"])
	var n_p := maxi(1, roundi(largo / cada))
	var u := (e[1] - e[0]).normalized()
	for k in n_p:
		var tm := (k + 0.5) / n_p
		if _en(tm, cr):
			continue
		var izq := e[0].lerp(e[1], tm)
		var der := e[3].lerp(e[2], tm)
		var posiciones: Array[Vector2] = []
		if w >= float(c.get("pila_doble_desde_m", 14.0)):
			posiciones = [izq.lerp(der, 0.25), izq.lerp(der, 0.75)]
		else:
			posiciones = [(izq + der) * 0.5]
		var dy := lerpf(y0, y1, tm)
		for p in posiciones:
			var piso: float = g._h(p)
			var tope: float = piso + dy + ys - losa
			if tope - piso < 1.5:
				continue
			_caja(st, p, u, ancho * 0.5, piso - 0.3, tope, paredes)
			stats["pilas"] += 1


## Caja vertical (pila) centrada en p, de y0 a y1, orientada con u.
func _caja(st: SurfaceTool, p: Vector2, u: Vector2, r: float, y0: float, y1: float, paredes: PackedVector3Array) -> void:
	var v := Vector2(-u.y, u.x)
	var esq := [p + (u + v) * r, p + (u - v) * r, p + (-u - v) * r, p + (-u + v) * r]
	var cas: Vector2 = g.CASILLAS["liso"]
	for k in 4:
		var a: Vector2 = esq[k]
		var b: Vector2 = esq[(k + 1) % 4]
		var n2 := ((a + b) * 0.5 - p).normalized()
		var A := Vector3(a.x, y0, a.y)
		var B := Vector3(b.x, y0, b.y)
		var B1 := Vector3(b.x, y1, b.y)
		var A1 := Vector3(a.x, y1, a.y)
		_quad(st, A, B, B1, A1, [], Vector3(n2.x, 0, n2.y), _col_concreto, cas)
		paredes.append_array([A, B, B1, A, B1, A1])


## Cuadrilátero (a, b, c, d) con la cara hacia `n` (dos triángulos).
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c3: Vector3, d: Vector3, uv: Array, n: Vector3, col: Color, cas: Vector2) -> void:
	var u: Array = uv if uv.size() == 4 else [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var nn := n
	if n == Vector3.UP or n == Vector3.DOWN:
		var cara := (b - a).cross(d - a)
		if cara.length_squared() > 1e-8:
			nn = cara.normalized()
			if nn.dot(n) < 0.0:
				nn = -nn
	g._tri(st, [a, b, c3], [u[0], u[1], u[2]], nn, col, cas)
	g._tri(st, [a, c3, d], [u[0], u[2], u[3]], nn, col, cas)
