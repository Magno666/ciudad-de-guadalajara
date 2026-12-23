class_name FerrocarrilVisible
extends RefCounted
## Vías del ferrocarril de carga (mapa/transporte/ferrocarril.json, extractor
## mapa/transporte/extraer_ferrocarril.py): troncales, patio de Guadalajara,
## espuelas. Por cuadro, dentro de la malla del transporte (1 draw call + 2 de
## las franjas con textura de balasto y durmientes): terraplén, rieles, puentes,
## cruces a nivel con plumas y señales, y furgones/góndolas/tolvas estacionados
## en el patio. Sin marcas: el letrero dice «Ferrocarril» (Ferromex es marca).

const TROCHA := 1.435
const PASO := 8.0               ## densificado (m) para seguir el relieve
## Los tramos «e» de OSM son puentes cortos (~45 m) donde la CALLE pasa abajo; las
## calles de los cuadros no se hunden, así que la vía no se levanta (saldría una
## joroba de 6 m en 20 m): va a nivel con losa de concreto y pretiles de puente.
const ALTO_PUENTE := 0.0
const RAMPA_PUENTE := 45.0
const LARGO_CARRO := 17.5
const HUECO_CARRO := 1.4
const COL_BALASTO := Color(0.42, 0.4, 0.37)
const COL_RIEL := Color(0.36, 0.3, 0.26)
const COL_RIEL_VIEJO := Color(0.42, 0.26, 0.16)
const COL_CONCRETO := Color(0.6, 0.6, 0.58)
const COL_FURGON := [Color(0.45, 0.2, 0.12), Color(0.55, 0.32, 0.16), Color(0.62, 0.5, 0.25), Color(0.35, 0.38, 0.42), Color(0.3, 0.22, 0.16)]
const COL_GONDOLA := [Color(0.18, 0.18, 0.19), Color(0.4, 0.22, 0.14), Color(0.3, 0.32, 0.3)]
const COL_TOLVA := [Color(0.72, 0.72, 0.7), Color(0.6, 0.62, 0.64), Color(0.66, 0.6, 0.48)]
## letreros genéricos (el name de OSM trae marcas)
## cruces con calle (a nivel o no) para no dejar carros parados encima
static var _cruces_pos: PackedVector2Array = PackedVector2Array()

const NOMBRES := {"way/1254502469": "Patio del Ferrocarril", "way/149816275": "Estación del Tren Turístico"}


## Carga las vías a menos de `radio` m del origen, densificadas.
## `ocupadas`: vías de OSM por donde circula el tren de carga (TrenCarga): ahí
## no se estacionan carros.
static func desde_json(d: Dictionary, radio: float, ocupadas: Dictionary = {}) -> Dictionary:
	var vias: Array = []
	for v: Dictionary in d.get("vias", []):
		var raw: Array = v.get("p", [])
		if raw.size() < 2:
			continue
		var pts := PackedVector2Array()
		for i in raw.size():
			var q := Vector2(float(raw[i][0]), float(raw[i][1]))
			if i > 0:
				var a := pts[pts.size() - 1]
				var n := int(a.distance_to(q) / PASO)
				for j in range(1, n + 1):
					pts.append(a.lerp(q, float(j) / (n + 1)))
			pts.append(q)
		var cerca := false
		for q in pts:
			if q.length() < radio:
				cerca = true
				break
		if not cerca:
			continue
		var s := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			s.append(s[i - 1] + pts[i - 1].distance_to(pts[i]))
		vias.append({"osm": str(v.get("osm", "")), "uso": str(v.get("uso", "")), "n": str(v.get("n", "c")),
			"pts": pts, "s": s, "semilla": absi(hash(str(v.get("osm", "")))),
			"ruta": ocupadas.has(str(v.get("osm", "")))})
	var cruces: Array = []
	_cruces_pos = PackedVector2Array()
	for c: Dictionary in d.get("cruces", []):
		var p := Vector2(float(c["pos"][0]), float(c["pos"][1]))
		if p.length() < radio + 500.0:
			_cruces_pos.append(p)
		if c.get("tipo", "") == "a_nivel" and p.length() < radio:
			cruces.append({"pos": p, "calle": str(c.get("calle", ""))})
	var letreros: Array = []
	for e: Dictionary in d.get("estaciones", []):
		var p := Vector2(float(e["pos"][0]), float(e["pos"][1]))
		if p.length() < radio and NOMBRES.has(str(e.get("osm", ""))):
			letreros.append({"pos": p, "nombre": NOMBRES[str(e["osm"])]})
	return {"vias": vias, "cruces": cruces, "letreros": letreros}


## Cuadro -> [[índice de vía, i0, i1], ...]: tramos seguidos cuyo segmento cae
## (por su punto medio) en el cuadro; cada segmento va en un solo cuadro.
static func indexar(vias: Array, tam: float) -> Dictionary:
	var out := {}
	for vi in vias.size():
		var pts: PackedVector2Array = vias[vi]["pts"]
		var k_ant := Vector2i(1 << 30, 0)
		var ini := 0
		for i in pts.size() - 1:
			var mid := (pts[i] + pts[i + 1]) * 0.5
			var k := Vector2i(floori(mid.x / tam), floori(mid.y / tam))
			if k != k_ant:
				if i > 0:
					_agregar(out, k_ant, [vi, ini, i])
				ini = i
				k_ant = k
		_agregar(out, k_ant, [vi, ini, pts.size() - 1])
	return out


static func _agregar(out: Dictionary, k: Vector2i, tramo: Array) -> void:
	if not out.has(k):
		out[k] = []
	(out[k] as Array).append(tramo)


## Altura de la vía sobre el terreno en s (puentes: rampa dentro del tramo «e»).
static func _alza(via: Dictionary, s: float) -> float:
	if via["n"] != "e":
		return 0.0
	var total: float = (via["s"] as PackedFloat32Array)[(via["s"] as PackedFloat32Array).size() - 1]
	var r := minf(RAMPA_PUENTE, total * 0.45)
	return ALTO_PUENTE * clampf(minf(s, total - s) / maxf(r, 1.0), 0.0, 1.0)


static func armar(m: MallaTransporte, raiz: Node3D, fc: Dictionary, tramos: Array, cruces: Array, letreros: Array,
		origen: Vector3, letrero: Callable) -> void:
	for t: Array in tramos:
		_tramo(m, fc["vias"][t[0]], int(t[1]), int(t[2]), origen)
	for c: Dictionary in cruces:
		_cruce(m, fc["vias"], c, origen)
	for l: Dictionary in letreros:
		var p: Vector2 = l["pos"]
		var y := Relieve.altura(p.x, p.y)
		letrero.call(raiz, "%s\nFerrocarril" % l["nombre"], Vector3(p.x - origen.x, y - origen.y + 7.0, p.y - origen.z),
			Vector3(p.x - origen.x + 5.0, y - origen.y + 7.0, p.y - origen.z), 0.8)


static func _tramo(m: MallaTransporte, via: Dictionary, i0: int, i1: int, origen: Vector3) -> void:
	var pts: PackedVector2Array = via["pts"]
	var ss: PackedFloat32Array = via["s"]
	var vieja: bool = via["uso"] == "abandonada"
	var p3 := []
	var ders := []
	var s_l := []
	var marcos := []
	var alzas := []
	for i in range(i0, i1 + 1):
		var q := pts[i]
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var r := Vector3(-dir.y, 0, dir.x)
		var alza := _alza(via, ss[i])
		var y := Relieve.altura(q.x, q.y) + 0.32 + alza
		var p := Vector3(q.x - origen.x, y - origen.y, q.y - origen.z)
		p3.append(p)
		ders.append(r)
		s_l.append(ss[i])
		marcos.append([p, r, Vector3.UP])
		alzas.append(alza)
	if p3.size() < 2:
		return
	# terraplén de balasto (en puente: losa de concreto con pretiles)
	var en_puente: bool = via["n"] == "e"
	if en_puente:
		m.extruir(marcos, PackedVector2Array([Vector2(-2.6, -0.05), Vector2(2.6, -0.05), Vector2(2.6, -1.1), Vector2(-2.6, -1.1)]), COL_CONCRETO, true)
		for lado: float in [-1.0, 1.0]:
			m.extruir(marcos, PackedVector2Array([Vector2(lado * 2.6, -0.05), Vector2(lado * 2.6, 1.0), Vector2(lado * 2.35, 1.0), Vector2(lado * 2.35, -0.05)]), COL_CONCRETO.lightened(0.05))
		# pilas cada ~16 m donde ya va alto
		for i in range(0, p3.size(), 2):
			if float(alzas[i]) > 3.0:
				var base: Vector3 = p3[i] - Vector3(0, float(alzas[i]) + 0.32, 0)
				m.caja(base + Vector3(0, (float(alzas[i]) - 0.8) * 0.5, 0), Basis(ders[i], Vector3.UP, (ders[i] as Vector3).cross(Vector3.UP)).orthonormalized(),
					Vector3(4.2, float(alzas[i]) - 0.8, 1.2), COL_CONCRETO.darkened(0.1), false, true)
	else:
		m.extruir(marcos, PackedVector2Array([Vector2(-2.3, -0.75), Vector2(-1.5, -0.02), Vector2(1.5, -0.02), Vector2(2.3, -0.75)]),
			COL_BALASTO.darkened(0.12 if vieja else 0.0))
		m.vt.franja(ViaTexturada.BALASTO, p3, ders, s_l, 3.0, 0.0, -0.01)
	m.vt.franja(ViaTexturada.DURMIENTES, p3, ders, s_l, 2.6, 0.0, 0.005)
	for lado: float in [-1.0, 1.0]:
		var x := lado * TROCHA * 0.5
		m.extruir(marcos, PackedVector2Array([Vector2(x - 0.04, 0.0), Vector2(x - 0.04, 0.17), Vector2(x + 0.04, 0.17), Vector2(x + 0.04, 0.0)]),
			COL_RIEL_VIEJO if vieja else COL_RIEL)
	if via["uso"] == "patio" and not en_puente:
		_carros(m, via, p3, ders, s_l, origen)


## Carros estacionados en vías del patio: en ~2 de cada 3 vías, un tren de carros
## en la parte media (mismos en cada visita: sale del hash de la vía).
static func _carros(m: MallaTransporte, via: Dictionary, p3: Array, ders: Array, s_l: Array, origen: Vector3) -> void:
	var sem: int = via["semilla"]
	if sem % 3 == 0 or via.get("ruta", false):
		return
	var total: float = (via["s"] as PackedFloat32Array)[(via["s"] as PackedFloat32Array).size() - 1]
	if total < 60.0:
		return
	var desde := total * (0.08 + float(sem % 17) / 100.0)
	var hasta := total * (0.6 + float(sem % 31) / 100.0)
	var paso := LARGO_CARRO + HUECO_CARRO
	var n0 := int(ceilf((float(s_l[0]) - desde) / paso))
	var s := desde + maxf(n0, 0) * paso
	while s + LARGO_CARRO < minf(hasta, float(s_l[s_l.size() - 1])):
		var sc := s + LARGO_CARRO * 0.5
		var i := 0
		while i < s_l.size() - 2 and float(s_l[i + 1]) < sc:
			i += 1
		var u := clampf((sc - float(s_l[i])) / maxf(float(s_l[i + 1]) - float(s_l[i]), 0.01), 0.0, 1.0)
		var p: Vector3 = (p3[i] as Vector3).lerp(p3[i + 1], u)
		var r: Vector3 = ders[i]
		var d := r.cross(Vector3.UP).normalized()
		var base := Basis(r, Vector3.UP, d).orthonormalized()
		var real := Vector2(p.x + origen.x, p.z + origen.z)
		var junto_cruce := false
		for cp in _cruces_pos:
			if absf(cp.x - real.x) < 30.0 and absf(cp.y - real.y) < 30.0:
				junto_cruce = true
				break
		if junto_cruce:
			s += paso
			continue
		var n := int(roundf(s / paso))
		var h := absi(hash(Vector2i(sem, n)))
		_carro(m, p + Vector3(0, 0.17, 0), base, h)
		s += paso


static func _carro(m: MallaTransporte, p: Vector3, base: Basis, h: int) -> void:
	var tipo := h % 3
	var L := LARGO_CARRO - 0.6
	# bogies y bastidor
	for sz: float in [-L * 0.36, L * 0.36]:
		m.caja(p + base.z * sz + Vector3(0, 0.5, 0), base, Vector3(2.4, 0.8, 2.6), Color(0.1, 0.1, 0.1))
	m.caja(p + Vector3(0, 1.1, 0), base, Vector3(2.9, 0.35, L), Color(0.14, 0.13, 0.12))
	match tipo:
		0:  # furgón (caja cerrada con puerta corrediza)
			var col: Color = COL_FURGON[(h >> 3) % COL_FURGON.size()]
			m.caja(p + Vector3(0, 3.05, 0), base, Vector3(3.0, 3.6, L), col, false, true)
			for lado: float in [-1.0, 1.0]:
				m.caja(p + base.x * lado * 1.52 + Vector3(0, 2.9, 0), base, Vector3(0.06, 2.9, 3.4), col.darkened(0.25))
		1:  # góndola (abierta)
			var col: Color = COL_GONDOLA[(h >> 3) % COL_GONDOLA.size()]
			m.caja(p + Vector3(0, 1.35, 0), base, Vector3(3.0, 0.2, L), col.darkened(0.2))
			for lado: float in [-1.0, 1.0]:
				m.caja(p + base.x * lado * 1.45 + Vector3(0, 2.35, 0), base, Vector3(0.12, 2.0, L), col, false, true)
				m.caja(p + base.z * lado * (L * 0.5 - 0.06) + Vector3(0, 2.35, 0), base, Vector3(3.0, 2.0, 0.12), col)
		_:  # tolva (granos/cemento)
			var col: Color = COL_TOLVA[(h >> 3) % COL_TOLVA.size()]
			m.caja(p + Vector3(0, 3.0, 0), base, Vector3(3.1, 3.4, L - 1.2), col, false, true)
			for sz: float in [-L * 0.2, 0.0, L * 0.2]:
				m.caja(p + base.z * sz + Vector3(0, 1.0, 0), base, Vector3(2.2, 0.9, 1.6), col.darkened(0.2))


## Cruce a nivel: losa de concreto entre los rieles, plumas y cruces de San Andrés.
static func _cruce(m: MallaTransporte, vias: Array, c: Dictionary, origen: Vector3) -> void:
	var p2: Vector2 = c["pos"]
	var mejor := INF
	var dir := Vector2.RIGHT
	for v: Dictionary in vias:
		var pts: PackedVector2Array = v["pts"]
		for i in pts.size() - 1:
			if absf(pts[i].x - p2.x) > 40.0 or absf(pts[i].y - p2.y) > 40.0:
				continue
			var cp := Geometry2D.get_closest_point_to_segment(p2, pts[i], pts[i + 1])
			var dd := cp.distance_to(p2)
			if dd < mejor:
				mejor = dd
				dir = (pts[i + 1] - pts[i]).normalized()
	if mejor > 25.0:
		return
	var d3 := Vector3(dir.x, 0, dir.y)
	var n3 := Vector3(-dir.y, 0, dir.x)
	var y := Relieve.altura(p2.x, p2.y)
	var c3 := Vector3(p2.x - origen.x, y - origen.y, p2.y - origen.z)
	var base := Basis(n3, Vector3.UP, d3).orthonormalized()
	m.caja(c3 + Vector3(0, 0.36, 0), base, Vector3(2.6, 0.1, 9.0), Color(0.5, 0.5, 0.48))
	# a cada lado de la vía (n3 = a lo ancho de la vía): poste con pluma y señal
	for lado: float in [-1.0, 1.0]:
		var pie := c3 + n3 * lado * 4.2 + d3 * lado * 5.2
		m.poste(pie - Vector3(0, 0.2, 0), 3.6, 0.14, Color(0.92, 0.92, 0.9), true)
		# cruz de San Andrés
		var cruz := pie + Vector3(0, 3.3, 0)
		for sg: float in [-1.0, 1.0]:
			var b2 := Basis(n3, Vector3.UP, d3).rotated(n3, sg * 0.72).orthonormalized()
			m.caja(cruz, b2, Vector3(0.05, 0.25, 1.5), Color(0.95, 0.95, 0.92))
		# semáforo (dos luces rojas)
		m.caja(pie + Vector3(0, 2.4, 0), base, Vector3(0.25, 0.35, 0.9), Color(0.08, 0.08, 0.08))
		for sl: float in [-0.25, 0.25]:
			m.caja(pie + Vector3(0, 2.4, 0) + d3 * sl + n3 * lado * 0.13, base, Vector3(0.03, 0.18, 0.18), Color(0.75, 0.1, 0.08))
		# pluma levantada a medias (franjas rojo/blanco), cruzando la calle
		var p0 := pie + Vector3(0, 1.1, 0)
		for k in 5:
			var a := p0 + (-d3 * lado) * (k * 1.2) + Vector3(0, k * 0.35, 0)
			var b := p0 + (-d3 * lado) * ((k + 1) * 1.2) + Vector3(0, (k + 1) * 0.35, 0)
			m.viga(a, b, 0.12, 0.12, Color(0.85, 0.1, 0.08) if k % 2 == 0 else Color(0.95, 0.95, 0.92))
