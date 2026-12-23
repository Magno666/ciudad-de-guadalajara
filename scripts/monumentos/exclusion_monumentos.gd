class_name ExclusionMonumentos
extends RefCounted
## Huellas de exclusión de los monumentos (mapa/monumentos/monumentos.json):
## ahí los generadores del mapa (generar_cuadros.gd, generar_silueta.gd) NO
## ponen edificios OSM/Google/relleno ni árboles, porque va el modelo del
## monumento (escenas/monumentos/). Coordenadas REALES (origen = Catedral).
## Sin el archivo no excluye nada (el mapa sale igual que antes).

const RUTA := "res://mapa/monumentos/monumentos.json"

static var _listo := false
static var _huellas: Array = []  # [{"id", "pol": PackedVector2Array, "margen", "caja": Rect2, "plaza": bool}]


static func _preparar() -> void:
	if _listo:
		return
	_listo = true
	if not FileAccess.file_exists(RUTA):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
	if not d is Dictionary:
		push_warning("ExclusionMonumentos: %s ilegible" % RUTA)
		return
	for m: Dictionary in d.get("monumentos", []):
		var margen := float(m.get("margen_m", 0.0))
		for plaza in [false, true]:
			for e in m.get("plazas" if plaza else "exclusion", []):
				var pol := PackedVector2Array()
				for q in e:
					pol.append(Vector2(float(q[0]), float(q[1])))
				if pol.size() < 3:
					continue
				var caja := Rect2(pol[0], Vector2.ZERO)
				for p in pol:
					caja = caja.expand(p)
				var mg := 0.0 if plaza else margen
				_huellas.append({"id": m["id"], "pol": pol, "margen": mg, "caja": caja.grow(mg), "plaza": plaza})


## ¿El punto real p cae en la huella de algún monumento (o a menos de su margen)?
## Con plazas = true también cuenta en las plazas de alrededor ("plazas" del JSON),
## donde solo se quita el relleno.
static func excluido(p: Vector2, plazas := false) -> bool:
	_preparar()
	for h: Dictionary in _huellas:
		if (h["plaza"] and not plazas) or not (h["caja"] as Rect2).has_point(p):
			continue
		var pol: PackedVector2Array = h["pol"]
		if Geometry2D.is_point_in_polygon(p, pol):
			return true
		var m: float = h["margen"]
		if m > 0.0:
			for i in pol.size():
				var q := Geometry2D.get_closest_point_to_segment(p, pol[i], pol[(i + 1) % pol.size()])
				if q.distance_to(p) <= m:
					return true
	return false


## ¿Se quita este edificio de mapa/intermedio ({"id", "p": [[x, z], ...]})? Por el
## centro (promedio de vértices): en la huella del monumento, cualquiera; en sus
## plazas, solo los de relleno (id "g…", mapa/rellenar_manzanas.py).
static func excluido_edificio(e: Dictionary) -> bool:
	var puntos: Array = e.get("p", [])
	if puntos.is_empty():
		return false
	var c := Vector2.ZERO
	for q in puntos:
		c += Vector2(float(q[0]), float(q[1]))
	c /= puntos.size()
	return excluido(c, str(e.get("id", "")).begins_with("g"))


## Texto que cambia si cambian las huellas que tocan el cuadro (i, j) de lado
## `tam`: va en la huella de reuso de generar_cuadros.gd para rehacer solo esos.
static func firma_cuadro(i: int, j: int, tam: float) -> String:
	_preparar()
	var r := Rect2(i * tam, j * tam, tam, tam)
	var s := ""
	for h: Dictionary in _huellas:
		if (h["caja"] as Rect2).intersects(r):
			s += "%s:%s:%s;" % [h["id"], h["margen"], h["pol"]]
	return s


static func hay() -> bool:
	_preparar()
	return not _huellas.is_empty()
