class_name Interacciones
extends Node
## Interacciones a pie con el mobiliario (nodo "Interacciones" de Mundo.tscn):
##  - SENTARSE en las bancas de la calle y de las plazas (las MultiMesh
##    Mob_banca de los cuadros, el modelo de Poly Haven de PropsCercanos):
##    cerca sale «E · Sentarte»; el jugador se acomoda frente al asiento y se
##    sienta con Sitting_Enter / Sitting_Idle_Loop de la UAL de Quaternius
##    (recursos/interacciones/anim_sentado.res); se para con E o al moverse.
##    También en las orillas de las jardineras-banca de las plazas y demás
##    asientos de los monumentos (Monumentos.asientos_cerca).
##  - Capa PEATONAL: le prende al jugador la capa de las escalinatas/rampas de
##    los monumentos (ver hornear_monumentos.gd), que los carros no tienen.
## Solo usa la API pública del jugador (controles_activos, nodos Modelo,
## PivoteCamara y el Personaje "Cuerpo"); no toca jugador.gd ni personaje.gd:
## mientras está sentado apaga el AnimationTree del cuerpo y pone su propio
## AnimationPlayer encima del mismo esqueleto.
## Parámetros en recursos/interacciones/config_interacciones.tres.

signal sentado(banca: Transform3D)
signal parado

const ACCION := "interactuar_banca"
const DUENO_AVISO := "banca"

enum Estado { DE_PIE, SENTANDOSE, SENTADO, PARANDOSE }

@export var ciudad: Ciudad
@export var jugador: Jugador
@export var config: ConfigInteracciones

var estado := Estado.DE_PIE
## Banca donde está sentado o la más cercana a la que alcanza ({} = ninguna):
## {"xf": Transform3D global de la banca, "asiento": Vector3, "frente": Vector3}
var banca_cerca := {}
var _bancas := {}          # Vector2i -> MultiMeshInstance3D
var _t := 0.0
var _anim: AnimationPlayer
var _pie := Vector3.ZERO   # dónde quedan los pies sentado (fijo mientras está sentado)
var _controles_antes := true
var _camara_y := 1.6
var _tw_cam: Tween
var _tw_pos: Tween
var _fin_anim := 0.0       # s que faltan de la animación de sentarse / pararse


func _ready() -> void:
	if ciudad == null or jugador == null or config == null:
		set_process(false)
		set_physics_process(false)
		return
	add_to_group("interacciones")
	_registrar_accion()
	jugador.set_collision_mask_value(config.capa_peatonal, true)
	_camara_y = jugador.config.altura_camara
	ciudad.cuadro_cargado.connect(_al_cargar)
	ciudad.cuadro_descargado.connect(func(k: Vector2i) -> void: _bancas.erase(k))
	ciudad.origen_movido.connect(func(d: Vector3) -> void: _pie -= d)  # docs/interfaz_mapa.md
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		_al_cargar(k, actuales[k])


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


func _al_cargar(k: Vector2i, nodo: Node3D) -> void:
	var mmi := nodo.get_node_or_null(config.nodo_bancas) as MultiMeshInstance3D
	if mmi:
		_bancas[k] = mmi
	else:
		_bancas.erase(k)


# ---------------------------------------------------------------- consulta

## La banca libre más cercana a `p` (global) dentro del alcance, o {}.
func banca_en(p: Vector3, alcance := -1.0) -> Dictionary:
	if alcance < 0.0:
		alcance = config.alcance_m
	var mejor := {}
	var mejor_d := alcance
	var margen := alcance + config.asiento_medio_largo + 0.5
	for k: Vector2i in _bancas:
		var mmi: MultiMeshInstance3D = _bancas[k]
		if not is_instance_valid(mmi) or mmi.multimesh == null:
			continue
		var xf_c := mmi.global_transform
		var caja := xf_c * mmi.multimesh.get_aabb()
		var c := Vector2(clampf(p.x, caja.position.x, caja.end.x), clampf(p.z, caja.position.z, caja.end.z))
		if c.distance_to(Vector2(p.x, p.z)) > margen:
			continue
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var xf := xf_c * mm.get_instance_transform(i)
			if absf(xf.basis.determinant()) < 1e-6:
				continue  # escondida (tumbada o en la calle: MobiliarioArroyo)
			if Vector2(xf.origin.x - p.x, xf.origin.z - p.z).length() > margen:
				continue
			var s := asiento_de(xf, p)
			var d := Vector2(s["asiento"].x - p.x, s["asiento"].z - p.z).length()
			if d < mejor_d:
				mejor_d = d
				mejor = s
	# orillas de jardineras y demás asientos de los monumentos (KitMonumento.asiento_*)
	var mon := get_tree().get_first_node_in_group("monumentos") as Monumentos
	if mon:
		for a: Dictionary in mon.asientos_cerca(p, alcance):
			var s := asiento_monumento(a, p)
			if s.is_empty():
				continue
			var d := Vector2(s["asiento"].x - p.x, s["asiento"].z - p.z).length()
			if d < mejor_d:
				mejor_d = d
				mejor = s
	return mejor


## Asiento de un monumento (de Monumentos.asientos_cerca, coordenadas de escena)
## más cercano a `p`, con el mismo formato que asiento_de(): en un "aro" (orilla
## de una jardinera redonda) se sienta en el punto de la orilla que da hacia p,
## mirando hacia afuera; en uno "recto", en el punto del tramo más cercano.
func asiento_monumento(a: Dictionary, p: Vector3) -> Dictionary:
	var piso: Vector3
	var frente: Vector3
	if a["tipo"] == "aro":
		var c: Vector3 = a["c"]
		var dir := Vector3(p.x - c.x, 0.0, p.z - c.z)
		if dir.length() < 0.05:
			return {}
		frente = dir.normalized()
		piso = c + frente * float(a["r"])
	else:
		var a0: Vector3 = a["a"]
		var b0: Vector3 = a["b"]
		piso = Geometry3D.get_closest_point_to_segment(Vector3(p.x, a0.y, p.z), a0, b0)
		var t := clampf((piso - a0).length() / maxf((b0 - a0).length(), 0.01), 0.0, 1.0)
		piso.y = lerpf(a0.y, b0.y, t)
		frente = Vector3((a["frente"] as Vector3).x, 0.0, (a["frente"] as Vector3).z).normalized()
	var b := Basis(Vector3.UP.cross(frente).normalized(), Vector3.UP, frente)
	return {"xf": Transform3D(b, piso), "asiento": piso + Vector3.UP * float(a["alto"]), "frente": frente}


## Asiento de la banca `xf` más cercano a `p`: punto sobre la tabla y hacia
## dónde mira el que se sienta (+Z de la banca).
func asiento_de(xf: Transform3D, p: Vector3) -> Dictionary:
	var b := xf.basis.orthonormalized()
	var local := b.inverse() * (p - xf.origin)
	var x := clampf(local.x, -config.asiento_medio_largo, config.asiento_medio_largo)
	var asiento := xf.origin + b * Vector3(x, config.alto_asiento, config.asiento_z)
	var frente := Vector3(b.z.x, 0.0, b.z.z).normalized()
	return {"xf": Transform3D(b, xf.origin), "asiento": asiento, "frente": frente}


func esta_sentado() -> bool:
	return estado != Estado.DE_PIE


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	if estado != Estado.DE_PIE:
		_avanzar_anim(delta)
		if estado != Estado.DE_PIE:
			_vigilar()
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = config.cada_s
	if jugador.carro != null or not jugador.controles_activos or not jugador.is_on_floor() \
			or not jugador.visible or _cuerpo_tirado():
		_soltar_aviso()
		return
	banca_cerca = banca_en(jugador.global_position)
	if banca_cerca.is_empty():
		_soltar_aviso()
	else:
		AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), config.texto_aviso, config.prioridad_aviso, config.icono)


func _soltar_aviso() -> void:
	banca_cerca = {}
	AvisoAccion.ocultar(DUENO_AVISO)


func _physics_process(_delta: float) -> void:
	if estado == Estado.DE_PIE or (_tw_pos and _tw_pos.is_valid()):
		return
	# sentado: los pies no se mueven (ni gravedad, ni brinco, ni empujones)
	jugador.velocity = Vector3.ZERO
	jugador.global_position = _pie


func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_echo():
		return
	if evento.is_action_pressed(ACCION):
		if estado == Estado.SENTADO:
			get_viewport().set_input_as_handled()
			pararse()
		elif estado == Estado.DE_PIE and not banca_cerca.is_empty() and jugador.controles_activos and jugador.carro == null \
				and AvisoAccion.gana(DUENO_AVISO):  # si se ve otro aviso (tienda, misión…), la E es suya
			get_viewport().set_input_as_handled()
			sentarse(banca_cerca)
	elif estado == Estado.SENTADO and InputMap.has_action("atacar") and evento.is_action_pressed("atacar"):
		pararse()  # golpear o disparar: primero se para


## Mientras está sentado: se para al moverse; si lo tumban o se sube a algo,
## se corta sin animación.
func _vigilar() -> void:
	if jugador.carro != null or _cuerpo_tirado() or not jugador.visible:
		_cortar()
		return
	if estado == Estado.SENTADO:
		var mover := Input.get_vector("mover_izq", "mover_der", "mover_adelante", "mover_atras")
		if mover.length() > 0.3 or Input.is_action_pressed("saltar") \
				or Input.is_action_pressed("girar_izq") or Input.is_action_pressed("girar_der"):
			pararse()


# ---------------------------------------------------------------- sentarse

func sentarse(b: Dictionary) -> void:
	if estado != Estado.DE_PIE or b.is_empty():
		return
	estado = Estado.SENTANDOSE
	banca_cerca = b
	AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), config.texto_pararse, config.prioridad_aviso, config.icono)
	_controles_antes = jugador.controles_activos
	jugador.controles_activos = false
	jugador.velocity = Vector3.ZERO
	_choque_bancas(false)  # la cápsula se encima con la caja de la banca (ColisionesCercanas)
	var frente: Vector3 = b["frente"]
	var modelo := jugador.get_node("Modelo") as Node3D
	modelo.rotation.y = atan2(-frente.x, -frente.z)
	# dónde van los pies para que la pelvis (ya sentado) quede sobre el asiento
	var bxf: Transform3D = b["xf"]
	var objetivo: Vector3 = b["asiento"] + bxf.basis * config.pelvis_sobre_asiento
	var desfase := _pelvis_sentado() - jugador.global_position
	_pie = Vector3(objetivo.x - desfase.x, bxf.origin.y + 0.02, objetivo.z - desfase.z)
	var desde := jugador.global_position
	_tw_pos = create_tween()
	_tw_pos.tween_method(func(k: float) -> void:
		jugador.global_position = desde.lerp(_pie, k), 0.0, 1.0, config.acomodo_s)
	_camara(true, frente)
	var cuerpo := _cuerpo()
	if cuerpo == null:
		estado = Estado.SENTADO
		sentado.emit(bxf)
		return
	_anim = AnimationPlayer.new()
	_anim.name = "AnimSentado"
	cuerpo.add_child(_anim)
	_anim.root_node = _anim.get_path_to(cuerpo.esqueleto.get_parent())
	_anim.add_animation_library("", config.animaciones)
	cuerpo.arbol.active = false
	_anim.play_with_capture("sentarse", config.mezcla_s, -1, 1.0, config.velocidad_sentarse)
	_fin_anim = _anim.current_animation_length / config.velocidad_sentarse
	sentado.emit(bxf)


## Avanza sentarse → sentado y pararse → de pie. Se mide con el tiempo de la
## animación (animation_finished no llega con play_with_capture).
func _avanzar_anim(delta: float) -> void:
	_fin_anim -= delta
	if _fin_anim > 0.0:
		return
	if estado == Estado.SENTANDOSE:
		estado = Estado.SENTADO
		if _anim:
			_anim.play("sentado", 0.15)
	elif estado == Estado.PARANDOSE:
		_quitar_anim()
		_de_pie()


## Se para (animación Sitting_Exit) y le regresa los controles al terminar.
func pararse() -> void:
	if estado != Estado.SENTADO:
		return
	estado = Estado.PARANDOSE
	AvisoAccion.ocultar(DUENO_AVISO)
	_camara(false, Vector3.ZERO)
	if _anim == null:
		_fin_anim = 0.0
		return
	_anim.play("pararse", 0.15, config.velocidad_pararse)
	_fin_anim = _anim.current_animation_length / config.velocidad_pararse


## Corta todo sin animación (lo tumbaron, se subió a un carro…).
func _cortar() -> void:
	_quitar_anim()
	_choque_bancas(true)
	_camara(false, Vector3.ZERO)
	var tirado := _cuerpo_tirado()
	estado = Estado.DE_PIE
	banca_cerca = {}
	AvisoAccion.ocultar(DUENO_AVISO)
	if not tirado and jugador.carro == null:
		jugador.controles_activos = _controles_antes
	parado.emit()


## Apaga/prende el choque del jugador con el mobiliario (capa de ColisionesCercanas).
func _choque_bancas(si: bool) -> void:
	jugador.set_collision_mask_value(ColisionesCercanas.capa_mobiliario(), si)


func _de_pie() -> void:
	_choque_bancas(true)
	estado = Estado.DE_PIE
	banca_cerca = {}
	jugador.controles_activos = _controles_antes
	_t = 0.5  # que no vuelva a salir el aviso de inmediato
	parado.emit()


func _quitar_anim() -> void:
	if _tw_pos and _tw_pos.is_valid():
		_tw_pos.kill()
	var cuerpo := _cuerpo()
	if cuerpo:
		cuerpo.arbol.active = true
	if _anim:
		_anim.queue_free()
		_anim = null


# ---------------------------------------------------------------- útiles

## El Personaje del jugador (Modelo/Cuerpo) si es el esquelético, o null.
func _cuerpo() -> Personaje:
	return jugador.get_node_or_null("Modelo/Cuerpo") as Personaje


func _cuerpo_tirado() -> bool:
	var c := _cuerpo()
	if c == null:
		return false
	return c.esta_tirado() or float(c.get("tumbado")) > 0.0


## Posición global de la pelvis en la pose "sentado" con el jugador donde está
## ahora (con el giro del Modelo ya puesto). Sin cuerpo esquelético: los pies.
func _pelvis_sentado() -> Vector3:
	var c := _cuerpo()
	if c == null or c.esqueleto == null:
		return jugador.global_position
	var sk := c.esqueleto
	var a := config.animaciones.get_animation("sentado")
	var i := a.find_track(NodePath("Esqueleto:pelvis"), Animation.TYPE_POSITION_3D)
	var hueso := sk.find_bone("pelvis")
	if i < 0 or hueso < 0:
		return jugador.global_position
	var local := a.position_track_interpolate(i, 0.0)
	var padre := sk.get_bone_parent(hueso)
	var xf_padre := sk.get_bone_global_pose(padre) if padre >= 0 else Transform3D.IDENTITY
	return sk.global_transform * (xf_padre * local)


## Cámara: más baja y de 3/4 de frente al sentarse; de regreso al pararse
## (el jugador puede seguir girándola con el mouse).
func _camara(sentandose: bool, frente: Vector3) -> void:
	var pivote := jugador.get_node("PivoteCamara") as Node3D
	if _tw_cam and _tw_cam.is_valid():
		_tw_cam.kill()
	_tw_cam = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if sentandose:
		_tw_cam.tween_property(pivote, "position:y", config.altura_camara_sentado, config.segundos_camara)
		var espalda := atan2(-frente.x, -frente.z)
		var meta := espalda + deg_to_rad(config.giro_camara)
		var giro := pivote.rotation.y + wrapf(meta - pivote.rotation.y, -PI, PI)
		_tw_cam.tween_property(pivote, "rotation:y", giro, config.segundos_camara)
	else:
		_tw_cam.tween_property(pivote, "position:y", _camara_y, config.segundos_camara * 0.6)
