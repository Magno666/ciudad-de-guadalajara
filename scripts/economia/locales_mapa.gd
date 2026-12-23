class_name LocalesMapa
extends RefCounted
## Dónde quedan las tiendas del mapa (puerta + giro) para la economía.
##
## El generador (scripts/herramientas/generar_cuadros.gd) pinta la fachada de un
## local en el edificio pero no guarda dónde quedó. Mientras no deje un meta
## "locales" en el cuadro, aquí se repite su misma regla sobre
## mapa/intermedio/c_I_J.json (lo mismo que lee el tránsito):
## - tienda real de OSM (`e.tienda` en locales.nombres) o, si no,
## - relleno: semilla = |hash(id)|, semilla % 100 < porcentaje_frentes →
##   LOCALES_RELLENO[(semilla / 100) % n].
## Puerta = centro de la bahía del local en la arista del frente (`e.f`), con
## bahías de `texturas.ancho_bahia_m`, como `_edificio()` del generador.
##
## Si el cuadro trae meta "locales" (Array de [x, z, nx, nz, giro] reales) se usa eso.

var nombres: Array = []
var relleno: Array = []
var porcentaje := 40
var ancho_bahia := 3.6


func _init() -> void:
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	if not cfg is Dictionary:
		return
	var loc: Dictionary = cfg.get("locales", {})
	nombres = loc.get("nombres", [])
	var solo_reales: Array = loc.get("solo_reales", [])
	relleno = nombres.filter(func(x: String) -> bool: return not solo_reales.has(x))
	porcentaje = int(loc.get("porcentaje_frentes", 40))
	ancho_bahia = float(cfg.get("texturas", {}).get("ancho_bahia_m", 3.6))


static func ruta_intermedio(k: Vector2i) -> String:
	return "res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y]


## Giro (nombre de fachada) de un edificio del intermedio, o "".
func giro_de(e: Dictionary) -> String:
	if int(e.get("f", -1)) < 0:
		return ""
	var t := str(e.get("tienda", ""))
	if t != "" and nombres.has(t):
		return t
	if relleno.is_empty():
		return ""
	var semilla := absi(hash(str(e["id"])))
	if semilla % 100 < porcentaje:
		return relleno[(semilla / 100) % relleno.size()]
	return ""


## Tiendas de un cuadro cuyo giro está en `interesan` (giro -> cualquier cosa).
## Devuelve [{giro, pos: Vector2 real (en la fachada), normal: Vector2 hacia la calle}].
func de_intermedio(d: Dictionary, interesan: Dictionary) -> Array[Dictionary]:
	var lista: Array[Dictionary] = []
	for e: Dictionary in d.get("edificios", []):
		var giro := giro_de(e)
		if giro == "" or not interesan.has(giro):
			continue
		var p: Array = e["p"]
		var n := p.size()
		if n < 3:
			continue
		var area2 := 0.0
		for k in n:
			area2 += float(p[k][0]) * float(p[(k + 1) % n][1]) - float(p[(k + 1) % n][0]) * float(p[k][1])
		var signo := -1.0 if area2 > 0.0 else 1.0
		var f := int(e["f"]) % n
		var a := Vector2(p[f][0], p[f][1])
		var b := Vector2(p[(f + 1) % n][0], p[(f + 1) % n][1])
		var largo := a.distance_to(b)
		if largo < 0.05:
			continue
		var bahias := maxf(1.0, roundf(largo / ancho_bahia))
		var bahia_local := floorf((bahias - 1.0) * 0.5)
		var puerta := a.lerp(b, (bahia_local + 0.5) / bahias)
		var dir := (b - a) / largo
		var normal := Vector2(-dir.y, dir.x) * signo
		lista.append({"giro": giro, "pos": puerta, "normal": normal})
	return lista


## Igual pero desde el meta "locales" de un cuadro ya generado.
static func de_meta(meta: Array, interesan: Dictionary) -> Array[Dictionary]:
	var lista: Array[Dictionary] = []
	for m: Array in meta:
		if m.size() >= 5 and interesan.has(str(m[4])):
			lista.append({"giro": str(m[4]), "pos": Vector2(m[0], m[1]), "normal": Vector2(m[2], m[3])})
	return lista
