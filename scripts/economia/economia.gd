class_name Economia
extends Node3D
## En qué gastar el dinero (Progreso "dinero"). Ver docs/economia.md.
## - Tiendas en las fachadas del mapa (giros de mapa/config_mapa.json → tipo):
##   agencia de autos, taller, ropa, gimnasio y fonda. Al acercarse sale
##   «E · Entrar: …» (AvisoAccion) y E abre el MenuTienda (pausa el mundo).
## - Guaridas (columna verde) y el Licenciado (soborno) en lugares fijos.
## - Lo comprado se guarda en user://garaje.cfg y user://economia.cfg (Garaje).
## Todo en coordenadas REALES; lo del mundo cuelga de un nodo con
## position = -Ciudad.origen. Los carros tuyos están en el grupo "vehiculos"
## (el nodo Vehiculos los recorre al recentrar).
## Solo se prende si el modo de juego trae "economia" (Modo.tiene).

signal compro(tipo: String, que: String, precio: int)
signal comio(energia: int)
signal stat_cambiado(nombre: String, valor: int)

const ACCION := "accion_tienda"
const DUENO_AVISO := "economia"
const CARRO := preload("res://escenas/vehiculos/Carro.tscn")
## Modelos realistas (docs/modelos_reales.md); si falta uno, el low-poly.
const RUTA_MODELO := "res://escenas/vehiculos/modelos/reales/%s.tscn"
const RUTA_MODELO_LOWPOLY := "res://escenas/vehiculos/modelos/%s.tscn"

@export var config: ConfigEconomia
@export var ciudad: Ciudad
@export var jugador: Jugador
## Busqueda (opcional): el soborno usa su API pública (estrellas, forzar_estrellas).
@export var busqueda: Node

var garaje: Garaje
var menu: MenuTienda
var locales: LocalesMapa
var cercana: Dictionary = {}                  ## tienda más cercana al alcance (o vacío)

var _tipos := {}                              ## tipo -> GiroTienda
var _giro_a_tipo := {}                        ## giro de fachada -> GiroTienda
var _por_cuadro := {}                         ## Vector2i -> Array[Dictionary]
var _cola: Array[Vector2i] = []
var _fijos: Array[Dictionary] = []            ## guaridas, sobornos, tiendas fijas
var _raiz: Node3D
var _letreros: Array[Label3D] = []
var _columnas := {}                           ## id guarida -> MeshInstance3D
var _rotulos := {}                            ## id guarida -> Label3D
var _mat_venta: StandardMaterial3D
var _mat_tuya: StandardMaterial3D
var _carros := {}                             ## id garaje -> Carro
var _reloj := 0.0
var _reloj_carros := 0.0
var _al_alcance := false
var _ui: CanvasLayer
var _aviso: Label
var _aviso_t := 0.0


func _ready() -> void:
	var modo := get_node_or_null("/root/Modo")
	if modo and not modo.tiene("economia"):
		set_process(false)
		set_process_unhandled_input(false)
		return
	if config == null or ciudad == null or jugador == null:
		push_error("Economia: falta config, ciudad o jugador")
		set_process(false)
		return
	_registrar_accion()
	garaje = Garaje.new(config.archivo_garaje, config.archivo_jugador)
	locales = LocalesMapa.new()
	for g in config.giros:
		_tipos[g.tipo] = g
		for giro in g.giros:
			_giro_a_tipo[giro] = g
	_raiz = Node3D.new()
	_raiz.name = "EnCoordenadasReales"
	add_child(_raiz)
	_raiz.position = -ciudad.origen
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _raiz.position = -ciudad.origen)
	ciudad.cuadro_cargado.connect(func(k: Vector2i, _n: Node3D) -> void: _cola.append(k))
	ciudad.cuadro_descargado.connect(func(k: Vector2i) -> void: _por_cuadro.erase(k))
	for k in ciudad.cuadros_actuales():
		_cola.append(k)
	_mat_venta = _material(config.color_guarida_venta)
	_mat_tuya = _material(config.color_guarida_tuya)
	_armar_fijos()
	_armar_letreros()
	_armar_ui()
	menu = MenuTienda.new()
	menu.name = "MenuTienda"
	menu.config = config
	add_child(menu)
	_vestir.call_deferred()
	var args := OS.get_cmdline_user_args()
	if config.aparecer_en_guarida and args.is_empty() and garaje.guarida_activa != "":
		_aparecer_en_guarida.call_deferred()
	if Array(args).any(func(a: String) -> bool: return a.begins_with("--economia-prueba=")):
		var prueba := Node.new()
		prueba.name = "PruebaEconomia"
		prueba.set_script(load("res://scripts/economia/prueba_economia.gd"))
		add_child(prueba)


func _registrar_accion() -> void:
	if InputMap.has_action(ACCION):
		return
	InputMap.add_action(ACCION)
	var tecla := InputEventKey.new()
	tecla.physical_keycode = config.tecla
	InputMap.action_add_event(ACCION, tecla)
	var boton := InputEventJoypadButton.new()
	boton.button_index = config.boton_control
	InputMap.action_add_event(ACCION, boton)


# ---------------------------------------------------------------- consulta

## Stat del gimnasio ("resistencia", "genetica_alemana"; 0–stat_max). Para el
## combate/correr: `Economia.stat("resistencia")`.
func stat(nombre: String) -> int:
	return garaje.stat(nombre) if garaje else 0


## Tiendas conocidas ahora (cuadros cargados + fijas), para pruebas/minimapa.
func tiendas() -> Array[Dictionary]:
	var lista: Array[Dictionary] = []
	for k in _por_cuadro:
		lista.append_array(_por_cuadro[k])
	lista.append_array(_fijos)
	return lista


## La tienda más cercana de un tipo a un punto real (o vacío).
func tienda_cercana(tipo: String, real: Vector2) -> Dictionary:
	var mejor := {}
	var mejor_d := INF
	for t in tiendas():
		if t["tipo"] == tipo:
			var d := real.distance_to(t["pos"])
			if d < mejor_d:
				mejor_d = d
				mejor = t
	return mejor


func carro_en_mundo(id: String) -> Carro:
	var c: Carro = _carros.get(id)
	return c if is_instance_valid(c) else null


func _foco() -> Node3D:
	return jugador.carro if jugador.carro else jugador


func _real(n: Node3D) -> Vector2:
	var p := ciudad.a_real(n.global_position)
	return Vector2(p.x, p.z)


# ---------------------------------------------------------------- índice de tiendas

func _indexar(k: Vector2i) -> void:
	var nodo: Node3D = ciudad.cuadros_actuales().get(k)
	if nodo == null:
		return
	var crudas: Array[Dictionary] = []
	if nodo.has_meta("locales"):
		crudas = LocalesMapa.de_meta(nodo.get_meta("locales"), _giro_a_tipo)
	else:
		var ruta := FuenteMapa.ruta(LocalesMapa.ruta_intermedio(k))  # web: "" mientras se baja
		if ruta.is_empty() or not FileAccess.file_exists(ruta):
			return
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
		if not d is Dictionary:
			return  # el mapa se está regenerando; se reintenta al recargar el cuadro
		crudas = locales.de_intermedio(d, _giro_a_tipo)
	var lista: Array[Dictionary] = []
	for c in crudas:
		var g: GiroTienda = _giro_a_tipo[c["giro"]]
		lista.append({"tipo": g.tipo, "nombre": g.nombre, "giro": c["giro"], "normal": c["normal"],
			"pos": (c["pos"] as Vector2) + (c["normal"] as Vector2) * config.salida_puerta, "lugar": null})
	_por_cuadro[k] = lista


func _armar_fijos() -> void:
	for l in config.lugares_fijos + config.guaridas + config.sobornos:
		var r := deg_to_rad(l.rumbo_grados)
		var normal := Vector2(sin(r), cos(r))
		var nombre := l.nombre
		if _tipos.has(l.tipo) and nombre == "":
			nombre = (_tipos[l.tipo] as GiroTienda).nombre
		_fijos.append({"tipo": l.tipo, "nombre": nombre, "giro": "", "pos": l.posicion, "normal": normal, "lugar": l})
		if l.tipo == "guarida":
			_columna_guarida(l)
		elif l.tipo == "soborno":
			_licenciado(l, normal)


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	for _i in config.cuadros_por_vuelta:
		if _cola.is_empty():
			break
		_indexar(_cola.pop_front())
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_aviso.modulate.a = clampf(_aviso_t, 0.0, 1.0)
	_reloj -= delta
	if _reloj <= 0.0:
		_reloj = config.segundos_busqueda
		_buscar_cercana()
	_reloj_carros -= delta
	if _reloj_carros <= 0.0:
		_reloj_carros = 1.0
		_mantener_carros()


func _buscar_cercana() -> void:
	var yo := _real(_foco())
	var en_carro := jugador.carro != null
	var mejor := {}
	var mejor_d := INF
	var cerca: Array = []
	var centro := Vector2i(floori(yo.x / ciudad.tamano_cuadro()), floori(yo.y / ciudad.tamano_cuadro()))
	var candidatas: Array[Dictionary] = _fijos.duplicate()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			candidatas.append_array(_por_cuadro.get(centro + Vector2i(dx, dz), []))
	for t in candidatas:
		var d := yo.distance_to(t["pos"])
		if d < config.radio_letreros and _tipos.has(t["tipo"]):  # guaridas/Licenciado traen lo suyo
			cerca.append([d, t])
		if d < mejor_d:
			mejor_d = d
			mejor = t
	_pintar_letreros(cerca)
	var radio := config.radio_carro if en_carro else config.radio_pie
	if mejor.is_empty() or mejor_d > radio:
		cercana = {}
		_al_alcance = false
		AvisoAccion.ocultar(DUENO_AVISO)
		return
	cercana = mejor
	_al_alcance = _se_puede(mejor, en_carro)
	if _al_alcance:
		AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), _texto_entrar(mejor), 2, icono_de(mejor["tipo"]))
	else:
		var g: GiroTienda = _tipos.get(mejor["tipo"])
		var no := g.texto_no_se_puede if g and g.texto_no_se_puede != "" else ("Bájate del carro" if en_carro else "Llega en carro")
		AvisoAccion.mostrar(DUENO_AVISO, "", "%s: %s" % [mejor["nombre"], no], 2, icono_de(mejor["tipo"]))


## Ícono de recursos/ui/iconos/ para un tipo de lugar (aviso y minimapa).
static func icono_de(tipo: String) -> String:
	return "licenciado" if tipo == "soborno" else tipo


## Lugares (tiendas, guaridas, Licenciado) a menos de `radio` m de un punto
## real (x, z): [{tipo, nombre, pos: Vector2}, …]. Para el minimapa.
func lugares_cerca(real: Vector2, radio: float) -> Array[Dictionary]:
	var lista: Array[Dictionary] = []
	var tam := ciudad.tamano_cuadro()
	var centro := Vector2i(floori(real.x / tam), floori(real.y / tam))
	var alcance := ceili(radio / tam)
	var candidatas: Array = _fijos.duplicate()
	for dx in range(-alcance, alcance + 1):
		for dz in range(-alcance, alcance + 1):
			candidatas.append_array(_por_cuadro.get(centro + Vector2i(dx, dz), []))
	for t: Dictionary in candidatas:
		if (t["pos"] as Vector2).distance_to(real) < radio:
			lista.append(t)
	return lista


func _se_puede(t: Dictionary, en_carro: bool) -> bool:
	var g: GiroTienda = _tipos.get(t["tipo"])
	if g == null:
		return true  # guarida / soborno: a pie o en carro
	return g.en_carro if en_carro else g.a_pie


func _texto_entrar(t: Dictionary) -> String:
	match t["tipo"]:
		"guarida":
			var l: LugarEconomia = t["lugar"]
			return ("Entrar: Tu guarida (%s)" if garaje.tiene_guarida(l.id) else "Casa en venta: %s") % l.colonia
		"soborno":
			return "Hablar con el %s" % t["nombre"]
	return "Entrar: %s" % t["nombre"]


func _unhandled_input(evento: InputEvent) -> void:
	if menu == null or menu.esta_abierta():
		return
	if evento.is_action_pressed(ACCION) and _al_alcance and not cercana.is_empty():
		get_viewport().set_input_as_handled()
		abrir(cercana)


# ---------------------------------------------------------------- menús

## Abre el menú de una tienda (también desde las pruebas).
func abrir(t: Dictionary) -> void:
	AvisoAccion.ocultar(DUENO_AVISO)
	match t["tipo"]:
		"agencia": _menu_agencia(t)
		"taller": _menu_taller(t)
		"ropa": _menu_ropa(t)
		"gimnasio": _menu_gimnasio(t)
		"fonda": _menu_fonda(t)
		"guarida": _menu_guarida(t)
		"soborno": _menu_soborno(t)


func _cobrar(precio: int, motivo: String) -> bool:
	var falta := precio - Progreso.valor("dinero")
	if falta > 0:
		menu.mensaje("No te alcanza: te faltan $%d. Ve a hacer misiones o carreras." % falta, false)
		return false
	if precio > 0:
		Progreso.sumar("dinero", -precio, motivo)
	return true


func _menu_agencia(t: Dictionary) -> void:
	var ops: Array[Dictionary] = []
	for m in config.carros_venta:
		var base := Carro.config_para(m)
		var modelo := m
		ops.append({"texto": str(config.nombres_carros.get(m, m)), "precio": int(config.precios_carros.get(m, 0)),
			"detalle": "Velocidad máxima %d km/h · arranque %.1f m/s². Elige color y es tuyo." % [base.velocidad_max_kmh, base.aceleracion],
			"accion": func() -> void: _menu_agencia_color(t, modelo)})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir(t["nombre"], ops, Callable(), "Carros sin placas raras, papeles en regla (casi).")


func _menu_agencia_color(t: Dictionary, modelo: String) -> void:
	var ops: Array[Dictionary] = []
	var precio := int(config.precios_carros.get(modelo, 0))
	for i in config.colores_pintura.size():
		var color := config.colores_pintura[i]
		ops.append({"texto": config.nombres_pintura[i] if i < config.nombres_pintura.size() else "Color %d" % (i + 1),
			"color": color, "precio": precio, "accion": func() -> void: _comprar_carro(t, modelo, color)})
	menu.abrir("%s · %s" % [t["nombre"], config.nombres_carros.get(modelo, modelo)], ops,
		func() -> void: _menu_agencia(t), "¿De qué color lo quieres?")


func _comprar_carro(t: Dictionary, modelo: String, color: Color) -> void:
	var precio := int(config.precios_carros.get(modelo, 0))
	var nombre := str(config.nombres_carros.get(modelo, modelo))
	if not _cobrar(precio, "Compraste un %s" % nombre):
		return
	var car := garaje.nuevo_carro(modelo, color)
	var n: Vector2 = t["normal"]
	car["casa"] = Vector4(t["pos"].x, t["pos"].y, n.x, n.y)
	garaje.guardar()
	_sacar_carro(car, _lugar_estacionar(t["pos"], n, 0))
	compro.emit("agencia", modelo, precio)
	menu.mensaje("¡%s es tuyo! Te espera afuera, en la calle." % nombre)
	_avisar("Nuevo carro: %s" % nombre)
	_menu_agencia(t)


func _menu_taller(t: Dictionary) -> void:
	var c := jugador.carro
	if c == null:
		menu.abrir(t["nombre"], [{"texto": "Salir", "accion": menu.cerrar}], Callable(), "Aquí se trabaja con carro. Tráetelo.")
		return
	var niveles := _niveles(c)
	var tuyo := c.has_meta("garaje_id")
	var ops: Array[Dictionary] = []
	ops.append({"texto": "Pintura", "color": c.pintura, "precio": config.precio_pintura,
		"detalle": "Cambia el color del carro.", "accion": func() -> void: _menu_pintura(t)})
	for par in [["motor", "Motor", config.precios_motor, "Más arranque y velocidad máxima."],
			["frenos", "Frenos", config.precios_frenos, "Frena en menos metros."],
			["suspension", "Suspensión", config.precios_suspension, "Más agarre en las curvas."]]:
		var que: String = par[0]
		var n := int(niveles[que])
		var precios: PackedInt32Array = par[2]
		var maximo := n + 1 >= precios.size()
		ops.append({"texto": "%s: %s → %s" % [par[1], config.nombres_nivel[n], "al tope" if maximo else config.nombres_nivel[n + 1]],
			"precio": -1 if maximo else precios[n + 1], "habilitado": not maximo, "detalle": par[3],
			"accion": func() -> void: _mejorar(t, c, que, precios[n + 1])})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir(t["nombre"], ops, Callable(),
		"Es tuyo: lo que le hagamos se queda guardado." if tuyo else "Este carro no es tuyo: lo que le hagas se pierde al dejarlo.")


func _menu_pintura(t: Dictionary) -> void:
	var ops: Array[Dictionary] = []
	for i in config.colores_pintura.size():
		var color := config.colores_pintura[i]
		ops.append({"texto": config.nombres_pintura[i] if i < config.nombres_pintura.size() else "Color %d" % (i + 1),
			"color": color, "precio": config.precio_pintura, "accion": func() -> void: _pintar_carro(t, color)})
	menu.abrir(t["nombre"] + " · Pintura", ops, func() -> void: _menu_taller(t))


func _pintar_carro(t: Dictionary, color: Color) -> void:
	var c := jugador.carro
	if c == null or not _cobrar(config.precio_pintura, "Pintura nueva"):
		return
	c.pintura = color
	c.call("_pintar")  # Carro no tiene API pública para repintar; _pintar() lee `pintura`
	if c.has_meta("garaje_id"):
		var car := garaje.carro(c.get_meta("garaje_id"))
		if not car.is_empty():
			car["color"] = color
			garaje.guardar()
	compro.emit("taller", "pintura", config.precio_pintura)
	_menu_taller(t)
	menu.mensaje("¡Quedó como nuevo!")


## Niveles de mejora de un carro (los del garaje si es tuyo; si no, los que le hayas puesto).
func _niveles(c: Carro) -> Dictionary:
	if c.has_meta("garaje_id"):
		var car := garaje.carro(c.get_meta("garaje_id"))
		if not car.is_empty():
			return car
	return c.get_meta("niveles", {"motor": 0, "frenos": 0, "suspension": 0})


func _mejorar(t: Dictionary, c: Carro, que: String, precio: int) -> void:
	if not _cobrar(precio, "Mejora de %s" % que):
		return
	var niveles := _niveles(c)
	niveles[que] = int(niveles[que]) + 1
	if c.has_meta("garaje_id"):
		garaje.guardar()
	else:
		c.set_meta("niveles", niveles)
	aplicar_mejoras(c, niveles)
	compro.emit("taller", que, precio)
	_menu_taller(t)
	menu.mensaje("Listo: %s nivel «%s»." % [que, config.nombres_nivel[int(niveles[que])]])


## Copia del ConfigCarro base con las mejoras. Nunca toca los .tres de recursos/vehiculos.
func config_con_mejoras(base: ConfigCarro, niveles: Dictionary) -> ConfigCarro:
	var cfg: ConfigCarro = base.duplicate()
	var m := clampi(int(niveles.get("motor", 0)), 0, config.motor_aceleracion.size() - 1)
	var f := clampi(int(niveles.get("frenos", 0)), 0, config.frenos_mult.size() - 1)
	var s := clampi(int(niveles.get("suspension", 0)), 0, config.suspension_agarre.size() - 1)
	cfg.aceleracion = base.aceleracion * config.motor_aceleracion[m]
	cfg.velocidad_max_kmh = base.velocidad_max_kmh * config.motor_velocidad[m]
	cfg.freno = base.freno * config.frenos_mult[f]
	cfg.agarre = base.agarre * config.suspension_agarre[s]
	cfg.suspension_dureza = base.suspension_dureza * config.suspension_dureza[s]
	return cfg


## Aplica las mejoras a un carro ya armado: su config pasa a ser una copia
## (carro.gd lee motor/frenos/agarre trasero de `config` cada cuadro) y a las
## VehicleWheel3D se les pone la dureza y el agarre nuevos (se fijan al armarlas).
func aplicar_mejoras(c: Carro, niveles: Dictionary) -> void:
	if not c.has_meta("config_base"):
		c.set_meta("config_base", c.config)
	c.config = config_con_mejoras(c.get_meta("config_base"), niveles)
	for w in c.get_children():
		if w is VehicleWheel3D:
			(w as VehicleWheel3D).suspension_stiffness = c.config.suspension_dureza
			(w as VehicleWheel3D).wheel_friction_slip = c.config.agarre


func _menu_ropa(t: Dictionary) -> void:
	var cuerpo := _cuerpo()
	var ops: Array[Dictionary] = []
	for i in config.piezas_ropa.size():
		var pieza := config.piezas_ropa[i]
		var actual: Color = garaje.ropa.get(pieza, cuerpo.get(pieza) if cuerpo else Color.WHITE)
		ops.append({"texto": config.nombres_piezas[i], "color": actual, "detalle": "Cambiar el color de: %s." % config.nombres_piezas[i],
			"accion": func() -> void: _menu_ropa_color(t, i)})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir(t["nombre"], ops, Callable(), "Para que te vean llegar con estilo.")


func _menu_ropa_color(t: Dictionary, i: int) -> void:
	var pieza := config.piezas_ropa[i]
	var ops: Array[Dictionary] = []
	for k in config.colores_ropa.size():
		var color := config.colores_ropa[k]
		ops.append({"texto": config.nombres_colores_ropa[k] if k < config.nombres_colores_ropa.size() else "Color %d" % (k + 1),
			"color": color, "precio": config.precio_ropa, "accion": func() -> void: _comprar_ropa(t, pieza, color)})
	menu.abrir("%s · %s" % [t["nombre"], config.nombres_piezas[i]], ops, func() -> void: _menu_ropa(t))


func _comprar_ropa(t: Dictionary, pieza: String, color: Color) -> void:
	if not _cobrar(config.precio_ropa, "Ropa nueva"):
		return
	garaje.ropa[pieza] = color
	garaje.guardar()
	_vestir()
	compro.emit("ropa", pieza, config.precio_ropa)
	_menu_ropa(t)
	menu.mensaje("¡Te queda pintado!")


func _cuerpo() -> Node:
	return jugador.get_node_or_null("Modelo/Cuerpo")


func _vestir() -> void:
	var cuerpo := _cuerpo()
	if cuerpo and cuerpo.has_method("vestir") and not garaje.ropa.is_empty():
		cuerpo.vestir(garaje.ropa)


func _menu_gimnasio(t: Dictionary) -> void:
	var ops: Array[Dictionary] = []
	for i in config.stats.size():
		var s := config.stats[i]
		var v := garaje.stat(s)
		var tope := v >= config.stat_max
		ops.append({"texto": "Sesión de %s (%d/%d)" % [config.nombres_stats[i], v, config.stat_max],
			"precio": -1 if tope else config.precio_sesion, "habilitado": not tope,
			"detalle": config.descripcion_stats[i] if i < config.descripcion_stats.size() else "",
			"accion": func() -> void: _entrenar(t, i)})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir(t["nombre"], ops, Callable(), "Sin dolor no hay genética.")


func _entrenar(t: Dictionary, i: int) -> void:
	if not _cobrar(config.precio_sesion, "Sesión de gimnasio"):
		return
	var s := config.stats[i]
	var v := mini(garaje.stat(s) + config.subida_por_sesion, config.stat_max)
	garaje.stats[s] = v
	garaje.guardar()
	stat_cambiado.emit(s, v)
	compro.emit("gimnasio", s, config.precio_sesion)
	_menu_gimnasio(t)
	menu.mensaje("+%d %s" % [config.subida_por_sesion, config.nombres_stats[i]])
	_avisar("+%d %s" % [config.subida_por_sesion, config.nombres_stats[i]])


func _menu_fonda(t: Dictionary) -> void:
	var ops: Array[Dictionary] = []
	for i in config.platillos.size():
		ops.append({"texto": config.platillos[i], "precio": config.precios_platillos[i],
			"detalle": "+%d de energía." % config.energia_platillos[i], "accion": func() -> void: _comer(t, i)})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir(t["nombre"], ops, Callable(), "¿Qué le damos, joven?")


func _comer(t: Dictionary, i: int) -> void:
	if not _cobrar(config.precios_platillos[i], config.platillos[i]):
		return
	var e := config.energia_platillos[i]
	garaje.energia = e
	garaje.guardar()
	comio.emit(e)
	# Hook para el combate (rama combate): si existe el autoload Salud, cura.
	var salud := get_node_or_null("/root/Salud")
	if salud and salud.has_method("curar"):
		salud.curar(e)
	compro.emit("fonda", config.platillos[i], config.precios_platillos[i])
	menu.mensaje("¡Provecho! +%d Energía" % e)
	_avisar("+%d Energía" % e)


func _menu_guarida(t: Dictionary) -> void:
	var l: LugarEconomia = t["lugar"]
	var ops: Array[Dictionary] = []
	if not garaje.tiene_guarida(l.id):
		ops.append({"texto": "Comprar la casa", "precio": l.precio,
			"detalle": "Casa en %s. Será tu punto de aparición y estacionamiento de tus carros." % l.colonia,
			"accion": func() -> void: _comprar_guarida(t)})
		ops.append({"texto": "Salir", "accion": menu.cerrar})
		menu.abrir("%s · %s" % [l.nombre, l.colonia], ops, Callable(), "Se vende. Trato directo, sin aval.")
		return
	var activa := garaje.guarida_activa == l.id
	ops.append({"texto": "Aparecer y estacionar aquí" if not activa else "Ya es tu guarida principal", "habilitado": not activa,
		"detalle": "Al abrir el juego apareces aquí y tus carros te esperan afuera.",
		"accion": _hacer_principal.bind(t)})
	ops.append({"texto": "Guardar partida", "detalle": "Guarda tu garaje, tu ropa y tu progreso.",
		"accion": _guardar_partida})
	for car in garaje.carros:
		ops.append({"texto": "Sacar: %s" % config.nombres_carros.get(car["modelo"], car["modelo"]), "color": car["color"],
			"detalle": "Motor %s · frenos %s · suspensión %s." % [config.nombres_nivel[int(car["motor"])],
				config.nombres_nivel[int(car["frenos"])], config.nombres_nivel[int(car["suspension"])]],
			"accion": _sacar_en_guarida.bind(t, str(car["id"]))})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir("Tu guarida · %s" % l.colonia, ops)


func _hacer_principal(t: Dictionary) -> void:
	var l: LugarEconomia = t["lugar"]
	garaje.guarida_activa = l.id
	garaje.guardar()
	_pintar_guaridas()
	_menu_guarida(t)
	menu.mensaje("Ahora vives en %s." % l.colonia)


func _guardar_partida() -> void:
	garaje.guardar()
	menu.mensaje("Partida guardada.")


func _sacar_en_guarida(t: Dictionary, id: String) -> void:
	_sacar_carro(garaje.carro(id), _lugar_estacionar(t["pos"], t["normal"], 0))
	menu.mensaje("Tu carro está afuera.")


func _comprar_guarida(t: Dictionary) -> void:
	var l: LugarEconomia = t["lugar"]
	if not _cobrar(l.precio, "Casa en %s" % l.colonia):
		return
	garaje.guaridas.append(l.id)
	if garaje.guarida_activa == "":
		garaje.guarida_activa = l.id
	garaje.guardar()
	_pintar_guaridas()
	compro.emit("guarida", l.id, l.precio)
	_avisar("¡Casa propia en %s!" % l.colonia)
	_menu_guarida(t)
	menu.mensaje("¡Es tuya! Ya tienes dónde estacionar.")


func _menu_soborno(t: Dictionary) -> void:
	var n := int(busqueda.get("estrellas")) if busqueda else 0
	var ops: Array[Dictionary] = []
	if n <= 0:
		ops.append({"texto": "Salir", "accion": menu.cerrar})
		menu.abrir(t["nombre"], ops, Callable(), "«No traes broncas, joven. Aquí no ha pasado nada… todavía.»")
		return
	var una := config.precio_por_estrella * n
	var todas := int(config.factor_todas * una * n)
	ops.append({"texto": "Que te bajen una estrella", "precio": una, "detalle": "«Unos papelitos y se calma la cosa.»",
		"accion": func() -> void: _sobornar(t, n - 1, una)})
	if n > 1:
		ops.append({"texto": "Que se olviden de ti", "precio": todas, "detalle": "«Aquí nunca estuviste.»",
			"accion": func() -> void: _sobornar(t, 0, todas)})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	menu.abrir(t["nombre"], ops, Callable(), "«Traes %d estrella%s. Todo se puede arreglar…»" % [n, "" if n == 1 else "s"])


func _sobornar(t: Dictionary, quedan: int, precio: int) -> void:
	if busqueda == null or not _cobrar(precio, "Mordida al Licenciado"):
		return
	busqueda.forzar_estrellas(quedan)
	compro.emit("soborno", str(quedan), precio)
	_avisar("Te bajaron las estrellas" if quedan > 0 else "Ya no te buscan")
	_menu_soborno(t)
	menu.mensaje("«Un placer hacer negocios.»")


# ---------------------------------------------------------------- carros tuyos

## Punto (real) y hacia dónde: en la calle frente a `pos`, el lugar `i` de la fila.
func _lugar_estacionar(pos: Vector2, normal: Vector2, i: int) -> Array:
	var a_lo_largo := Vector2(normal.y, -normal.x)
	var p := pos + normal * config.distancia_calle + a_lo_largo * (config.separacion_estacionados * i)
	return [p, a_lo_largo]


## Pone en la calle un carro del garaje (si ya estaba afuera y nadie lo maneja, lo mueve).
func _sacar_carro(car: Dictionary, lugar: Array) -> Carro:
	if car.is_empty():
		return null
	var id: String = car["id"]
	var viejo := carro_en_mundo(id)
	if viejo:
		if viejo.conductor != null:
			return viejo
		viejo.queue_free()
	var c: Carro = CARRO.instantiate()
	var ruta := RUTA_MODELO % car["modelo"]
	if not ResourceLoader.exists(ruta):
		ruta = RUTA_MODELO_LOWPOLY % car["modelo"]
	c.modelo = load(ruta) if ResourceLoader.exists(ruta) else null
	c.pintura = car["color"]
	var base := Carro.config_para(car["modelo"])
	c.config = config_con_mejoras(base, car)
	c.set_meta("config_base", base)
	c.set_meta("garaje_id", id)
	c.name = "CarroTuyo_" + id
	var p: Vector2 = lugar[0]
	var adelante: Vector2 = lugar[1]
	var pos := ciudad.a_escena(Vector3(p.x, Relieve.altura(p.x, p.y) + 0.6, p.y))
	c.transform = Transform3D(Basis.looking_at(Vector3(adelante.x, 0, adelante.y), Vector3.UP), pos)
	add_child(c)
	_carros[id] = c
	return c


## Cada segundo: tus carros salen en su casa (guarida activa o la agencia donde
## los compraste) cuando andas cerca, y los que dejaste muy lejos regresan.
func _mantener_carros() -> void:
	var yo := _real(_foco())
	for id in _carros.keys():
		var c := carro_en_mundo(id)
		if c == null:
			_carros.erase(id)
		elif c.conductor == null and yo.distance_to(_real(c)) > config.radio_guardar_carros:
			c.queue_free()
			_carros.erase(id)
	var guarida := _guarida_activa()
	var filas := {}
	for car in garaje.carros:
		var casa := _casa_de(car, guarida)
		if casa.is_empty():
			continue
		var clave := str(casa[0])
		var i := int(filas.get(clave, 0))
		filas[clave] = i + 1
		if _carros.has(car["id"]) or yo.distance_to(casa[0]) > config.radio_sacar_carros:
			continue
		_sacar_carro(car, _lugar_estacionar(casa[0], casa[1], i))


func _casa_de(car: Dictionary, guarida: Dictionary) -> Array:
	if not guarida.is_empty():
		return [guarida["pos"], guarida["normal"]]
	if car.has("casa"):
		var v: Vector4 = car["casa"]
		return [Vector2(v.x, v.y), Vector2(v.z, v.w)]
	return []


## Pública: la guarida activa (vacío si no hay). La usa Combate para reaparecer.
func guarida_activa() -> Dictionary:
	return _guarida_activa()


func _guarida_activa() -> Dictionary:
	for f in _fijos:
		if f["tipo"] == "guarida" and (f["lugar"] as LugarEconomia).id == garaje.guarida_activa:
			return f
	return {}


func _aparecer_en_guarida() -> void:
	var g := _guarida_activa()
	if g.is_empty():
		return
	var p: Vector2 = g["pos"]
	jugador.global_position = ciudad.a_escena(Vector3(p.x, 0.5, p.y))
	ciudad.cargar_ya(jugador.global_position)
	# que no quede dentro de la casa (ni antes de que llegue su cuadro en la web)
	var segura := get_parent().get_node_or_null("AparicionSegura") if get_parent() else null
	if segura and segura.has_method("colocar"):
		await segura.colocar(jugador.global_position, "guarida")


# ---------------------------------------------------------------- visual

func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _columna_guarida(l: LugarEconomia) -> void:
	var col := MeshInstance3D.new()
	var malla := CylinderMesh.new()
	malla.top_radius = config.radio_columna
	malla.bottom_radius = config.radio_columna
	malla.height = config.alto_columna
	malla.radial_segments = 12
	malla.rings = 1
	malla.cap_top = false
	malla.cap_bottom = false
	col.mesh = malla
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col.position = Vector3(l.posicion.x, Relieve.altura(l.posicion.x, l.posicion.y) + config.alto_columna * 0.5, l.posicion.y)
	col.visibility_range_end = 900.0
	_raiz.add_child(col)
	_columnas[l.id] = col
	var rotulo := Label3D.new()
	rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rotulo.font_size = 56
	rotulo.outline_size = 14
	rotulo.pixel_size = 0.012
	rotulo.position = Vector3(l.posicion.x, Relieve.altura(l.posicion.x, l.posicion.y) + 3.2, l.posicion.y)
	rotulo.visibility_range_end = 120.0
	_raiz.add_child(rotulo)
	_rotulos[l.id] = rotulo
	_pintar_guaridas()


func _pintar_guaridas() -> void:
	for l in config.guaridas:
		if not _columnas.has(l.id):
			continue
		var tuya := garaje.tiene_guarida(l.id)
		(_columnas[l.id] as MeshInstance3D).material_override = _mat_tuya if tuya else _mat_venta
		var r: Label3D = _rotulos[l.id]
		if tuya:
			r.text = "TU GUARIDA%s\n%s" % [" ★" if garaje.guarida_activa == l.id else "", l.colonia]
			r.modulate = Color(0.5, 1.0, 0.6)
		else:
			r.text = "SE VENDE · $%d\n%s" % [l.precio, l.colonia]
			r.modulate = Color(0.85, 1.0, 0.85)


## El «Licenciado»: un señor de traje con letrero, parado en la banqueta.
func _licenciado(l: LugarEconomia, normal: Vector2) -> void:
	var nodo := Node3D.new()
	nodo.name = "Licenciado_" + l.id
	nodo.position = Vector3(l.posicion.x, Relieve.altura(l.posicion.x, l.posicion.y) + 0.26, l.posicion.y)
	nodo.rotation.y = atan2(normal.x, normal.y)
	_raiz.add_child(nodo)
	var traje := StandardMaterial3D.new()
	traje.albedo_color = config.color_licenciado
	var piel := StandardMaterial3D.new()
	piel.albedo_color = Color("b98569")
	var cuerpo := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.45
	cuerpo.mesh = cap
	cuerpo.material_override = traje
	cuerpo.position.y = 0.75
	nodo.add_child(cuerpo)
	var cabeza := MeshInstance3D.new()
	var esf := SphereMesh.new()
	esf.radius = 0.15
	esf.height = 0.3
	cabeza.mesh = esf
	cabeza.material_override = piel
	cabeza.position.y = 1.62
	nodo.add_child(cabeza)
	var corbata := MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(0.08, 0.4, 0.04)
	corbata.mesh = caja
	var rojo := StandardMaterial3D.new()
	rojo.albedo_color = Color(0.7, 0.1, 0.12)
	corbata.material_override = rojo
	corbata.position = Vector3(0, 1.2, 0.29)
	nodo.add_child(corbata)
	var letrero := Label3D.new()
	letrero.text = l.nombre
	letrero.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	letrero.font_size = 48
	letrero.outline_size = 12
	letrero.pixel_size = 0.01
	letrero.modulate = Color(0.85, 0.75, 1.0)
	letrero.position.y = 2.2
	letrero.visibility_range_end = 80.0
	nodo.add_child(letrero)


func _armar_letreros() -> void:
	for i in config.max_letreros:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 52
		l.outline_size = 14
		l.pixel_size = config.tamano_letrero
		l.visibility_range_end = config.radio_letreros
		l.visible = false
		_raiz.add_child(l)
		_letreros.append(l)


func _pintar_letreros(cerca: Array) -> void:
	cerca.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _letreros.size():
		var l := _letreros[i]
		if i >= cerca.size():
			l.visible = false
			continue
		var t: Dictionary = cerca[i][1]
		var p: Vector2 = t["pos"] - (t["normal"] as Vector2) * config.salida_puerta * 0.6
		l.position = Vector3(p.x, Relieve.altura(p.x, p.y) + config.altura_letrero, p.y)
		l.text = str(t["nombre"]).to_upper()
		var g: GiroTienda = _tipos.get(t["tipo"])
		l.modulate = g.color if g else Color.WHITE
		l.visible = true


func _armar_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)
	_aviso = Label.new()
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.45))
	_aviso.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_aviso.add_theme_constant_override("outline_size", 8)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_ui.add_child(_aviso)
	_aviso.visible = false


## Aviso grande y breve al centro-abajo («+25 Energía», «Nuevo carro…»).
func _avisar(texto: String) -> void:
	var tam := get_viewport().get_visible_rect().size
	_aviso.text = texto
	_aviso.add_theme_font_size_override("font_size", maxi(18, int(tam.y * 0.05)))
	_aviso.reset_size()
	_aviso.position = Vector2((tam.x - _aviso.size.x) * 0.5, tam.y * 0.62)
	_aviso.visible = true
	_aviso.modulate.a = 1.0
	_aviso_t = config.segundos_aviso
