class_name Ciudad
extends Node3D
## Carga y descarga los cuadros del mapa (mapa/cuadros/c_I_J.scn) alrededor del
## objetivo (el jugador), en segundo plano para que no se trabe el juego.
## Debajo pone un suelo "infinito" con colisión para que nunca haya vacío.
## Los radios de carga vienen de mapa/config_mapa.json, salvo que la calidad de
## vista los cambie con fijar_radios() (scripts/vista/vista.gd).
## Los archivos salen de FuenteMapa: en escritorio del .pck (como siempre); en la
## web se bajan por HTTP solo los cuadros cercanos (docs/mapa_web.md). En ese
## modo, si el cuadro bajo el jugador todavía no llega, se pausa el juego con un
## aviso hasta que llegue (no se cae bajo el piso ni aparece dentro de un edificio).

## Avisa a otros sistemas (peatones, minimapa…) qué cuadros existen ahora.
## El nodo del cuadro trae meta "banquetas" (ver docs/interfaz_mapa.md).
signal cuadro_cargado(cuadro: Vector2i, nodo: Node3D)
signal cuadro_descargado(cuadro: Vector2i)
## El mundo se recorrió `desplazamiento` (se le RESTÓ a todo) para que el jugador
## vuelva a quedar cerca del (0,0) y no haya temblor por falta de precisión.
## Quien guarde posiciones globales debe restarles `desplazamiento`.
signal origen_movido(desplazamiento: Vector3)

@export var objetivo: Node3D
## Piso de seguridad con colisión (plano infinito). Sin relieve se queda en y=0.1
## como siempre; con relieve (docs/relieve.md) se pone a la altura del terreno
## bajo el objetivo solo mientras su cuadro no ha cargado, y si no se esconde abajo.
@export var piso_infinito: Node3D
@export var intervalo: float = 0.25
## Cuadros ya cargados (en hilo) se meten al árbol de a uno por frame; si el
## primero tardó menos que esto (ms), se mete otro en el mismo frame.
@export var presupuesto_agregar_ms: float = 3.0

var aparicion := Vector3.ZERO   ## punto de calle junto a la Catedral (lo da el importador)
## Posición real (mapa, origen = Catedral) = posición en escena + origen.
var origen := Vector3.ZERO

var _tam: float
var _radio_carga: int
var _radio_descarga: int
var _recentrar_a: float
var _existentes := {}   # Vector2i -> true si hay archivo para ese cuadro
## Versión pública: solo los cuadros que tocan este círculo (real x, z; radio m).
## Lo pone Mundo antes de _ready (ver limitar_a_circulo y scripts/modo/limite_mapa.gd).
var limite_centro := Vector2.ZERO
var limite_radio := 0.0
var _cargados := {}     # Vector2i -> Node3D
var _pendientes := {}   # Vector2i -> ruta en carga
var _listos := {}       # Vector2i -> PackedScene ya cargada, esperando turno para entrar al árbol
var _reloj := 0.0
## Medición (prueba_vista, telemetría): ms más alto que tomó en un solo frame
## meter cuadros al árbol (instanciar + señal cuadro_cargado y sus oyentes).
var agregar_ms_max := 0.0
var _min_cargado := 0.0  # altura mínima del terreno en los cuadros cargados (real)
var _min_cuadro := {}    # Vector2i -> altura mínima de ese cuadro
var _remota := false
var _bajando := {}       # Vector2i -> true: sus archivos se están bajando (solo remota)
var _pausa_mia := false  # la pausa la puso Ciudad (esperando el cuadro del jugador)
var _aviso: CanvasLayer
var _ajustar_altura_objetivo := false
## Medición (prueba_mapa_remoto): ms desde el arranque hasta que el cuadro del
## jugador y todos los del radio de carga quedaron en el árbol (-1 = aún no).
var ms_ciudad_lista := -1
var ms_cuadro_jugador := -1
var pausas := 0
@onready var _suelo: MeshInstance3D = $SueloLejano


func _ready() -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	_radio_carga = int(cfg["streaming"]["radio_carga_cuadros"])
	_radio_descarga = int(cfg["streaming"]["radio_descarga_cuadros"])
	_recentrar_a = float(cfg["streaming"]["recentrar_a_m"])
	_remota = FuenteMapa.remota()
	var ind: Dictionary = FuenteMapa.leer_indice("res://mapa/cuadros/indice.json")
	_tam = float(ind["tamano_cuadro_m"])
	for par in ind["cuadros"]:
		_existentes[Vector2i(int(par[0]), int(par[1]))] = true
	if limite_radio > 0.0:
		limitar_a_circulo(limite_centro, limite_radio)
	aparicion = Vector3(ind["aparicion"][0], 0.0, ind["aparicion"][1])
	aparicion.y = altura_en(aparicion) + 0.5
	if _remota:
		# sigue trabajando con el juego en pausa (sus cuadros sí se pausan, ver _agregar)
		process_mode = Node.PROCESS_MODE_ALWAYS
		_ajustar_altura_objetivo = Relieve.cuadro(_cuadro_de(aparicion)).is_empty()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mapa-remoto-prueba"):
			var prueba := Node.new()
			prueba.set_script(load("res://scripts/fuente_mapa/prueba_mapa_remoto.gd"))
			prueba.set("ciudad", self)
			add_child.call_deferred(prueba)
	var c: Array = cfg["colores"]["suelo"]
	(_suelo.material_override as StandardMaterial3D).albedo_color = Color(c[0], c[1], c[2]).darkened(0.05)


## Carga de golpe (sin hilo) lo que rodea a `pos`; para el arranque.
## En remoto carga de golpe lo que ya esté en la caché (lo bajó la escena de
## arranque) y pide lo demás; el resto lo hace _process (con pausa si hace falta).
func cargar_ya(pos: Vector3) -> void:
	var centro := _cuadro_de(pos)
	for k in _alrededor(centro, _radio_carga):
		if not _cargados.has(k):
			var ruta := _ruta_lista(k, _distancia(k, centro))
			if not ruta.is_empty():
				_agregar(k, load(ruta))
	_reloj = intervalo


func _process(delta: float) -> void:
	if objetivo == null:
		return
	var p_obj := objetivo.global_position
	if Relieve.activo():
		# el suelo lejano (sin silueta) va abajo de todo lo cargado para no tapar barrancas
		_suelo.global_position = Vector3(p_obj.x, _min_cargado - 0.5 - origen.y, p_obj.z)
		if piso_infinito:
			var bajo_cuadro := _cargados.has(_cuadro_de(p_obj))
			piso_infinito.global_position.y = (_min_cargado - 60.0 if bajo_cuadro else altura_escena(p_obj) + 0.1 - 0.05)
	else:
		_suelo.global_position = Vector3(p_obj.x, -0.02, p_obj.z)
	_recoger_cargados()
	_meter_listos()
	if _remota:
		_vigilar_cuadro_jugador()
	_reloj += delta
	if _reloj < intervalo:
		return
	_reloj = 0.0
	_recentrar_si_hace_falta()
	var centro := _cuadro_de(objetivo.global_position)

	for k in _alrededor(centro, _radio_carga):
		if not _cargados.has(k) and not _pendientes.has(k) and not _listos.has(k):
			var ruta := _ruta_lista(k, _distancia(k, centro))
			if not ruta.is_empty():
				_bajando.erase(k)
				_pendientes[k] = ruta
				ResourceLoader.load_threaded_request(ruta)

	for k in _bajando.keys():
		if _lejos(k, centro) or _distancia(k, centro) > _radio_carga:
			_bajando.erase(k)
			for r in FuenteMapa.archivos_cuadro(k):
				FuenteMapa.cancelar(r)

	for k in _listos.keys():
		if _lejos(k, centro):
			_listos.erase(k)  # ya no hace falta: se descarta sin instanciarlo

	for k in _cargados.keys():
		if _lejos(k, centro):
			_cargados[k].queue_free()
			_cargados.erase(k)
			if _remota:
				for r in FuenteMapa.archivos_cuadro(k):
					FuenteMapa.fijar(r, false)
			_actualizar_min()
			cuadro_descargado.emit(k)


## Pasa a _listos lo que el hilo de carga ya terminó (consultar es barato).
func _recoger_cargados() -> void:
	for k in _pendientes.keys():
		var estado := ResourceLoader.load_threaded_get_status(_pendientes[k])
		if estado == ResourceLoader.THREAD_LOAD_LOADED:
			_listos[k] = ResourceLoader.load_threaded_get(_pendientes[k])
			_pendientes.erase(k)
		elif estado == ResourceLoader.THREAD_LOAD_FAILED or estado == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("No cargó el cuadro %s" % k)
			_pendientes.erase(k)


## Mete al árbol los cuadros ya cargados, el más cercano al jugador primero:
## siempre uno por frame y más solo si sobra presupuesto_agregar_ms. Instanciar
## un cuadro y atender cuadro_cargado (tránsito, peatones, silueta…) cuesta
## 1–6 ms; meter de golpe una fila de 5–7 cuadros daba tirones de 15–40 ms.
func _meter_listos() -> void:
	if _listos.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var centro := _cuadro_de(objetivo.global_position)
	var limite := t0 + int(presupuesto_agregar_ms * 1000.0)
	while not _listos.is_empty():
		var mejor: Vector2i = _listos.keys()[0]
		var dmin := 1 << 30
		for k: Vector2i in _listos:
			var d := maxi(absi(k.x - centro.x), absi(k.y - centro.y))
			if d < dmin:
				dmin = d
				mejor = k
		var escena: PackedScene = _listos[mejor]
		_listos.erase(mejor)
		if dmin <= _radio_descarga:
			_agregar(mejor, escena)
		if Time.get_ticks_usec() >= limite:
			break
	agregar_ms_max = maxf(agregar_ms_max, (Time.get_ticks_usec() - t0) / 1000.0)


func _lejos(k: Vector2i, centro: Vector2i) -> bool:
	return _distancia(k, centro) > _radio_descarga


func _distancia(k: Vector2i, centro: Vector2i) -> int:
	return maxi(absi(k.x - centro.x), absi(k.y - centro.y))


## Ruta desde la que ya se puede cargar el cuadro k, o "" si sus archivos
## (escena, relieve, intermedio) siguen bajando. Local: siempre la de res://.
func _ruta_lista(k: Vector2i, prioridad: float) -> String:
	if not _remota:
		return _ruta(k)
	var archivos := FuenteMapa.archivos_cuadro(k)
	if not FuenteMapa.resueltos(archivos, prioridad):
		_bajando[k] = true
		return ""
	_bajando.erase(k)
	var ruta := FuenteMapa.ruta(archivos[0])
	if ruta.is_empty():
		push_warning("Ciudad: el servidor no tiene el cuadro %s; se quita del índice" % k)
		_existentes.erase(k)
	return ruta


## Solo remoto: pausa el juego mientras el cuadro bajo el jugador no ha llegado.
func _vigilar_cuadro_jugador() -> void:
	var k := _cuadro_de(objetivo.global_position)
	# (si el objetivo está congelado, p. ej. viajando en el Tren Ligero, no hace falta pausar)
	var falta := _existentes.has(k) and not _cargados.has(k) and objetivo.process_mode != Node.PROCESS_MODE_DISABLED
	if not falta:
		if ms_cuadro_jugador < 0:
			ms_cuadro_jugador = Time.get_ticks_msec()
		if ms_ciudad_lista < 0 and cuadros_pendientes() == 0 and _bajando.is_empty():
			ms_ciudad_lista = Time.get_ticks_msec()
			print("Ciudad: lista en %d ms (%d cuadros, %.1f MB bajados)" % [ms_ciudad_lista,
				_cargados.size(), FuenteMapa.bytes_bajados / 1048576.0])
			if FuenteMapa.cifrado():
				print("Ciudad: " + FuenteMapa.resumen_descifrado())
		if _ajustar_altura_objetivo and not Relieve.cuadro(k).is_empty():
			# arrancó sin relieve (sin escena de arranque): se sube al piso real
			_ajustar_altura_objetivo = false
			aparicion.y = altura_en(aparicion) + 0.5
			objetivo.global_position.y = altura_escena(objetivo.global_position) + 0.5
		if _pausa_mia:
			_pausa_mia = false
			get_tree().paused = false
			_aviso.hide()
			# lo pusieron aquí (Tren Ligero, pruebas…) cuando el relieve aún no
			# llegaba: si quedó bajo el piso real, se sube
			var piso := altura_escena(objetivo.global_position)
			if objetivo.global_position.y < piso - 0.3:
				objetivo.global_position.y = piso + 0.5
		return
	_reloj = intervalo  # que pida en cada frame mientras espera
	var config := FuenteMapa._cfg
	if _pausa_mia or get_tree().paused or not config.pausar_si_falta_cuadro:
		return
	_pausa_mia = true
	pausas += 1
	get_tree().paused = true
	if _aviso == null:
		_aviso = _armar_aviso(config.texto_cargando)
	_aviso.show()


func _armar_aviso(texto: String) -> CanvasLayer:
	var capa := CanvasLayer.new()
	capa.layer = 50
	capa.process_mode = Node.PROCESS_MODE_ALWAYS
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiqueta.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	etiqueta.add_theme_font_size_override("font_size", 28)
	etiqueta.add_theme_color_override("font_outline_color", Color.BLACK)
	etiqueta.add_theme_constant_override("outline_size", 6)
	capa.add_child(etiqueta)
	add_child(capa)
	return capa


## Altura del terreno (relieve, docs/relieve.md) en una posición REAL del mapa
## (origen = Catedral). Es el piso de patios y predios; las calles van ~0.1 m
## arriba y las banquetas +0.26 (lo mismo que en el mapa plano, que da 0).
## Úsala para poner cualquier cosa en el piso: `p.y = ciudad.altura_en(p) + alto`.
func altura_en(pos_real: Vector3) -> float:
	return Relieve.altura(pos_real.x, pos_real.z)


## Lo mismo con una posición de la ESCENA; devuelve la Y de la escena.
func altura_escena(pos: Vector3) -> float:
	return Relieve.altura(pos.x + origen.x, pos.z + origen.z) - origen.y


## Convierte una posición de la escena a la posición real en el mapa (y al revés).
func a_real(pos: Vector3) -> Vector3:
	return pos + origen


func a_escena(pos_real: Vector3) -> Vector3:
	return pos_real - origen


func _recentrar_si_hace_falta() -> void:
	var p := objetivo.global_position
	if Vector2(p.x, p.z).length() < _recentrar_a:
		return
	# se recorre en múltiplos del cuadro para que todo quede alineado
	var d := Vector3(snappedf(p.x, _tam), 0.0, snappedf(p.z, _tam))
	origen += d
	objetivo.global_position -= d
	for k in _cargados:
		_cargados[k].position -= d
	origen_movido.emit(d)


## ¿Hay cuadro k en el mapa? (según el índice; no importa si está cargado)
func existe_cuadro(k: Vector2i) -> bool:
	return _existentes.has(k)


func cuadros_cargados() -> int:
	return _cargados.size()


## Cuadros pedidos que todavía no entran al árbol (cargando en segundo plano o
## esperando su turno en _meter_listos).
func cuadros_pendientes() -> int:
	return _pendientes.size() + _listos.size()


## Cambia en caliente cuántos cuadros se cargan alrededor del jugador (lo usa la
## calidad de vista, scripts/vista/vista.gd). Sin llamarla quedan los de
## mapa/config_mapa.json. En el siguiente ciclo carga/descarga lo que haga falta.
func fijar_radios(carga: int, descarga: int) -> void:
	_radio_carga = maxi(0, carga)
	_radio_descarga = maxi(descarga, _radio_carga + 1)
	_reloj = intervalo


func radio_carga() -> int:
	return _radio_carga


## Olvida los cuadros que quedan todos fuera del círculo (no se piden nunca).
## Devuelve cuántos quedan.
func limitar_a_circulo(centro: Vector2, radio: float) -> int:
	for k: Vector2i in _existentes.keys():
		if not cuadro_toca_circulo(k, _tam, centro, radio):
			_existentes.erase(k)
	return _existentes.size()


static func cuadro_toca_circulo(k: Vector2i, tam: float, centro: Vector2, radio: float) -> bool:
	var cerca := Vector2(clampf(centro.x, k.x * tam, (k.x + 1) * tam), clampf(centro.y, k.y * tam, (k.y + 1) * tam))
	return cerca.distance_to(centro) <= radio


func tamano_cuadro() -> float:
	return _tam


func _agregar(k: Vector2i, escena: PackedScene) -> void:
	if escena == null or _cargados.has(k):
		return
	var nodo: Node3D = escena.instantiate()
	nodo.position -= origen  # el archivo guarda la posición real del cuadro
	if _remota:
		nodo.process_mode = Node.PROCESS_MODE_PAUSABLE  # Ciudad va en ALWAYS
		for r in FuenteMapa.archivos_cuadro(k):
			FuenteMapa.fijar(r, true)
	add_child(nodo)
	_cargados[k] = nodo
	_actualizar_min()
	cuadro_cargado.emit(k, nodo)


## Cuadros cargados ahora mismo: {Vector2i: Node3D}. Para quien se conecte tarde.
func cuadros_actuales() -> Dictionary:
	return _cargados


## Altura mínima del terreno entre los cuadros cargados (para el suelo lejano).
func _actualizar_min() -> void:
	if not Relieve.activo():
		return
	var m := INF
	for k: Vector2i in _cargados:
		if not _min_cuadro.has(k):
			var mk := INF
			for v in Relieve.cuadro(k):
				mk = minf(mk, v)
			_min_cuadro[k] = mk
		m = minf(m, _min_cuadro[k])
	for k in _min_cuadro.keys():
		if not _cargados.has(k):
			_min_cuadro.erase(k)
	_min_cargado = 0.0 if m == INF else m


func _alrededor(centro: Vector2i, radio: int) -> Array[Vector2i]:
	var lista: Array[Vector2i] = []
	for dx in range(-radio, radio + 1):
		for dz in range(-radio, radio + 1):
			var k := centro + Vector2i(dx, dz)
			if _existentes.has(k):
				lista.append(k)
	return lista


func _cuadro_de(pos: Vector3) -> Vector2i:
	var real := pos + origen
	return Vector2i(floori(real.x / _tam), floori(real.z / _tam))


func _ruta(k: Vector2i) -> String:
	return "res://mapa/cuadros/c_%d_%d.scn" % [k.x, k.y]
