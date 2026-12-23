class_name ControlesTactiles
extends CanvasLayer
## Controles en pantalla para el celular (los pone PerfilCelular.en_mundo si hay
## pantalla táctil). Multitáctil de verdad: cada dedo tiene su papel.
##   - Dedo que cae en la parte izquierda: joystick (caminar / volante).
##   - Dedo en la derecha que no cae en un botón: arrastrar mueve la cámara.
##   - Botones (recursos/celular/config_tactil.tres): a pie (golpe, saltar,
##     correr, E) y en carro (acelerar, reversa, freno, claxon, bajar y la E
##     solo cuando hay un aviso: misión, carrera, tren…); mapa y pausa siempre.
##   - Botones de contexto (píldoras arriba a la derecha) que piden otros
##     sistemas con el grupo «botones_tactiles» (ver ConfigTactil).
##   - Un nodo del grupo «tactil_captura» con `captura_toques()` = true se
##     queda con los toques (p. ej. el modo dios esperando un toque en el minimapa).
## Todo entra por las MISMAS acciones que el teclado (mover_*, saltar, correr,
## atacar, claxon, subir_carro, opciones…), así que el juego no distingue: el
## teclado sigue igual en la PC y aquí nada más se aprietan esas acciones.
## En vertical tapa la pantalla con «Gira tu teléfono».

@export var config: ConfigTactil
@export var jugador: Jugador

const EJES := ["mover_izq", "mover_der", "mover_adelante", "mover_atras"]
## Meta de las teclas que mandan los botones (para no confundirlas con el teclado).
const META_TACTIL := &"tactil"

var _lienzo: Control
var _aviso_girar: Control
## índice del dedo -> {"papel": "joy"|"cam"|"btn", "boton": BotonTactil, "ultimo": Vector2}
var _dedos := {}
var _joy_centro := Vector2.ZERO
var _joy_vector := Vector2.ZERO   # -1..1, y hacia abajo = atrás
var _en_carro := false
var _ejes_apretados := {}         # acción -> true (las que apretó el joystick)
var _visible_tactil := true       # en PC con pantalla táctil: solo tras el primer toque
var _mapa_grande := false
var _creditos_subidos := false
var _fuente: Font
## Píldoras de contexto de este cuadro: {texto, tecla?, accion?, llamar?, rect: Rect2}
var _pildoras: Array[Dictionary] = []
var _caja_pildora: StyleBoxFlat


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fuente = ThemeDB.fallback_font
	_lienzo = Control.new()
	_lienzo.name = "Lienzo"
	_lienzo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lienzo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lienzo.draw.connect(_dibujar)
	add_child(_lienzo)
	# El aviso de girar va en su propia capa, encima de todo (también del título).
	var capa := CanvasLayer.new()
	capa.layer = 120
	add_child(capa)
	_aviso_girar = Control.new()
	_aviso_girar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aviso_girar.mouse_filter = Control.MOUSE_FILTER_STOP  # tapa los toques al menú de atrás
	_aviso_girar.draw.connect(_dibujar_girar)
	capa.add_child(_aviso_girar)
	_visible_tactil = PerfilCelular.activo()
	_joy_centro = _reposo()
	get_viewport().size_changed.connect(_al_cambiar_tamano)
	_al_cambiar_tamano()


func _al_cambiar_tamano() -> void:
	_aviso_girar.visible = _vertical()
	_joy_centro = _reposo()
	_lienzo.queue_redraw()
	_aviso_girar.queue_redraw()


func _vertical() -> bool:
	var t := _tam()
	return t.y > t.x * 1.05


func _tam() -> Vector2:
	return get_viewport().get_visible_rect().size


## ¿Se juega ahorita? (sin pausa, sin menú, en horizontal, con los controles visibles)
func _jugando() -> bool:
	return _visible_tactil and not get_tree().paused and not _vertical() and jugador != null \
		and not _algun_menu_abierto()


## Un menú del grupo «menu_pausa» abierto (la tienda puede ir en cámara lenta
## sin pausar el árbol): los dedos son para el menú, no para el joystick.
func _algun_menu_abierto() -> bool:
	for n in get_tree().get_nodes_in_group("menu_pausa"):
		if n.has_method("esta_abierta") and n.esta_abierta():
			return true
	return false


func _process(_delta: float) -> void:
	var en_carro := jugador != null and jugador.carro != null
	if en_carro != _en_carro:
		_en_carro = en_carro
		_soltar_todo()
	if not _jugando() and not _dedos.is_empty():
		_soltar_todo()
	_aplicar_joystick()
	_juntar_pildoras()
	_lienzo.visible = _jugando() or _menu_pausa_abierto()
	_acomodar_otros()
	_lienzo.queue_redraw()  # el texto de la «E» sigue al aviso de la acción


## Lo de otros que estorba a los dedos: el letrero de la calle se recorre a la
## izquierda de los botones y Créditos/Opciones suben (abajo va el joystick).
func _acomodar_otros() -> void:
	var escena := get_tree().current_scene
	if escena == null:
		return
	var nc := escena.get_node_or_null("NombreCalle") as CanvasLayer
	if nc:
		nc.offset = Vector2(-config.corrimiento_nombre_calle * _tam().y if _visible_tactil else 0.0, 0.0)
	if config.subir_creditos and not _creditos_subidos and _visible_tactil:
		var aviso := escena.get_node_or_null("Creditos/Aviso") as Control
		if aviso:
			_creditos_subidos = true
			aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, int(_tam().y * 0.02))


# ---------------------------------------------------------------- entrada

func _input(evento: InputEvent) -> void:
	# El navegador convierte el primer dedo también en «mouse» (para que los
	# menús funcionen con el dedo). Jugando, ese mouse falso no debe picar
	# botones que queden debajo del joystick o de nuestros botones.
	if _capturado():
		return   # otro sistema quiere los toques tal cual (y su mouse falso)
	if evento is InputEventMouse and evento.device == InputEvent.DEVICE_ID_EMULATION:
		if _sobre_libre((evento as InputEventMouse).position):
			return   # botón de otro (p. ej. «EN VIVO prender»): que lo reciba
		if _jugando() and (evento is InputEventMouseMotion or _zona_propia((evento as InputEventMouse).position)):
			get_viewport().set_input_as_handled()
		return
	if evento is InputEventKey and not PerfilCelular.activo() and not evento.has_meta(META_TACTIL):
		# PC con pantalla táctil: en cuanto usa el teclado se esconden los botones.
		if _visible_tactil:
			_visible_tactil = false
			_soltar_todo()
		return
	if evento is InputEventScreenTouch:
		var t := evento as InputEventScreenTouch
		if not t.pressed:
			# al SOLTAR: el navegador solo da «gesto del usuario» con touchend
			_pedir_pantalla_completa()
		if t.pressed:
			if not _visible_tactil:
				_visible_tactil = true
				return
			if not _jugando():
				# con Opciones abierto (pausa) el botón ⏸ sigue: lo cierra (en el cel
				# el menú no cabe entero y «Cerrar» puede quedar fuera de la pantalla)
				var bp := _boton_en(t.position)
				if bp and bp.tipo == BotonTactil.Tipo.PAUSA and _menu_pausa_abierto():
					_apretar_boton(bp, true)
					get_viewport().set_input_as_handled()
				return
			if _sobre_libre(t.position):
				return
			_dedo_nuevo(t.index, t.position)
			get_viewport().set_input_as_handled()
		elif _dedos.has(t.index):
			_soltar_dedo(t.index)
			get_viewport().set_input_as_handled()
	elif evento is InputEventScreenDrag:
		var d := evento as InputEventScreenDrag
		if not _dedos.has(d.index):
			return
		var dedo: Dictionary = _dedos[d.index]
		match dedo["papel"]:
			"joy":
				_mover_joystick(d.position)
			"cam":
				var mov: Vector2 = d.position - dedo["ultimo"]
				dedo["ultimo"] = d.position
				_mover_camara(mov)
		get_viewport().set_input_as_handled()


func _dedo_nuevo(indice: int, pos: Vector2) -> void:
	var pil := _pildora_en(pos)
	if not pil.is_empty():
		_dedos[indice] = {"papel": "pil", "pildora": pil, "ultimo": pos}
		_apretar_pildora(pil, true)
		return
	var b := _boton_en(pos)
	if b:
		_dedos[indice] = {"papel": "btn", "boton": b, "ultimo": pos}
		_apretar_boton(b, true)
	elif pos.x < _tam().x * config.zona_joystick and not _hay_papel("joy"):
		_dedos[indice] = {"papel": "joy", "ultimo": pos}
		if config.flotante:
			_joy_centro = pos
		_mover_joystick(pos)
	else:
		_dedos[indice] = {"papel": "cam", "ultimo": pos}


func _soltar_dedo(indice: int) -> void:
	var dedo: Dictionary = _dedos[indice]
	_dedos.erase(indice)
	match dedo["papel"]:
		"btn":
			_apretar_boton(dedo["boton"], false)
		"pil":
			_apretar_pildora(dedo["pildora"], false)
		"joy":
			_joy_vector = Vector2.ZERO
			_joy_centro = _reposo()


func _soltar_todo() -> void:
	for i in _dedos.keys():
		_soltar_dedo(i)
	_joy_vector = Vector2.ZERO
	_aplicar_joystick()


func _hay_papel(papel: String) -> bool:
	for i in _dedos:
		if _dedos[i]["papel"] == papel:
			return true
	return false


# ---------------------------------------------------------------- joystick y cámara

func _reposo() -> Vector2:
	var alto := _tam().y
	return Vector2(config.reposo.x * alto, alto - config.reposo.y * alto)


func _mover_joystick(pos: Vector2) -> void:
	var radio := config.radio_joystick * _tam().y
	var v := (pos - _joy_centro) / radio
	if v.length() > 1.0:
		v = v.normalized()
	var largo := v.length()
	if largo < config.zona_muerta:
		_joy_vector = Vector2.ZERO
	else:
		var util := clampf((largo - config.zona_muerta) / (config.a_fondo - config.zona_muerta), 0.0, 1.0)
		_joy_vector = v.normalized() * util


## Las acciones de movimiento se aprietan con fuerza (0..1), igual que un stick:
## jugador.gd y carro.gd las leen con get_axis / get_action_strength.
func _aplicar_joystick() -> void:
	var v := _joy_vector
	if _en_carro and config.carro_solo_volante:
		v.y = 0.0
	var fuerzas := {"mover_izq": maxf(0.0, -v.x), "mover_der": maxf(0.0, v.x),
		"mover_adelante": maxf(0.0, -v.y), "mover_atras": maxf(0.0, v.y)}
	for a in EJES:
		var f: float = fuerzas[a]
		if f > 0.0:
			Input.action_press(a, f)
			_ejes_apretados[a] = true
		elif _ejes_apretados.has(a):
			_ejes_apretados.erase(a)
			# en carro, el botón de acelerar/reversa también usa mover_*: no lo sueltes
			if not _boton_mantiene(a):
				Input.action_release(a)


func _boton_mantiene(accion: String) -> bool:
	for i in _dedos:
		var d: Dictionary = _dedos[i]
		if d["papel"] == "btn" and (d["boton"] as BotonTactil).accion == accion:
			return true
	return false


func _mover_camara(mov: Vector2) -> void:
	if jugador == null:
		return
	var alto := _tam().y
	var giro := -mov.x / alto * config.giro_por_pantalla
	var inclina := -mov.y / alto * config.inclina_por_pantalla * (-1.0 if config.invertir_y else 1.0)
	if jugador.carro != null:
		if jugador.carro.has_method("_mover_camara_a_mano"):
			jugador.carro.call("_mover_camara_a_mano", giro, inclina)
	else:
		jugador.call("_girar_camara", giro, inclina)


# ---------------------------------------------------------------- botones

func _botones() -> Array[BotonTactil]:
	var lista: Array[BotonTactil] = []
	for b in (config.botones_carro if _en_carro else config.botones_pie):
		if b.solo_con_aviso and not _hay_aviso_con_tecla():
			continue
		lista.append(b)
	lista.append_array(config.botones_siempre)
	return lista


## ¿Hay un aviso con tecla en pantalla? (la E en carro solo sale entonces)
func _hay_aviso_con_tecla() -> bool:
	var aviso := _aviso_actual()
	return not aviso.is_empty() and not str(aviso[1]).is_empty()


## ¿Algún sistema quiere los toques tal cual? (grupo «tactil_captura»)
func _capturado() -> bool:
	for n in get_tree().get_nodes_in_group("tactil_captura"):
		if n.has_method("captura_toques") and n.captura_toques():
			return true
	return false


# ---------------------------------------------------------------- píldoras de contexto

## Junta los botones de contexto que piden los demás (grupo «botones_tactiles»)
## y los acomoda en una fila arriba a la derecha.
func _juntar_pildoras() -> void:
	_pildoras.clear()
	if not _jugando():
		return
	var alto := _tam().y
	var h := config.contexto_alto * alto
	var letra := maxi(10, int(alto * config.contexto_letra))
	var x := _tam().x - config.contexto_derecha * alto
	var y := config.contexto_y * alto - h * 0.5
	for n in get_tree().get_nodes_in_group("botones_tactiles"):
		if not n.has_method("botones_tactiles"):
			continue
		for p in n.botones_tactiles():
			if not (p is Dictionary) or str(p.get("texto", "")).is_empty():
				continue
			var d: Dictionary = p
			var ancho := _fuente.get_string_size(str(d["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, letra).x + h * 0.8
			x -= ancho
			var nueva := d.duplicate()
			nueva["rect"] = Rect2(x, y, ancho, h)
			_pildoras.append(nueva)
			x -= config.contexto_separacion * alto


func _pildora_en(pos: Vector2) -> Dictionary:
	var margen := config.contexto_separacion * _tam().y * 0.4
	for p in _pildoras:
		if (p["rect"] as Rect2).grow(margen).has_point(pos):
			return p
	return {}


func _apretar_pildora(p: Dictionary, si: bool) -> void:
	if p.has("llamar"):
		var f: Callable = p["llamar"]
		if si and f.is_valid():
			f.call()
	elif p.has("accion"):
		if InputMap.has_action(str(p["accion"])):
			_mandar_accion(str(p["accion"]), si)
	elif p.has("tecla"):
		_mandar_tecla(int(p["tecla"]) as Key, si)


func _pildora_apretada(p: Dictionary) -> bool:
	for i in _dedos:
		if _dedos[i]["papel"] == "pil" and str(_dedos[i]["pildora"]["texto"]) == str(p["texto"]):
			return true
	return false


func _centro_boton(b: BotonTactil) -> Vector2:
	var t := _tam()
	var p := b.posicion * t.y
	match b.ancla:
		BotonTactil.Ancla.ABAJO_DERECHA:
			return Vector2(t.x - p.x, t.y - p.y)
		BotonTactil.Ancla.ARRIBA_DERECHA:
			return Vector2(t.x - p.x, p.y)
		BotonTactil.Ancla.ARRIBA_IZQUIERDA:
			return p
		_:
			return Vector2(p.x, t.y - p.y)


func _boton_en(pos: Vector2) -> BotonTactil:
	var alto := _tam().y
	for b in _botones():
		# un poco más grande que el dibujo: el dedo no es preciso
		if pos.distance_to(_centro_boton(b)) <= b.radio * alto * 1.2:
			return b
	return null


func _menu_pausa_abierto() -> bool:
	if not _visible_tactil or _vertical():
		return false
	for n in get_tree().get_nodes_in_group("menu_pausa"):
		if n.has_method("esta_abierta") and n.esta_abierta():
			return true
	return false


## Controles de otros nodos (grupo «tactil_libre») que el dedo debe poder picar
## aunque queden en la zona del joystick.
func _sobre_libre(pos: Vector2) -> bool:
	for n in get_tree().get_nodes_in_group("tactil_libre"):
		var c := n as Control
		if c and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


func _zona_propia(pos: Vector2) -> bool:
	return pos.x < _tam().x * config.zona_joystick or _boton_en(pos) != null or not _pildora_en(pos).is_empty()


func _boton_apretado(b: BotonTactil) -> bool:
	for i in _dedos:
		if _dedos[i]["papel"] == "btn" and _dedos[i]["boton"] == b:
			return true
	return false


func _apretar_boton(b: BotonTactil, si: bool) -> void:
	match b.tipo:
		BotonTactil.Tipo.ACCION:
			if InputMap.has_action(b.accion):
				_mandar_accion(b.accion, si)
		BotonTactil.Tipo.INTERACTUAR:
			if si:
				b.set_meta("tecla_mandada", _tecla_interactuar(b))
			var k: Key = b.get_meta("tecla_mandada", b.tecla)
			_mandar_tecla(k, si)
		BotonTactil.Tipo.MAPA:
			if si:
				_alternar_mapa()
		BotonTactil.Tipo.PAUSA:
			if si:
				_soltar_todo.call_deferred()
				_mandar_accion("opciones", true)
				_mandar_accion("opciones", false)


## Evento de acción (como una tecla): actualiza el estado de Input Y llega a
## los _input/_unhandled_input (combate, claxon, bajar del carro…).
func _mandar_accion(accion: String, si: bool) -> void:
	var e := InputEventAction.new()
	e.action = accion
	e.pressed = si
	e.strength = 1.0 if si else 0.0
	Input.parse_input_event(e)


## Tecla física sintética: la «E» la escuchan varios sistemas (misiones, tiendas,
## bancas, tren, carreras) cada uno con su acción en la tecla E; así les llega
## igual que del teclado, con sus mismas prioridades.
func _mandar_tecla(k: Key, si: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = si
	# El device se deja el de omisión (el del teclado; 16 en Godot 4.7): las
	# acciones que otros sistemas crean en tiempo de ejecución (misiones,
	# tiendas, tren, bancas, carreras) usan InputEventKey.new(), con ese mismo
	# device, y Godot solo empareja el mismo device (o -1 = todos, como las de
	# project.godot: por eso la F sí servía). Con DEVICE_ID_EMULATION (-1) la E
	# del cel no les llegaba: «le piqué E a una misión y no me la dio». Que no
	# es el teclado de verdad se sabe por la meta (ver _input).
	e.set_meta(META_TACTIL, true)
	Input.parse_input_event(e)


## La tecla del aviso de acción que esté ganando (AvisoAccion); si no hay, la E.
func _tecla_interactuar(b: BotonTactil) -> Key:
	var aviso := _aviso_actual()
	if not aviso.is_empty():
		var k := OS.find_keycode_from_string(str(aviso[1]))
		if k != KEY_NONE:
			return k
	return b.tecla


## [prioridad, tecla, texto, icono] del aviso CON TECLA de más prioridad (o []).
## Ojo: un aviso sin tecla puede tapar al de la tecla (p. ej. «Súbete a un
## carro para correr…» de las carreras encima de «F · Subir al carro»): el
## botón debe seguir mandando la F, no quedar vacío.
func _aviso_actual() -> Array:
	return _mejor_aviso(true)


## El aviso que se ve en el letrero (con o sin tecla).
func _aviso_arriba() -> Array:
	return _mejor_aviso(false)


func _mejor_aviso(con_tecla: bool) -> Array:
	var av := get_node_or_null("/root/AvisoAccion")
	if av == null:
		return []
	var pedidos: Variant = av.get("_pedidos")
	if not (pedidos is Dictionary):
		return []
	var mejor: Array = []
	for d in pedidos:
		var p: Array = pedidos[d]
		if con_tecla and str(p[1]).is_empty():
			continue
		if mejor.is_empty() or int(p[0]) > int(mejor[0]):
			mejor = p
	return mejor


func _alternar_mapa() -> void:
	var mm := get_tree().current_scene.get_node_or_null("Minimapa") if get_tree().current_scene else null
	if mm == null or not (mm.get("config") is Resource):
		return
	if not mm.has_meta("tam_normal"):
		mm.set("config", (mm.get("config") as Resource).duplicate())  # no tocar el .tres compartido
		mm.set_meta("tam_normal", float(mm.get("config").get("tam")))
	_mapa_grande = not _mapa_grande
	mm.get("config").set("tam", config.minimapa_tam_grande if _mapa_grande else float(mm.get_meta("tam_normal")))
	if mm.has_method("_ajustar"):
		mm.call("_ajustar")


func _pedir_pantalla_completa() -> void:
	# se reintenta en cada toque hasta que entre (el JS no hace nada si ya está)
	if not config.pantalla_completa or not OS.has_feature("web") or not PerfilCelular.activo():
		return
	JavaScriptBridge.eval("""(function () {
		var d = document.documentElement;
		if (document.fullscreenElement || !d.requestFullscreen) return;
		d.requestFullscreen({navigationUI: 'hide'}).then(function () {
			if (screen.orientation && screen.orientation.lock) screen.orientation.lock('landscape').catch(function () {});
		}).catch(function () {});
	})()""", true)


# ---------------------------------------------------------------- dibujo

func _dibujar() -> void:
	var alto := _tam().y
	var tam_letra := maxi(10, int(alto * config.letra))
	var solo_pausa := not _jugando()  # menú de pausa abierto: solo el botón ⏸
	if solo_pausa:
		for b in config.botones_siempre:
			if b.tipo == BotonTactil.Tipo.PAUSA:
				_dibujar_boton(b, alto, tam_letra)
		return
	# joystick
	var r := config.radio_joystick * alto
	var activo := _hay_papel("joy")
	_lienzo.draw_circle(_joy_centro, r, config.color_fondo)
	_lienzo.draw_arc(_joy_centro, r, 0.0, TAU, 48, config.color_activo if activo else config.color_borde, maxf(2.0, alto * 0.005), true)
	var perilla := _joy_centro + _joy_vector_dibujo() * r
	_lienzo.draw_circle(perilla, r * 0.42, config.color_activo if activo else Color(config.color_borde, 0.45))
	# botones
	for b in _botones():
		_dibujar_boton(b, alto, tam_letra)
	# píldoras de contexto
	var lp := maxi(10, int(alto * config.contexto_letra))
	for p in _pildoras:
		var rp: Rect2 = p["rect"]
		if _caja_pildora == null:
			_caja_pildora = StyleBoxFlat.new()
			_caja_pildora.anti_aliasing = true
		var caja := _caja_pildora
		caja.bg_color = Color(config.color_activo, 0.55) if _pildora_apretada(p) else config.color_fondo
		caja.border_color = Color(config.contexto_color, config.color_borde.a)
		caja.set_border_width_all(int(maxf(2.0, alto * 0.005)))
		caja.set_corner_radius_all(int(rp.size.y * 0.5))
		_lienzo.draw_style_box(caja, rp)
		_texto_centrado(str(p["texto"]), rp.get_center(), lp, Color(config.contexto_color, config.color_texto.a))


func _dibujar_boton(b: BotonTactil, alto: float, tam_letra: int) -> void:
	var c := _centro_boton(b)
	var rb := b.radio * alto
	var apretado := _boton_apretado(b)
	_lienzo.draw_circle(c, rb, Color(config.color_activo, 0.55) if apretado else config.color_fondo)
	_lienzo.draw_arc(c, rb, 0.0, TAU, 40, Color(b.color, config.color_borde.a), maxf(2.0, alto * 0.005), true)
	var texto := b.texto
	var sub := ""
	if b.tipo == BotonTactil.Tipo.INTERACTUAR:
		var aviso := _aviso_actual()
		if not aviso.is_empty():
			texto = str(aviso[1])
			if texto == AvisoAccion.tecla_de("subir_carro") and not config.texto_subir.is_empty():
				texto = config.texto_subir
			# el letrero de abajo ya dice qué hace; solo si otro aviso (sin
			# tecla) lo tapa, el texto va bajo el botón
			if aviso != _aviso_arriba():
				sub = str(aviso[2])
	var tl := tam_letra if texto.length() <= 6 else int(tam_letra * 0.8)
	if texto.length() <= 2:
		tl = int(tam_letra * 1.4)
	_texto_centrado(texto, c, tl, Color(b.color, config.color_texto.a))
	if sub != "":
		_texto_centrado(sub, c + Vector2(0, rb + tam_letra * 0.9), int(tam_letra * 0.8), config.color_texto)


func _joy_vector_dibujo() -> Vector2:
	return _joy_vector if _hay_papel("joy") else Vector2.ZERO


func _texto_centrado(texto: String, centro: Vector2, tam_letra: int, color: Color) -> void:
	var ancho := _fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_letra).x
	var asc := _fuente.get_ascent(tam_letra)
	var desc := _fuente.get_descent(tam_letra)
	var pos := centro + Vector2(-ancho * 0.5, (asc - desc) * 0.5)
	_lienzo.draw_string_outline(_fuente, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_letra, maxi(2, tam_letra / 6), Color(0, 0, 0, 0.6))
	_lienzo.draw_string(_fuente, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_letra, color)


func _dibujar_girar() -> void:
	var t := _tam()
	_aviso_girar.draw_rect(Rect2(Vector2.ZERO, t), Color(0.06, 0.05, 0.09, 0.97))
	var lado := minf(t.x, t.y)
	var c := t * Vector2(0.5, 0.42)
	# teléfono acostado con una flecha de giro
	var tel := Vector2(lado * 0.42, lado * 0.24)
	var caja := Rect2(c - tel * 0.5, tel)
	_aviso_girar.draw_rect(caja, Color(1, 0.88, 0.6), false, maxf(3.0, lado * 0.012))
	_aviso_girar.draw_circle(c + Vector2(tel.x * 0.42, 0), lado * 0.012, Color(1, 0.88, 0.6))
	_aviso_girar.draw_arc(c, tel.x * 0.75, -PI * 0.85, -PI * 0.15, 32, Color(1, 1, 1, 0.8), maxf(2.0, lado * 0.008), true)
	var punta := c + Vector2.from_angle(-PI * 0.15) * tel.x * 0.75
	_aviso_girar.draw_colored_polygon(PackedVector2Array([punta + Vector2(lado * 0.03, 0), punta + Vector2(-lado * 0.02, -lado * 0.03),
		punta + Vector2(-lado * 0.015, lado * 0.03)]), Color(1, 1, 1, 0.8))
	var l1 := int(lado * 0.075)
	var l2 := int(lado * 0.045)
	_texto_en(_aviso_girar, config.texto_girar, Vector2(t.x * 0.5, t.y * 0.68), l1, Color(1, 0.93, 0.8))
	_texto_en(_aviso_girar, config.texto_girar_2, Vector2(t.x * 0.5, t.y * 0.68 + l1 * 1.3), l2, Color(1, 1, 1, 0.7))


func _texto_en(lienzo: Control, texto: String, centro: Vector2, tam_letra: int, color: Color) -> void:
	var ancho := _fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_letra).x
	lienzo.draw_string(_fuente, centro - Vector2(ancho * 0.5, 0), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam_letra, color)
