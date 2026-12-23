class_name PlazasComerciales
extends RefCounted
## Plazas comerciales (shop=mall de OSM, mapa/transporte/transporte.json "plazas").
## El edificio ya viene en los cuadros (huella y alto de OSM); aquí va lo que lo
## hace leerse como plaza: estacionamiento pintado (los amenity=parking de OSM
## pegados al predio), marquesinas en los accesos, tótem con el nombre y letrero
## en la fachada. Nombre GENÉRICO inventado (las reglas del proyecto: negocios privados), de
## recursos/transporte/plazas.json; ahí mismo se cambia al real con un campo.

const ASFALTO := Color(0.24, 0.24, 0.26)
const RAYA := Color(0.9, 0.9, 0.86)
const MARQUESINA := Color(0.82, 0.84, 0.86)
const COLUMNA := Color(0.55, 0.57, 0.6)
const TOTEM := Color(0.2, 0.22, 0.26)
const ACENTOS := [Color(0.85, 0.35, 0.2), Color(0.2, 0.5, 0.75), Color(0.25, 0.6, 0.4), Color(0.75, 0.6, 0.2), Color(0.55, 0.3, 0.6)]
const RUTA_NOMBRES := "res://recursos/transporte/plazas.json"

static var _nombres: Dictionary = {}


static func nombre(id: String, real: String) -> String:
	if _nombres.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(RUTA_NOMBRES))
		_nombres = d if d is Dictionary else {"plazas": {}}
	var e: Dictionary = (_nombres.get("plazas", {}) as Dictionary).get(id, {})
	if bool(_nombres.get("usar_nombre_real", false)) or bool(e.get("usar_real", false)):
		if real != "":
			return real
	return str(e.get("generico", "Plaza Comercial"))


static func desde_json(e: Dictionary) -> Dictionary:
	var lotes: Array[PackedVector2Array] = []
	for l in e.get("estacionamientos", []):
		var pl := _poly(l)
		if pl.size() >= 3:
			lotes.append(pl)
	return {"id": str(e["id"]), "nombre": nombre(str(e["id"]), str(e.get("real", ""))),
		"poly": _poly(e["poly"]), "centro": Vector2(e["centro"][0], e["centro"][1]),
		"alto": float(e.get("alto", 8.0)), "lotes": lotes, "accesos": _poly(e.get("accesos", []))}


static func _poly(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in a:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


## Punto del contorno más cercano a q, y la normal hacia afuera ahí.
static func _al_borde(poly: PackedVector2Array, q: Vector2) -> Array:
	var mejor := INF
	var p := poly[0]
	var nrm := Vector2.RIGHT
	for i in poly.size():
		var a := poly[i - 1]
		var b := poly[i]
		var cp := Geometry2D.get_closest_point_to_segment(q, a, b)
		var d := cp.distance_to(q)
		if d < mejor and a.distance_to(b) > 1.0:
			mejor = d
			p = cp
			var t := (b - a).normalized()
			nrm = Vector2(t.y, -t.x)
	if Geometry2D.is_point_in_polygon(p + nrm * 1.5, poly):
		nrm = -nrm
	return [p, nrm]


static func armar(m: MallaTransporte, raiz: Node3D, pz: Dictionary, origen: Vector3, letrero: Callable) -> void:
	var o2 := Vector2(origen.x, origen.z)
	var P := func(q: Vector2, y: float) -> Vector3: return Vector3(q.x - o2.x, y - origen.y, q.y - o2.y)
	var poly: PackedVector2Array = pz["poly"]
	var c: Vector2 = pz["centro"]
	var acento: Color = ACENTOS[absi(hash(pz["id"])) % ACENTOS.size()]
	# ---- estacionamientos: asfalto + cajones pintados
	for lote: PackedVector2Array in pz["lotes"]:
		_estacionamiento(m, lote, P)
	# ---- accesos: los de OSM; si no hay, frente a cada estacionamiento (o 2 en los lados largos)
	var puntos: Array[Vector2] = []
	for q: Vector2 in pz["accesos"]:
		puntos.append(q)
	if puntos.is_empty():
		for lote: PackedVector2Array in pz["lotes"]:
			var cl := Vector2.ZERO
			for q in lote:
				cl += q
			puntos.append(cl / lote.size())
			if puntos.size() >= 4:
				break
	if puntos.is_empty():
		var lados := []
		for i in poly.size():
			lados.append([poly[i - 1].distance_to(poly[i]), (poly[i - 1] + poly[i]) * 0.5])
		lados.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		for l in lados.slice(0, 2):
			puntos.append(l[1] + (l[1] - c).normalized() * 3.0)
	var hechos: Array[Vector2] = []
	for q: Vector2 in puntos:
		var bn := _al_borde(poly, q)
		var p: Vector2 = bn[0]
		if hechos.any(func(h: Vector2) -> bool: return h.distance_to(p) < 25.0):
			continue
		hechos.append(p)
		_acceso(m, p, bn[1], P, acento)
	# ---- tótem con el nombre, junto al acceso principal (o al frente)
	var base := hechos[0] if not hechos.is_empty() else poly[0]
	var nb: Vector2 = _al_borde(poly, base)[1]
	var t := base + nb * 9.0 + Vector2(nb.y, -nb.x) * 6.0
	var yt := Relieve.altura(t.x, t.y)
	var dt := Vector3(nb.x, 0, nb.y)
	var bt := Basis(Vector3(-nb.y, 0, nb.x), Vector3.UP, dt).orthonormalized()
	m.caja(P.call(t, yt + 5.0), bt, Vector3(2.6, 10.0, 0.9), TOTEM, false, true)
	m.caja(P.call(t, yt + 8.6), bt, Vector3(2.4, 2.2, 1.0), acento)
	letrero.call(raiz, pz["nombre"], P.call(t + nb * 0.55, yt + 6.2), P.call(t + nb * 5.0, yt + 6.2), 0.5)
	# ---- letrero en la fachada del acceso principal
	if not hechos.is_empty():
		var hp := hechos[0]
		var yf := Relieve.altura(hp.x, hp.y) + minf(float(pz["alto"]) - 1.5, 9.0)
		letrero.call(raiz, pz["nombre"], P.call(hp + nb * 0.4, yf), P.call(hp + nb * 6.0, yf), 0.9)


static func _estacionamiento(m: MallaTransporte, lote: PackedVector2Array, P: Callable) -> void:
	var idx := Geometry2D.triangulate_polygon(lote)
	if idx.is_empty():
		return
	for i in range(0, idx.size(), 3):
		var a := lote[idx[i]]
		var b := lote[idx[i + 1]]
		var d := lote[idx[i + 2]]
		m.tri(P.call(a, Relieve.altura(a.x, a.y) + 0.07), P.call(b, Relieve.altura(b.x, b.y) + 0.07),
			P.call(d, Relieve.altura(d.x, d.y) + 0.07), ASFALTO)
	# cajones: filas a lo largo del lado más largo, cada 2.6 m, pasillos cada 2 filas
	var largo := 0.0
	var dir := Vector2.RIGHT
	for i in lote.size():
		var l := lote[i - 1].distance_to(lote[i])
		if l > largo:
			largo = l
			dir = (lote[i] - lote[i - 1]).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	var r := Rect2(lote[0], Vector2.ZERO)
	var proy_min := Vector2(INF, INF)
	var proy_max := Vector2(-INF, -INF)
	for q in lote:
		var pr := Vector2(q.dot(dir), q.dot(nrm))
		proy_min = proy_min.min(pr)
		proy_max = proy_max.max(pr)
	r = Rect2(proy_min, proy_max - proy_min)
	var n_rayas := 0
	var fila := r.position.y + 1.0
	var k := 0
	while fila < r.end.y - 1.0 and n_rayas < 900:
		if k % 3 != 2:   # 2 filas de cajones (5 m) y un pasillo (6 m)
			var s := r.position.x + 1.0
			while s < r.end.x - 1.0:
				var q0 := dir * s + nrm * fila
				var q1 := dir * s + nrm * (fila + 4.8)
				if Geometry2D.is_point_in_polygon(q0, lote) and Geometry2D.is_point_in_polygon(q1, lote):
					var y0 := Relieve.altura(q0.x, q0.y) + 0.1
					var y1 := Relieve.altura(q1.x, q1.y) + 0.1
					var w := dir * 0.06
					m.quad(P.call(q0 - w, y0), P.call(q0 + w, y0), P.call(q1 + w, y1), P.call(q1 - w, y1), RAYA)
					n_rayas += 1
				s += 2.6
			fila += 5.0
		else:
			fila += 6.0
		k += 1


static func _acceso(m: MallaTransporte, p: Vector2, nb: Vector2, P: Callable, acento: Color) -> void:
	var y := Relieve.altura(p.x, p.y)
	var t := Vector2(-nb.y, nb.x)
	var base := Basis(Vector3(t.x, 0, t.y), Vector3.UP, Vector3(nb.x, 0, nb.y)).orthonormalized()
	# marquesina volada de 12 x 5 m a 4.5 m, con dos columnas al frente
	m.caja(P.call(p + nb * 2.5, y + 4.6), base, Vector3(12.0, 0.4, 5.0), MARQUESINA, true)
	m.caja(P.call(p + nb * 4.95, y + 4.6), base, Vector3(12.0, 0.7, 0.12), acento, true)
	for sx: float in [-5.2, 5.2]:
		m.poste(P.call(p + nb * 4.4 + t * sx, y - 0.2), 4.6, 0.35, COLUMNA, true)
	# puertas de vidrio y banqueta de concreto enfrente
	m.caja(P.call(p + nb * 0.1, y + 1.4), base, Vector3(6.0, 2.8, 0.1), Color(0.2, 0.3, 0.38))
	m.caja(P.call(p + nb * 3.0, y + 0.08), base, Vector3(13.0, 0.16, 6.0), Color(0.72, 0.71, 0.68))
