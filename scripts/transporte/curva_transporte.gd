class_name CurvaTransporte
extends RefCounted
## Polilínea de una línea (eje del Tren Ligero o carril del Macrobús) en
## coordenadas REALES (origen = Catedral; x este, z sur), con la altura
## relativa de la vía sobre la calle (h) y la del terreno de OSM/relieve (g).
## Muestreo por distancia recorrida s (m) con búsqueda binaria.

var id := ""
var xz := PackedVector2Array()
var h := PackedFloat32Array()
var g := PackedFloat32Array()
var acum := PackedFloat32Array()
var largo := 0.0
## [[id_estacion, km(m)], ...] ordenadas por km
var paradas: Array = []


static func desde(id_curva: String, puntos: Array, paradas_json: Array) -> CurvaTransporte:
	var c := CurvaTransporte.new()
	c.id = id_curva
	for p in puntos:
		var q := Vector2(float(p[0]), float(p[1]))
		if not c.xz.is_empty() and c.xz[c.xz.size() - 1].distance_to(q) < 0.05:
			continue
		c.xz.append(q)
		c.h.append(float(p[2]) if p.size() > 2 else 0.0)
		c.g.append(float(p[3]) if p.size() > 3 else 0.0)
	c.acum.resize(c.xz.size())
	var a := 0.0
	for i in c.xz.size():
		if i > 0:
			a += c.xz[i].distance_to(c.xz[i - 1])
		c.acum[i] = a
	c.largo = a
	c.paradas = paradas_json.duplicate()
	return c


## Índice i tal que acum[i] <= s < acum[i+1].
func indice(s: float) -> int:
	var lo := 0
	var hi := acum.size() - 1
	if s <= 0.0:
		return 0
	if s >= largo:
		return maxi(0, hi - 1)
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if acum[m] <= s:
			lo = m
		else:
			hi = m
	return lo


func _t(i: int, s: float) -> float:
	var d := acum[i + 1] - acum[i]
	return clampf((s - acum[i]) / d, 0.0, 1.0) if d > 0.0001 else 0.0


func punto(s: float) -> Vector2:
	var i := indice(s)
	if i + 1 >= xz.size():
		return xz[xz.size() - 1]
	return xz[i].lerp(xz[i + 1], _t(i, s))


func alto(s: float) -> float:
	var i := indice(s)
	if i + 1 >= xz.size():
		return h[h.size() - 1]
	return lerpf(h[i], h[i + 1], _t(i, s))


func terreno(s: float) -> float:
	var i := indice(s)
	if i + 1 >= xz.size():
		return g[g.size() - 1]
	return lerpf(g[i], g[i + 1], _t(i, s))


## Dirección (unitaria, en xz) suavizada en las esquinas (promedio a ±3 m).
func direccion(s: float) -> Vector2:
	var a := punto(maxf(0.0, s - 3.0))
	var b := punto(minf(largo, s + 3.0))
	var d := b - a
	if d.length_squared() < 0.0001:
		var i := indice(s)
		d = xz[mini(i + 1, xz.size() - 1)] - xz[i]
	return d.normalized() if d.length_squared() > 0.0 else Vector2(0, 1)


## Normal a la derecha de la dirección de avance (en xz: x este, z sur).
static func derecha(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)


## s de la proyección de un punto (búsqueda lineal; solo al cargar).
func proyectar(p: Vector2) -> Vector2:
	var mejor := INF
	var s_mejor := 0.0
	for i in xz.size() - 1:
		var a := xz[i]
		var b := xz[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_squared_to(p)
		if d < mejor:
			mejor = d
			s_mejor = acum[i] + a.distance_to(q)
	return Vector2(s_mejor, sqrt(mejor))


## Copia corrida `off` m a la derecha del avance (los dos sentidos de una
## troncal que OSM trae sobre la misma línea: cada uno a su carril).
func desplazada(off: float) -> CurvaTransporte:
	var c := CurvaTransporte.new()
	c.id = id
	c.h = h.duplicate()
	c.g = g.duplicate()
	c.paradas = paradas.duplicate()
	for i in xz.size():
		var a := xz[maxi(0, i - 1)]
		var b := xz[mini(xz.size() - 1, i + 1)]
		var d := (b - a).normalized() if a.distance_squared_to(b) > 1e-6 else Vector2(0, 1)
		c.xz.append(xz[i] + derecha(d) * off)
	c.acum.resize(c.xz.size())
	var t := 0.0
	for i in c.xz.size():
		if i > 0:
			t += c.xz[i].distance_to(c.xz[i - 1])
		c.acum[i] = t
	c.largo = t
	return c
