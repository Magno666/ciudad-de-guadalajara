class_name Placas
extends Node3D
## Sistema de PLACAS: cualquier monumento, estatua, templo o parque puede traer
## una placa con su texto (solo datos verificables, con fuentes). Al acercarte a
## menos de `alcance_m` y tenerla enfrente sale «E · Leer placa» (AvisoAccion; en
## el cel el botón de acción manda la E) y se abre un panel con el texto.
##
## Datos: recursos/placas/placas.json
##   "placas":      {id: {"titulo", "subtitulo", "texto", "fuentes": [url…]}}
##   "ubicaciones": [{"placa": id, "monumento": id_monumento (opcional),
##                    "pos": [x, y, z], "normal": [x, 0, z], "soporte": "estela"|"muro"|"modelo"}]
##     con "monumento": pos/normal LOCALES del monumento (se giran y asientan con él);
##     sin "monumento": pos REAL (x, alto sobre el terreno, z) para parques, templos…
##     soporte: "estela" = estela de cantera con la placa (pos = piso al pie),
##              "muro" = solo la placa de bronce (pos = centro de la placa),
##              "modelo" = el modelo ya la trae (pos = centro de la placa).
##   Además, si un modelo de scripts/monumentos/modelos/ tiene `func placas()`
##   (id -> {"pos", "normal"} locales), esas placas se ubican solas (las estatuas
##   de la Rotonda).
## Lo pone el nodo Monumentos como hijo (no toca Mundo.tscn). Parámetros:
## recursos/placas/config_placas.tres (ConfigPlacas).

signal placa_abierta(id: String)
signal placa_cerrada(id: String)

const ACCION := "leer_placa"
const DUENO_AVISO := "placa"
const MODELOS := "res://scripts/monumentos/modelos/%s.gd"

var ciudad: Ciudad
var monumentos: Monumentos
var config: ConfigPlacas = preload("res://recursos/placas/config_placas.tres")

var textos := {}            # id -> {"titulo", "subtitulo", "texto", "fuentes"}
var ubicaciones: Array = []  # [{"id", "mon", "local", "n_local", "soporte", "listo", "pos", "n"}]
## Placa a la que alcanza el jugador ahora ("" = ninguna) y la que está abierta.
var cerca := ""
var abierta := ""

var _t := 0.0
var _faltan := 0
var _contenedor: Node3D      # en coordenadas reales (position = -origen)
var _panel: PanelPlaca
var _mat: Material


func _ready() -> void:
	add_to_group("placas")
	_cargar()
	_registrar_accion()
	_contenedor = Node3D.new()
	_contenedor.name = "Fisicas"
	add_child(_contenedor)
	if ciudad:
		_contenedor.position = -ciudad.origen
		ciudad.origen_movido.connect(func(d: Vector3) -> void: _contenedor.position -= d)
	_panel = PanelPlaca.new()
	_panel.config = config
	_panel.name = "PanelPlaca"
	_panel.cerrar_pedido.connect(cerrar)
	add_child(_panel)
	_resolver()


func _registrar_accion() -> void:
	if InputMap.has_action(ACCION):
		return
	InputMap.add_action(ACCION)
	var tecla := InputEventKey.new()
	tecla.physical_keycode = config.tecla
	InputMap.action_add_event(ACCION, tecla)
	var boton := InputEventJoypadButton.new()
	boton.button_index = config.boton_control as JoyButton
	InputMap.action_add_event(ACCION, boton)


func _cargar() -> void:
	if not FileAccess.file_exists(config.ruta_datos):
		push_warning("Placas: no hay %s" % config.ruta_datos)
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(config.ruta_datos))
	if not d is Dictionary:
		push_warning("Placas: %s ilegible" % config.ruta_datos)
		return
	textos = d.get("placas", {})
	for u: Dictionary in d.get("ubicaciones", []):
		var id := str(u.get("placa", ""))
		if not textos.has(id):
			push_warning("Placas: ubicación sin texto: %s" % id)
			continue
		_agregar(id, str(u.get("monumento", "")), _v3(u.get("pos", [0, 0, 0])), _v3(u.get("normal", [0, 0, 1])),
			str(u.get("soporte", "estela")))
	# placas que traen los propios modelos (func placas())
	var mons: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/monumentos/monumentos.json"))
	if mons is Dictionary:
		for m: Dictionary in mons.get("monumentos", []):
			var ruta := MODELOS % str(m["id"])
			if not ResourceLoader.exists(ruta):
				continue
			var s: Script = load(ruta)
			if s == null or not s.can_instantiate():
				continue
			var modelo: Object = s.new()
			if not modelo.has_method("placas"):
				continue
			var ps: Dictionary = modelo.call("placas")
			for id in ps:
				if textos.has(id):
					_agregar(str(id), str(m["id"]), ps[id]["pos"], ps[id]["normal"], "modelo")


func _agregar(id: String, mon: String, local: Vector3, n: Vector3, soporte: String) -> void:
	ubicaciones.append({"id": id, "mon": mon, "local": local, "n_local": Vector3(n.x, 0, n.z).normalized(),
		"soporte": soporte, "listo": false, "pos": Vector3.ZERO, "n": Vector3.BACK})
	_faltan += 1


static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


## Ubica (en coordenadas reales) las placas cuyo monumento/relieve ya está.
func _resolver() -> void:
	if _faltan == 0:
		return
	var nuevas := 0
	for u: Dictionary in ubicaciones:
		if u["listo"]:
			continue
		var pos: Vector3
		var n: Vector3
		if not str(u["mon"]).is_empty():
			if monumentos == null:
				continue
			var v: Variant = monumentos.xf_real(u["mon"])
			if v == null:
				continue
			var xf: Transform3D = v
			pos = xf * (u["local"] as Vector3)
			n = (xf.basis * (u["n_local"] as Vector3)).normalized()
		else:
			var l: Vector3 = u["local"]
			if not Relieve.lista(l.x, l.z, 30.0):
				continue
			pos = Vector3(l.x, Relieve.altura(l.x, l.z) + l.y, l.z)
			n = u["n_local"]
		# estela: pos es el piso al pie; la placa queda al frente, a media altura
		u["piso"] = pos
		if u["soporte"] == "estela":
			pos += Vector3(0, config.alto_estela * 0.62, 0) + n * 0.2
		u["pos"] = pos
		u["n"] = n
		u["listo"] = true
		_faltan -= 1
		nuevas += 1
	if nuevas > 0:
		_construir_fisicas()


# ---------------------------------------------------------------- placas físicas

func _construir_fisicas() -> void:
	for h in _contenedor.get_children():
		h.queue_free()
	var estelas: Array[Transform3D] = []
	var muros: Array[Transform3D] = []
	for u: Dictionary in ubicaciones:
		if not u["listo"] or u["soporte"] == "modelo":
			continue
		var n: Vector3 = u["n"]
		var b := Basis(Vector3.UP.cross(n).normalized(), Vector3.UP, n)
		if u["soporte"] == "estela":
			estelas.append(Transform3D(b, u["piso"]))
		else:
			muros.append(Transform3D(b, u["pos"]))
	if _mat == null:
		_mat = load("res://recursos/mat_monumentos.tres")
	if not estelas.is_empty():
		_multimesh("Estelas", _malla_estela(), estelas)
		var cuerpo := StaticBody3D.new()
		cuerpo.name = "ColisionEstelas"
		_contenedor.add_child(cuerpo)
		for t in estelas:
			var cs := CollisionShape3D.new()
			var caja := BoxShape3D.new()
			caja.size = Vector3(0.9, config.alto_estela, 0.4)
			cs.shape = caja
			cs.transform = t * Transform3D(Basis.IDENTITY, Vector3(0, config.alto_estela * 0.5, 0))
			cuerpo.add_child(cs)
	if not muros.is_empty():
		_multimesh("PlacasMuro", _malla_placa(), muros)


func _multimesh(nombre: String, malla: Mesh, xfs: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = malla
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nombre
	mmi.multimesh = mm
	mmi.visibility_range_end = config.visible_hasta_m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contenedor.add_child(mmi)


## Estela de cantera (pie al piso, +z = frente) con su placa de bronce.
func _malla_estela() -> Mesh:
	var k := KitMonumento.new(false)
	var h := config.alto_estela
	k.caja(Vector3(0, 0.08, 0), Vector3(1.0, 0.16, 0.5), "sillar", KitMonumento.CANTERA_GRIS, 1.0)
	k.caja(Vector3(0, h * 0.5 + 0.08, 0), Vector3(0.84, h - 0.16, 0.34), "liso", KitMonumento.CANTERA, 1.0)
	k.caja(Vector3(0, h - 0.04, 0), Vector3(0.94, 0.1, 0.42), "liso", KitMonumento.CANTERA.darkened(0.05), 1.0)
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, h * 0.62, 0.17)), func() -> void: _placa(k))
	var m := k.terminar()
	m.surface_set_material(0, _mat)
	return m


func _malla_placa() -> Mesh:
	var k := KitMonumento.new(false)
	_placa(k)
	var m := k.terminar()
	m.surface_set_material(0, _mat)
	return m


func _placa(k: KitMonumento) -> void:
	k.caja(Vector3(0, 0, 0.012), Vector3(config.ancho_placa, config.alto_placa, 0.025), "bronce", Estatua.BRONCE_CLARO, 0.5)
	k.caja(Vector3(0, 0, 0.026), Vector3(config.ancho_placa - 0.08, config.alto_placa - 0.08, 0.006), "bronce", Estatua.BRONCE, 0.5)


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = config.cada_s
	_resolver()
	var j := _jugador()
	if not abierta.is_empty():
		var u := _ubic(abierta)
		if j == null or u.is_empty() or j.carro != null or _dist(j, u) > config.cerrar_lejos_m:
			cerrar()
		return
	if j == null or j.carro != null or not j.controles_activos or not j.visible:
		_soltar()
		return
	cerca = placa_en_vista(j)
	if cerca.is_empty():
		_soltar()
	else:
		AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), config.texto_aviso, config.prioridad_aviso, config.icono)


func _soltar() -> void:
	cerca = ""
	AvisoAccion.ocultar(DUENO_AVISO)


func _jugador() -> Jugador:
	var esc := get_tree().current_scene
	return esc.get_node_or_null("Jugador") as Jugador if esc else null


func _real(j: Node3D) -> Vector3:
	return ciudad.a_real(j.global_position) if ciudad else j.global_position


func _dist(j: Node3D, u: Dictionary) -> float:
	var p := _real(j)
	var q: Vector3 = u["pos"]
	return Vector2(p.x - q.x, p.z - q.z).length()


func _ubic(id: String) -> Dictionary:
	for u: Dictionary in ubicaciones:
		if u["id"] == id and u["listo"]:
			return u
	return {}


## La placa que el jugador `j` alcanza y tiene enfrente (la más cercana), o "".
func placa_en_vista(j: Node3D) -> String:
	var p := _real(j)
	var cam := get_viewport().get_camera_3d()
	var mejor := ""
	var dmin := config.alcance_m
	for u: Dictionary in ubicaciones:
		if not u["listo"]:
			continue
		var q: Vector3 = u["pos"]
		var plano := Vector2(p.x - q.x, p.z - q.z)
		var d := plano.length()
		if d > dmin or absf(p.y + 1.0 - q.y) > config.alto_max_m:
			continue
		var n: Vector3 = u["n"]
		if d > 0.05 and Vector2(n.x, n.z).dot(plano / d) < config.frente_min:
			continue  # está detrás de la placa
		if cam:
			var cq := q - (ciudad.a_real(cam.global_position) if ciudad else cam.global_position)
			var fw := -cam.global_basis.z
			if Vector2(fw.x, fw.z).normalized().dot(Vector2(cq.x, cq.z).normalized()) < config.vista_min:
				continue
		dmin = d
		mejor = u["id"]
	return mejor


func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_echo() or not evento.is_action_pressed(ACCION):
		return
	if not abierta.is_empty():
		get_viewport().set_input_as_handled()
		cerrar()
	elif not cerca.is_empty() and AvisoAccion.gana(DUENO_AVISO):
		get_viewport().set_input_as_handled()
		abrir(cerca)


func abrir(id: String) -> void:
	if not textos.has(id):
		return
	abierta = id
	_panel.mostrar(textos[id])
	AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), config.texto_cerrar, config.prioridad_cerrar, config.icono)
	placa_abierta.emit(id)


func cerrar() -> void:
	if abierta.is_empty():
		return
	var id := abierta
	abierta = ""
	_panel.ocultar()
	_soltar()
	_t = 0.4
	placa_cerrada.emit(id)


func esta_abierta() -> bool:
	return not abierta.is_empty()


## Posición REAL de la placa (centro) para pruebas; Vector3.INF si no está.
func posicion(id: String) -> Vector3:
	var u := _ubic(id)
	return u["pos"] if not u.is_empty() else Vector3.INF


func normal(id: String) -> Vector3:
	var u := _ubic(id)
	return u["n"] if not u.is_empty() else Vector3.ZERO


func estadisticas() -> Dictionary:
	return {"placas": textos.size(), "ubicadas": ubicaciones.size() - _faltan, "pendientes": _faltan}
