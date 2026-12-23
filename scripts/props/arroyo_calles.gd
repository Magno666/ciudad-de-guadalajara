class_name ArroyoCalles
extends RefCounted
## ¿Cae un punto (real x, z; origen = Catedral) sobre el ARROYO VEHICULAR de
## una calle (el asfalto, no la banqueta)? Lo usan ArbolesOsm (para no plantar
## árboles en la calle, docs/arboles_calle.md) y las herramientas que los cuentan.
##
## Mismo dibujo que scripts/herramientas/generar_cuadros.gd: cada tramo de
## mapa/intermedio/c_I_J.json ("calles": t, w, s = [x0, z0, x1, z1]) es una
## cinta de ancho `w` centrada en el eje (las banquetas van AFUERA de w/2); cada
## cruce ("cruces": [x, z, radio, ángulo]) es un octágono de asfalto. Cuenta el
## tramo sin las puntas alargadas (esas solo tapan huecos de las esquinas y casi
## siempre quedan bajo la banqueta de la otra calle) y el círculo inscrito del
## octágono. `margen` deja fuera los que apenas rozan la orilla.
##
## Los tramos van en el cuadro de su PUNTO MEDIO (mapa/importar_osm.py): un
## árbol cerca de la orilla de un cuadro puede caer en una calle del vecino, por
## eso la consulta revisa los 3 × 3 cuadros alrededor. Cada cuadro guarda sus
## tramos repartidos en celdas de CELDA m (consulta = 9 búsquedas + pocos
## tramos). Se registra desde cualquier hilo (con candado).

## Calles que no son arroyo vehicular (peatonales: plaza; andadores).
const NO_VEHICULAR := ["pedestrian", "footway", "path", "steps", "cycleway", "corridor", "track", "bridleway"]
## Tipos conocidos (solo para el diagnóstico: tipo_en).
const TIPOS := ["cruce", "residential", "service", "tertiary", "living_street", "secondary", "primary",
	"primary_link", "unclassified", "busway", "secondary_link", "tertiary_link", "trunk", "trunk_link",
	"motorway_link", "motorway", "otra"]
const MARGEN := 0.3
const CELDA := 25.0
## coseno de 22.5°: radio del círculo inscrito en el octágono del cruce
const INSCRITO := 0.9239
const PASO := 7   # floats por tramo: ax, az, dx, dz, largo (-1 = cruce), media anchura, tipo

static var tam := 250.0
static var _datos := {}   # Vector2i (cuadro) -> Dictionary {Vector2i (celda): PackedFloat32Array}
static var _mutex := Mutex.new()


## Arma los datos de un cuadro (puro: se puede llamar en un hilo).
static func preparar(calles: Array, cruces: Array) -> Dictionary:
	var out := {}
	for c in calles:
		if not c is Dictionary or str(c.get("t", "")) in NO_VEHICULAR:
			continue
		if _tunel_techado(c):
			continue  # túnel techado entero (docs/pasos_desnivel.md): arriba hay plaza/calle, no arroyo
		var s: Array = c.get("s", [])
		var w := float(c.get("w", 0.0))
		if s.size() < 4 or w <= 0.0:
			continue
		var a := Vector2(float(s[0]), float(s[1]))
		var b := Vector2(float(s[2]), float(s[3]))
		var largo := a.distance_to(b)
		if largo < 0.01:
			continue
		var d := (b - a) / largo
		var caja := Rect2(a, Vector2.ZERO).expand(b).grow(w * 0.5)
		_meter(out, caja, [a.x, a.y, d.x, d.y, largo, w * 0.5, float(_tipo(str(c.get("t", ""))))])
	for x in cruces:
		if x is Array and (x as Array).size() >= 3:
			var r := float(x[2]) * INSCRITO
			var cc := Vector2(float(x[0]), float(x[1]))
			_meter(out, Rect2(cc, Vector2.ZERO).grow(r), [cc.x, cc.y, 0.0, 0.0, -1.0, r, 0.0])
	return out


## Tramo de túnel con techo de punta a punta ("nv" < 0 y "cr" = [[0, 1]]).
static func _tunel_techado(c: Dictionary) -> bool:
	if int(c.get("nv", 0)) >= 0:
		return false
	var cr: Array = c.get("cr", [])
	return cr.size() == 1 and float(cr[0][0]) <= 0.001 and float(cr[0][1]) >= 0.999


static func _tipo(t: String) -> int:
	var i := TIPOS.find(t)
	return i if i >= 0 else TIPOS.size() - 1


static func _meter(out: Dictionary, caja: Rect2, v: Array) -> void:
	for cx in range(floori(caja.position.x / CELDA), floori(caja.end.x / CELDA) + 1):
		for cz in range(floori(caja.position.y / CELDA), floori(caja.end.y / CELDA) + 1):
			var k := Vector2i(cx, cz)
			# (los Packed*Array se copian al sacarlos del diccionario: se vuelve a guardar)
			var lista: PackedFloat32Array = out.get(k, PackedFloat32Array())
			lista.append_array(v)
			out[k] = lista


static func registrar(k: Vector2i, datos: Dictionary) -> void:
	_mutex.lock()
	_datos[k] = datos
	_mutex.unlock()


static func tiene(k: Vector2i) -> bool:
	_mutex.lock()
	var si := _datos.has(k)
	_mutex.unlock()
	return si


static func olvidar(k: Vector2i) -> void:
	_mutex.lock()
	_datos.erase(k)
	_mutex.unlock()


static func cuantos() -> int:
	_mutex.lock()
	var n := _datos.size()
	_mutex.unlock()
	return n


## Cuadros registrados (copia).
static func registrados() -> Array:
	_mutex.lock()
	var out := _datos.keys()
	_mutex.unlock()
	return out


## Cuadro de una posición real.
static func cuadro_de(real: Vector2) -> Vector2i:
	return Vector2i(floori(real.x / tam), floori(real.y / tam))


## Vecinos (3 × 3, incluido k) que aún no están registrados.
static func faltantes(k: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	_mutex.lock()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var n := k + Vector2i(dx, dz)
			if not _datos.has(n):
				out.append(n)
	_mutex.unlock()
	return out


## ¿`real` cae en el arroyo de alguna calle registrada (3 × 3 alrededor)?
static func en_arroyo(real: Vector2, margen := MARGEN) -> bool:
	return _buscar(real, margen) >= -0.5


## Tipo de la calle donde cae `real` (OSM highway, "cruce", "otra"), o "" (diagnóstico).
static func tipo_en(real: Vector2, margen := MARGEN) -> String:
	var t := _buscar(real, margen)
	return "" if t < -0.5 else TIPOS[int(t)]


## ¿Hay arroyo de una calle de tipo `tipo` (OSM highway) a menos de `dist` m de `real`?
static func cerca_de(real: Vector2, tipo: String, dist: float) -> bool:
	return _buscar(real, -dist, float(TIPOS.find(tipo))) >= -0.5


## Tipo (índice en TIPOS) del tramo donde cae, o -2 si en ninguno (solo_tipo ≥ 0: solo ese).
static func _buscar(real: Vector2, margen: float, solo_tipo := -1.0) -> float:
	var k := cuadro_de(real)
	var celda := Vector2i(floori(real.x / CELDA), floori(real.y / CELDA))
	var listas: Array[PackedFloat32Array] = []
	_mutex.lock()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var d: Variant = _datos.get(k + Vector2i(dx, dz))
			if d != null and (d as Dictionary).has(celda):
				listas.append((d as Dictionary)[celda])
	_mutex.unlock()
	for d in listas:
		var n := d.size()
		var i := 0
		while i < n:
			if solo_tipo >= 0.0 and d[i + 6] != solo_tipo:
				i += PASO
				continue
			var largo := d[i + 4]
			var r := d[i + 5] - margen
			var ox := real.x - d[i]
			var oz := real.y - d[i + 1]
			if largo < 0.0:
				if ox * ox + oz * oz < r * r:
					return d[i + 6]
			else:
				var t := ox * d[i + 2] + oz * d[i + 3]
				if t >= 0.0 and t <= largo and absf(ox * d[i + 3] - oz * d[i + 2]) < r:
					return d[i + 6]
			i += PASO
	return -2.0


## Orilla del arroyo más cercana a `real`, buscando hasta `alcance` m afuera:
## [d, hacia, tipo]. d = distancia con signo al asfalto (negativa = adentro,
## INF = nada a menos de `alcance`), hacia = dirección (unitaria) del punto al
## asfalto más cercano y tipo = índice en TIPOS de esa calle. Cuenta la cinta
## de cada tramo (sin las puntas) y el círculo inscrito de los cruces, igual que
## en_arroyo (docs/props_arroyo.md: puestos reubicados a la orilla de la banqueta).
static func orilla(real: Vector2, alcance := 3.0) -> Array:
	var k := cuadro_de(real)
	var celdas: Array[Vector2i] = []
	for cx in range(floori((real.x - alcance) / CELDA), floori((real.x + alcance) / CELDA) + 1):
		for cz in range(floori((real.y - alcance) / CELDA), floori((real.y + alcance) / CELDA) + 1):
			celdas.append(Vector2i(cx, cz))
	var listas: Array[PackedFloat32Array] = []
	_mutex.lock()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var d: Variant = _datos.get(k + Vector2i(dx, dz))
			if d == null:
				continue
			for c in celdas:
				if (d as Dictionary).has(c):
					listas.append((d as Dictionary)[c])
	_mutex.unlock()
	var mejor := INF
	var hacia := Vector2.ZERO
	var tipo := -1
	for d in listas:
		var n := d.size()
		var i := 0
		while i < n:
			var largo := d[i + 4]
			var r := d[i + 5]
			var ox := real.x - d[i]
			var oz := real.y - d[i + 1]
			var dist: float
			var cerca: Vector2
			if largo < 0.0:
				var l := sqrt(ox * ox + oz * oz)
				dist = l - r
				cerca = Vector2(d[i], d[i + 1]) + (Vector2(ox, oz) / l * r if l > 0.0001 else Vector2.ZERO)
			else:
				var t := ox * d[i + 2] + oz * d[i + 3]
				var s := ox * d[i + 3] - oz * d[i + 2]
				var qx := absf(t - largo * 0.5) - largo * 0.5
				var qs := absf(s) - r
				if qx <= 0.0 and qs <= 0.0:
					dist = maxf(qx, qs)
				else:
					dist = Vector2(maxf(qx, 0.0), maxf(qs, 0.0)).length()
				var tc := clampf(t, 0.0, largo)
				var sc := clampf(s, -r, r)
				# de (t, s) a real: real = a + t·d + s·(dz, -dx)
				cerca = Vector2(d[i] + tc * d[i + 2] + sc * d[i + 3], d[i + 1] + tc * d[i + 3] - sc * d[i + 2])
			if dist < mejor:
				mejor = dist
				var v := cerca - real
				hacia = v.normalized() if v.length_squared() > 1e-8 else Vector2.ZERO
				tipo = int(d[i + 6])
			i += PASO
	if mejor > alcance:
		return [INF, Vector2.ZERO, -1]
	return [mejor, hacia, tipo]
