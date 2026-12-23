class_name RedTren
extends RefCounted
## Datos del Tren Ligero (mapa/tren_ligero/tren_ligero.json, sacado de OSM) y
## rutas entre estaciones con transbordos. Todo en coordenadas REALES del mapa
## (metros, origen = Catedral); Vector2 = (x, z).

## id -> {id, nombre, lineas: Array[String], pos: Vector2, acceso: Vector2,
##        rumbo: float, nivel: String, km: {linea: m}}
var estaciones := {}
## Array de {id, nombre, color: Color, desde, hasta, largo_m, trazo: PackedVector2Array,
##           nivel: PackedStringArray, estaciones: PackedStringArray}
var lineas: Array[Dictionary] = []


func cargar(ruta: String) -> bool:
	if not FileAccess.file_exists(ruta):
		push_error("RedTren: no existe %s (corre mapa/tren_ligero/extraer_tren.py)" % ruta)
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if not d is Dictionary:
		push_error("RedTren: %s no es JSON válido" % ruta)
		return false
	for e: Dictionary in d.get("estaciones", []):
		var lin: Array[String] = []
		for l in e["lineas"]:
			lin.append(str(l))
		estaciones[e["id"]] = {
			"id": e["id"], "nombre": e["nombre"], "lineas": lin,
			"pos": Vector2(e["pos"][0], e["pos"][1]), "acceso": Vector2(e["acceso"][0], e["acceso"][1]),
			"rumbo": float(e.get("rumbo", 0.0)), "nivel": str(e.get("nivel", "superficie")), "km": e["km"],
		}
	for l: Dictionary in d.get("lineas", []):
		var trazo := PackedVector2Array()
		for p in l["trazo"]:
			trazo.append(Vector2(p[0], p[1]))
		lineas.append({
			"id": l["id"], "nombre": l["nombre"], "color": Color.html(str(l["color"])),
			"desde": l.get("desde", ""), "hasta": l.get("hasta", ""), "largo_m": float(l.get("largo_m", 0)),
			"trazo": trazo, "nivel": PackedStringArray(l.get("nivel", [])),
			"estaciones": PackedStringArray(l["estaciones"]),
		})
	return not estaciones.is_empty()


func linea(id: String) -> Dictionary:
	for l in lineas:
		if l["id"] == id:
			return l
	return {}


## Estación cuyo acceso está más cerca de `real` (o vacío si ninguna a menos de `radio`).
func estacion_cercana(real: Vector2, radio: float) -> Dictionary:
	var mejor := {}
	var mejor_d := radio
	for e: Dictionary in estaciones.values():
		var d := minf(real.distance_to(e["acceso"]), real.distance_to(e["pos"]))
		if d < mejor_d:
			mejor_d = d
			mejor = e
	return mejor


## Ruta de `a` a `b` (ids): Array de tramos {linea, desde, hasta, paradas, m}.
## Busca la de menos transbordos y luego menos paradas. Si las líneas no se
## tocan (la Línea 4 hoy), regresa un solo tramo con linea = "" (conexión aparte).
func ruta(a: String, b: String) -> Array[Dictionary]:
	var salida: Array[Dictionary] = []
	if a == b or not estaciones.has(a) or not estaciones.has(b):
		return salida
	# Dijkstra sobre "estación|línea": cambiar de línea cuesta "un transbordo".
	var costo := {}
	var previo := {}
	var abiertos: Array[String] = []
	for l: String in estaciones[a]["lineas"]:
		costo[a + "|" + l] = 0.0
		abiertos.append(a + "|" + l)
	var meta := ""
	while not abiertos.is_empty():
		var i_min := 0
		for i in abiertos.size():
			if costo[abiertos[i]] < costo[abiertos[i_min]]:
				i_min = i
		var k: String = abiertos.pop_at(i_min)
		var c: float = costo[k]
		var est := k.get_slice("|", 0)
		var lid := k.get_slice("|", 1)
		if est == b:
			meta = k
			break
		var vecinos: Array = []
		var lst: PackedStringArray = linea(lid)["estaciones"]
		var idx := lst.find(est)
		for di in [-1, 1]:
			var j: int = idx + di
			if j >= 0 and j < lst.size():
				vecinos.append([lst[j] + "|" + lid, 1.0])
		for otra: String in estaciones[est]["lineas"]:
			if otra != lid:
				vecinos.append([est + "|" + otra, 100.0])
		for v: Array in vecinos:
			var nk: String = v[0]
			var nc: float = c + float(v[1])
			if not costo.has(nk) or nc < costo[nk]:
				costo[nk] = nc
				previo[nk] = k
				if not abiertos.has(nk):
					abiertos.append(nk)
	if meta.is_empty():
		salida.append({"linea": "", "desde": a, "hasta": b, "paradas": 0,
			"m": (estaciones[a]["pos"] as Vector2).distance_to(estaciones[b]["pos"])})
		return salida
	# reconstruye y junta en tramos por línea
	var camino: Array[String] = [meta]
	while previo.has(camino[0]):
		camino.push_front(previo[camino[0]])
	var tramo := {}
	for k in camino:
		var est := k.get_slice("|", 0)
		var lid := k.get_slice("|", 1)
		if tramo.is_empty() or lid != tramo["linea"]:
			if not tramo.is_empty() and tramo["paradas"] > 0:
				salida.append(tramo)
			tramo = {"linea": lid, "desde": est, "hasta": est, "paradas": 0, "m": 0.0}
		else:
			tramo["hasta"] = est
			tramo["paradas"] += 1
	if tramo["paradas"] > 0:
		salida.append(tramo)
	for t in salida:
		var km: Dictionary = estaciones[t["desde"]]["km"]
		var km2: Dictionary = estaciones[t["hasta"]]["km"]
		t["m"] = absf(float(km2[t["linea"]]) - float(km[t["linea"]]))
	return salida


## Metros totales de una ruta.
static func metros(r: Array[Dictionary]) -> float:
	var m := 0.0
	for t in r:
		m += float(t["m"])
	return m


## Tramos de vía a nivel de calle (no túnel ni viaducto) de una línea, como
## pares [a, b] de puntos reales consecutivos.
func tramos_superficie(l: Dictionary) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var actual := PackedVector2Array()
	var trazo: PackedVector2Array = l["trazo"]
	var nivel: PackedStringArray = l["nivel"]
	for i in trazo.size():
		var sup := i < nivel.size() and nivel[i] == "superficie"
		if sup:
			actual.append(trazo[i])
		elif actual.size() > 0:
			if actual.size() > 1:
				res.append(actual)
			actual = PackedVector2Array()
	if actual.size() > 1:
		res.append(actual)
	return res
