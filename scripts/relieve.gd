class_name Relieve
extends RefCounted
## Altura real del terreno (capa mapa/relieve/, ver docs/relieve.md).
## Todo es estático: `Relieve.altura(x, z)` con x, z REALES (origen = Catedral,
## o sea `Ciudad.a_real(pos)`), en metros relativos a la Catedral.
## Sin mapa/relieve/ (mapa viejo) todo da 0: el mapa sigue plano.
##
## La superficie entre muestras son dos triángulos por celda, partidos por la
## diagonal noreste–suroeste (de (col+1, fila) a (col, fila+1)): exactamente la
## malla del piso que arma scripts/herramientas/generar_cuadros.gd y la de su
## HeightMapShape3D (así parte las celdas el motor de física de Godot).
##
## Los .r16 salen de FuenteMapa: en la web se bajan junto con su cuadro; mientras
## no llegan, cuadro() devuelve vacío SIN guardarlo (altura() da 0 ese rato) y
## Ciudad pausa el juego si es el cuadro del jugador.

const CARPETA := "res://mapa/relieve"
const MAX_CACHE := 400   # cuadros en memoria (~1.7 MB)

static var _listo := false
static var _activo := false
static var _tam := 250.0
static var _n := 33
static var _paso := 7.8125
static var _unidad := 0.01
static var _cache := {}  # Vector2i -> PackedFloat32Array (n*n metros) o vacío si no hay archivo
static var _vacio := PackedFloat32Array()


static func _preparar() -> void:
	if _listo:
		return
	_listo = true
	var ruta := CARPETA + "/indice.json"
	if not FuenteMapa.remota() and not FileAccess.file_exists(ruta):
		return
	var ind: Variant = FuenteMapa.leer_indice(ruta)
	if ind == null:
		return
	if not ind is Dictionary:
		push_warning("Relieve: indice.json ilegible; el mapa queda plano")
		return
	_tam = float(ind["tamano_cuadro_m"])
	_n = int(ind["muestras_por_lado"])
	_paso = float(ind["paso_m"])
	_unidad = float(ind["unidad_m"])
	_activo = true


## ¿Hay capa de relieve? (si no, todo es plano y altura() da 0)
static func activo() -> bool:
	_preparar()
	return _activo


static func muestras_por_lado() -> int:
	_preparar()
	return _n


static func paso() -> float:
	_preparar()
	return _paso


## Alturas del cuadro k (n×n, fila = z de norte a sur, columna = x) en metros.
## Vacío si el cuadro no está en la capa.
static func cuadro(k: Vector2i, prioridad := 0.5) -> PackedFloat32Array:
	_preparar()
	if not _activo:
		return _vacio
	var c: Variant = _cache.get(k)
	if c != null:
		return c
	if _cache.size() >= MAX_CACHE:
		_cache.clear()
	var datos := PackedFloat32Array()
	var ruta := CARPETA + "/c_%d_%d.r16" % [k.x, k.y]
	if FuenteMapa.es_remota(ruta):
		var e := FuenteMapa.pedir(ruta, prioridad)
		if e == FuenteMapa.BAJANDO:
			return _vacio  # todavía no llega: no se guarda, se vuelve a intentar
		ruta = FuenteMapa.ruta(ruta) if e == FuenteMapa.LISTO else ""
	if not ruta.is_empty() and FileAccess.file_exists(ruta):
		var b := FileAccess.get_file_as_bytes(ruta)
		if b.size() == 4 + _n * _n * 2:
			var base := b.decode_s32(0)
			datos.resize(_n * _n)
			for m in _n * _n:
				datos[m] = (base + b.decode_s16(4 + m * 2)) * _unidad
	_cache[k] = datos
	return datos


## ¿Ya se sabe la altura real en (x, z)? En la web el .r16 llega por HTTP y,
## mientras, altura() da 0 (quien asiente algo una sola vez al arrancar, como
## los monumentos, lo dejaría enterrado). Si falta, lo pide con `prioridad`
## (FuenteMapa: menor = antes; los cuadros del jugador usan 0.5).
static func lista(x: float, z: float, prioridad := 0.5) -> bool:
	_preparar()
	if not _activo:
		return true
	var k := Vector2i(floori(x / _tam), floori(z / _tam))
	if _cache.has(k):
		return true
	cuadro(k, prioridad)
	return _cache.has(k)


## Altura del terreno en la posición REAL (x, z).
static func altura(x: float, z: float) -> float:
	_preparar()
	if not _activo:
		return 0.0
	var i := floori(x / _tam)
	var j := floori(z / _tam)
	var a := cuadro(Vector2i(i, j))
	if a.is_empty():
		return 0.0
	var u := (x - i * _tam) / _paso
	var v := (z - j * _tam) / _paso
	var c := mini(int(u), _n - 2)
	var f := mini(int(v), _n - 2)
	var fu := u - c
	var fv := v - f
	var k := f * _n + c
	var h10 := a[k + 1]
	var h01 := a[k + _n]
	if fu + fv <= 1.0:
		var h00 := a[k]
		return h00 + (h10 - h00) * fu + (h01 - h00) * fv
	var h11 := a[k + _n + 1]
	return h11 + (h01 - h11) * (1.0 - fu) + (h10 - h11) * (1.0 - fv)


## Normal del terreno (diferencias centrales a medio paso), en posición REAL.
static func normal(x: float, z: float) -> Vector3:
	if not activo():
		return Vector3.UP
	var d := _paso * 0.5
	var dx := altura(x + d, z) - altura(x - d, z)
	var dz := altura(x, z + d) - altura(x, z - d)
	return Vector3(-dx, 2.0 * d, -dz).normalized()


static func vaciar_cache() -> void:
	_cache.clear()
