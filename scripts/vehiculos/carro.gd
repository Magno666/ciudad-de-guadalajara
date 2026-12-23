class_name Carro
extends VehicleBody3D
## Carro arcade (no simulador) sobre VehicleBody3D.
## - El modelo visual (escena con Carroceria, Rueda_DI/DD/TI/TD, Asiento; ver
##   docs/vehiculos.md) se instancia solo y las VehicleWheel3D se ponen donde
##   están sus llantas; las mallas de las llantas giran con ellas.
## - Se maneja con `acelerador`, `volante` y `freno_mano` (los llena el jugador
##   cuando va adentro, o una IA de tránsito más adelante).
## - Todos los números están en `config` (ConfigCarro).

signal conductor_subio(conductor: Node3D)
signal conductor_bajo(conductor: Node3D)

const MODELO_PROVISIONAL := "res://escenas/vehiculos/modelos/provisional.tscn"
const RUEDAS := ["Rueda_DI", "Rueda_DD", "Rueda_TI", "Rueda_TD"]

@export var config: ConfigCarro
@export var modelo: PackedScene
## Color de la pintura; con alfa 0 se elige uno al azar de config.colores
## (si config.pintura_aleatoria) o se deja el del modelo.
@export var pintura := Color(0, 0, 0, 0)

## Mandos (-1..1). Los llena el conductor (jugador) o una IA.
var acelerador := 0.0      ## + adelante, - frena / reversa
var volante := 0.0         ## + derecha, - izquierda
var freno_mano := false
## Motor muerto (vida en 0, ver scripts/caos/caos.gd): no acelera ni mete
## reversa; frenos y volante siguen. Lo prende/apaga quien lo descompone.
var descompuesto := false

var conductor: Node3D = null
## Moto / bici: el conductor se ve montado (meta "asiento_visible" del modelo:
## dónde va la raíz del cuerpo sentado, en coordenadas del vehículo). En los
## carros es null y el conductor se oculta adentro.
var asiento_visible: Variant = null
## Solo dos llantas en el modelo (Rueda_DI y Rueda_TI): moto, bici.
var dos_ruedas := false
var velocidad_kmh := 0.0   ## con signo: + hacia adelante
var mitad := Vector3.ONE   ## medias medidas de la carrocería (x, alto total/2, z)

var _ruedas: Array[VehicleWheel3D] = []
var _traseras: Array[VehicleWheel3D] = []
var _modelo: Node3D
var _entre_ejes := 2.7
var _masa_por_llanta := 600.0  ## masa / llantas de tracción
var _ton := 1.2                ## masa en toneladas (los frenos escalan con ella)
var _giro := 0.0           ## ángulo actual de las llantas delanteras (rad, + = izquierda)
var _volteado := 0.0
var _camara: Camera3D
var _cam_giro := 0.0
var _cam_inclina := 0.0
var _cam_reloj := 0.0


func _ready() -> void:
	add_to_group("vehiculos")
	if modelo == null:
		modelo = load(MODELO_PROVISIONAL)
	_modelo = modelo.instantiate()
	add_child(_modelo)
	if config == null:
		config = config_para(str(_modelo.get_meta("tipo", "sedan")))
	mass = float(_modelo.get_meta("masa_kg", config.masa_kg))
	_ton = mass / 1000.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, config.centro_masa_y, 0)
	continuous_cd = true
	# también choca con el mobiliario cercano (capa propia, docs/colisiones.md)
	set_collision_mask_value(ColisionesCercanas.capa_mobiliario(), true)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = config.arrastre
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = config.arrastre_giro
	if _modelo.has_meta("asiento_visible"):
		asiento_visible = _modelo.get_meta("asiento_visible")
	_armar_colision()
	_armar_ruedas(float(_modelo.get_meta("radio_rueda", 0.33)))
	_pintar()


## El config de un tipo de carro: recursos/vehiculos/config_<tipo>.tres, o el del sedán.
static func config_para(tipo: String) -> ConfigCarro:
	var ruta := "res://recursos/vehiculos/config_%s.tres" % tipo
	if not ResourceLoader.exists(ruta):
		ruta = "res://recursos/vehiculos/config_sedan.tres"
	return load(ruta)


func _armar_ruedas(radio: float) -> void:
	# El nodo de la llanta es el punto de la suspensión: más arriba que el eje lo
	# que se comprime en reposo, para que el carro quede con las llantas en y=0.
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var compresion := g / (4.0 * config.suspension_dureza)
	var di := _modelo.get_node_or_null("Rueda_DI") as Node3D
	var ti := _modelo.get_node_or_null("Rueda_TI") as Node3D
	if di and ti:
		_entre_ejes = absf(ti.position.z - di.position.z)
	# Moto / bici: la física lleva 4 llantas (con 2 un VehicleBody3D no se
	# sostiene), en pares a ±ancho_dos_ruedas/2 de cada llanta del modelo; la
	# malla va en la izquierda, recorrida al centro.
	dos_ruedas = di != null and ti != null and _modelo.get_node_or_null("Rueda_DD") == null \
			and _modelo.get_node_or_null("Rueda_TD") == null
	var media_via := config.ancho_dos_ruedas * 0.5
	var ejes := {}  # antes de mover las mallas a las llantas
	for nombre: String in RUEDAS:
		var m := _modelo.get_node_or_null(nombre.substr(0, 7) + "I" if dos_ruedas else nombre) as Node3D
		if m:
			ejes[nombre] = m.position
	for nombre: String in RUEDAS:
		var malla := _modelo.get_node_or_null(nombre) as Node3D
		var lado := 0.0
		if dos_ruedas:
			lado = -media_via if nombre.ends_with("I") else media_via
			if lado > 0.0:
				malla = null
		elif malla == null:
			push_error("Modelo de carro sin %s" % nombre)
			continue
		var r := VehicleWheel3D.new()
		r.name = "Llanta_" + nombre.trim_prefix("Rueda_")
		var eje := _modelo.transform * (ejes[nombre] as Vector3) + Vector3.RIGHT * lado
		r.position = eje + Vector3.UP * (config.suspension_reposo - compresion)
		r.wheel_radius = radio
		r.wheel_rest_length = config.suspension_reposo
		r.suspension_travel = config.suspension_recorrido
		r.suspension_stiffness = config.suspension_dureza
		r.suspension_max_force = config.suspension_fuerza_max
		r.damping_compression = config.amortiguo_compresion
		r.damping_relaxation = config.amortiguo_rebote
		r.wheel_friction_slip = config.agarre
		r.wheel_roll_influence = config.influencia_volcadura
		var delantera := nombre.begins_with("Rueda_D")
		r.use_as_steering = delantera
		r.use_as_traction = delantera == config.traccion_delantera
		add_child(r)
		if malla == null:  # la llanta de apoyo de la moto/bici, sin malla
			_ruedas.append(r)
			if r.use_as_traction:
				_masa_por_llanta = mass / 2.0
			if not delantera:
				_traseras.append(r)
			continue
		# la malla pasa a ser hija de la llanta: gira y se mueve con ella.
		# Si el modelo horneado le puso visibility_parent (HLOD, ver
		# scripts/herramientas/hornear_carros.gd) se vuelve a apuntar desde ahí.
		var geo := malla as GeometryInstance3D
		var padre_vis: Node = null
		if geo and not geo.visibility_parent.is_empty():
			padre_vis = geo.get_node_or_null(geo.visibility_parent)
			geo.visibility_parent = NodePath()
		var base := malla.basis
		malla.get_parent().remove_child(malla)
		r.add_child(malla)
		malla.transform = Transform3D(base, Vector3.RIGHT * -lado)
		if padre_vis:
			geo.visibility_parent = geo.get_path_to(padre_vis)
		_ruedas.append(r)
		if r.use_as_traction:
			_masa_por_llanta = mass / 2.0
		if not delantera:
			_traseras.append(r)


## Una caja con la forma de la carrocería, que empieza en `altura_libre` para que
## la panza no se atore en la banqueta (de eso se encargan las llantas).
func _armar_colision() -> void:
	var caja := AABB()
	var primero := true
	var carroceria := _modelo.get_node_or_null("Carroceria")
	for m in _mallas(carroceria if carroceria else _modelo):
		var ab: AABB = (_modelo.transform * _transform_relativo(m)) * m.get_aabb()
		caja = ab if primero else caja.merge(ab)
		primero = false
	var abajo := maxf(caja.position.y, config.altura_libre)
	var arriba := maxf(caja.end.y, abajo + 0.3)
	mitad = Vector3(caja.size.x, arriba, caja.size.z) * 0.5
	var forma := BoxShape3D.new()
	forma.size = Vector3(caja.size.x, arriba - abajo, caja.size.z)
	var col := CollisionShape3D.new()
	col.name = "Colision"
	col.shape = forma
	col.position = Vector3(caja.get_center().x, (abajo + arriba) * 0.5, caja.get_center().z)
	add_child(col)


func _transform_relativo(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != _modelo:
		t = (x as Node3D).transform * t
		x = x.get_parent()
	return t


func _mallas(raiz: Node) -> Array[MeshInstance3D]:
	var lista: Array[MeshInstance3D] = []
	if raiz is MeshInstance3D:
		lista.append(raiz)
	for h in raiz.get_children():
		lista.append_array(_mallas(h))
	return lista


## Recolorea el material llamado "Pintura" (de la malla o como override).
## StandardMaterial3D: su albedo; ShaderMaterial (modelos horneados): el
## parámetro "pintura". Un material por modelo y color, compartido entre carros
## (se guarda como meta del material del modelo: vive lo que vive el modelo).
func _pintar() -> void:
	var color := pintura
	if color.a == 0.0:
		if not config.pintura_aleatoria or config.colores.is_empty():
			return
		color = config.colores[randi() % config.colores.size()]
	for m in _mallas(_modelo):
		if m.mesh == null:
			continue
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if mat == null or mat.resource_name != "Pintura":
				continue
			if not (mat is BaseMaterial3D or mat is ShaderMaterial):
				continue
			var clave := StringName("pintura_" + color.to_html())
			var nuevo: Material = mat.get_meta(clave) if mat.has_meta(clave) else null
			if nuevo == null:
				nuevo = mat.duplicate()
				for k in nuevo.get_meta_list():  # no copiar las otras pinturas
					nuevo.remove_meta(k)
				if nuevo is BaseMaterial3D:
					(nuevo as BaseMaterial3D).albedo_color = color
				else:
					(nuevo as ShaderMaterial).set_shader_parameter("pintura", color)
				mat.set_meta(clave, nuevo)
			m.set_surface_override_material(s, nuevo)


# ---------------------------------------------------------------- manejo

func _physics_process(delta: float) -> void:
	if conductor != null:
		_leer_mandos()
	var adelante := -global_basis.z
	var v := linear_velocity.dot(adelante)
	velocidad_kmh = v * 3.6
	var vmax := config.velocidad_max_kmh / 3.6
	var t := clampf(absf(v) / vmax, 0.0, 1.0)

	# motor / frenos / reversa (VehicleBody3D empuja hacia +Z: el frente es -Z)
	var fuerza := 0.0
	var frenar := 0.0
	if descompuesto:
		frenar = config.freno_motor * _ton * 3.0 + (config.freno * _ton * absf(acelerador) if acelerador * v < 0.0 else 0.0)
	elif acelerador > 0.01:
		if v < -1.0:
			frenar = config.freno * _ton * acelerador
		else:
			fuerza = config.aceleracion * _masa_por_llanta * acelerador * clampf(1.0 - t * t, 0.0, 1.0)
	elif acelerador < -0.01:
		if v > 1.0:
			frenar = config.freno * _ton * -acelerador
		else:
			var vr := config.velocidad_reversa_kmh / 3.6
			fuerza = -config.aceleracion_reversa * _masa_por_llanta * -acelerador * clampf(1.0 - absf(v) / vr, 0.0, 1.0)
	else:
		frenar = config.freno_motor * _ton
	for r in _ruedas:
		r.engine_force = -fuerza if r.use_as_traction else 0.0
		r.brake = frenar
	for r in _traseras:
		if freno_mano:
			r.brake = maxf(r.brake, config.freno_mano * _ton)
			r.wheel_friction_slip = config.agarre_trasero_freno_mano
		else:
			r.wheel_friction_slip = config.agarre

	# volante suave: menos ángulo a más velocidad (el que da la aceleración
	# lateral máxima con esta distancia entre ejes), así no se pasa ni se voltea
	var tope := deg_to_rad(config.giro_max_bajo)
	if absf(v) > 1.0:
		tope = clampf(atan(_entre_ejes * config.aceleracion_lateral_max / (v * v)), deg_to_rad(config.giro_min), tope)
	var objetivo := -volante * tope
	var rapidez := config.rapidez_volante if absf(volante) > 0.01 else config.rapidez_regreso
	_giro = move_toward(_giro, objetivo, rapidez * delta)
	steering = _giro

	_estabilizar(delta, v)
	if conductor != null:
		conductor.global_position = global_position
		if asiento_visible is Vector3 and conductor.has_method("montar_en"):
			conductor.montar_en(global_transform * Transform3D(Basis.IDENTITY, asiento_visible))
		_mover_camara(delta, t)


func _estabilizar(delta: float, v: float) -> void:
	var tocando := 0
	var piso := Vector3.ZERO  # normal media del piso bajo las llantas (relieve: cuestas)
	for r in _ruedas:
		if r.is_in_contact():
			tocando += 1
			piso += r.get_contact_normal()
	var arriba := global_basis.y
	# fuerza hacia el piso: más agarre a velocidad, menos brincos
	if tocando > 0:
		apply_central_force(-arriba * config.fuerza_abajo * v * v)
	# amortigua ladeo y cabeceo (no el giro en Y, eso es manejar)
	var w := angular_velocity
	var w_ladeo := w - Vector3.UP * w.y
	apply_torque(-w_ladeo * config.amortiguo_ladeo * mass)
	# si se inclina de más, se endereza (arcade: no se voltea con nada). Se mide
	# contra el piso que pisan las llantas, no contra la vertical: en una cuesta
	# empinada (la Barranca, el Cerro del Cuatro) ir inclinado es lo normal.
	var ref := Vector3.UP
	if tocando >= 3 and piso.length_squared() > 0.01:
		ref = piso.normalized()
		if ref.y < 0.7:  # más de ~45°: eso ya no es piso, es pared
			ref = Vector3.UP
	var inclinacion := rad_to_deg(arriba.angle_to(ref))
	if inclinacion > config.inclinacion_max and inclinacion < 179.0:
		var eje := arriba.cross(ref).normalized()
		apply_torque(eje * deg_to_rad(inclinacion - config.inclinacion_max) * config.fuerza_enderezar * mass)
	# volteado y quieto: se pone de pie solo
	if arriba.y < 0.5 and linear_velocity.length() < 2.0:
		_volteado += delta
		if _volteado > config.segundos_para_enderezar:
			enderezar()
	else:
		_volteado = 0.0


## Pone el carro de pie (conserva hacia dónde apunta) un poco más arriba.
func enderezar() -> void:
	var adelante := (-global_basis.z).slide(Vector3.UP)
	if adelante.length_squared() < 0.01:
		adelante = global_basis.y.slide(Vector3.UP)
	if adelante.length_squared() < 0.01:
		adelante = Vector3.FORWARD
	global_transform = Transform3D(Basis.looking_at(adelante.normalized(), Vector3.UP), global_position + Vector3.UP * 1.0)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_volteado = 0.0


## La ciudad recentró el origen: el carro (y su cámara, que va suelta) se recorren.
func recorrer(d: Vector3) -> void:
	global_position -= d
	if _camara:
		_camara.global_position -= d
	if conductor:
		conductor.global_position = global_position


## Cuántas llantas tocan piso (0-4).
func llantas_en_piso() -> int:
	var n := 0
	for r in _ruedas:
		if r.is_in_contact():
			n += 1
	return n


# ---------------------------------------------------------------- conductor

func _leer_mandos() -> void:
	acelerador = Input.get_action_strength("mover_adelante") - Input.get_action_strength("mover_atras")
	volante = Input.get_action_strength("mover_der") - Input.get_action_strength("mover_izq")
	freno_mano = Input.is_action_pressed("saltar")


func _unhandled_input(evento: InputEvent) -> void:
	if conductor == null:
		return
	if evento.is_action_pressed("subir_carro"):
		get_viewport().set_input_as_handled()
		bajar()
	elif evento is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := evento as InputEventMouseMotion
		_mover_camara_a_mano(-m.relative.x * config.sensibilidad_mouse, -m.relative.y * config.sensibilidad_mouse)


func _mover_camara_a_mano(giro: float, inclina: float) -> void:
	_cam_giro = wrapf(_cam_giro + giro, -PI, PI)
	_cam_inclina = clampf(_cam_inclina + inclina, deg_to_rad(-30), deg_to_rad(40))
	_cam_reloj = 0.0


## Distancia horizontal de `punto` (global) a la caja del carro.
func distancia_a(punto: Vector3) -> float:
	var p := global_transform.affine_inverse() * punto
	var dentro := Vector3(clampf(p.x, -mitad.x, mitad.x), 0.0, clampf(p.z, -mitad.z, mitad.z))
	return Vector2(p.x - dentro.x, p.z - dentro.z).length()


func puede_subir(quien: Node3D) -> bool:
	return conductor == null and distancia_a(quien.global_position) <= config.distancia_subir


## `quien` (el jugador) se sube. Si tiene `al_subir(carro)`, se le avisa para
## que se oculte y apague; el carro toma los mandos y la cámara.
func subir(quien: Node3D) -> void:
	if conductor != null:
		return
	conductor = quien
	if quien.has_method("al_subir"):
		quien.al_subir(self)
	freno_mano = false
	sleeping = false
	_camara = Camera3D.new()
	_camara.name = "CamaraManejo"
	_camara.top_level = true
	_camara.near = 0.1
	_camara.far = 700.0
	_camara.fov = config.camara_fov
	add_child(_camara)
	var atras := global_basis.z.slide(Vector3.UP).normalized()
	_camara.global_position = global_position + atras * config.camara_distancia + Vector3.UP * config.camara_altura
	_camara.look_at(global_position + Vector3.UP * config.camara_mira_altura)
	_camara.make_current()
	_cam_giro = 0.0
	_cam_inclina = 0.0
	conductor_subio.emit(quien)


## Baja al conductor en un lugar libre junto al carro (izquierda, derecha,
## atrás, adelante o, si no hay, encima). Devuelve false si no había conductor.
func bajar() -> bool:
	if conductor == null:
		return false
	var quien := conductor
	conductor = null
	acelerador = 0.0
	volante = 0.0
	freno_mano = true
	var lugar := lugar_para_bajar(quien)
	if quien.has_method("al_bajar"):
		quien.al_bajar(self, lugar)
	else:
		quien.global_position = lugar
	if _camara:
		_camara.queue_free()
		_camara = null
	conductor_bajo.emit(quien)
	return true


## Punto libre (pies del jugador) junto al carro para bajarse.
func lugar_para_bajar(quien: Node3D = null) -> Vector3:
	var forma: Shape3D = null
	if quien:
		var col := quien.get_node_or_null("Colision") as CollisionShape3D
		if col:
			forma = col.shape
	if forma == null:
		var capsula := CapsuleShape3D.new()
		capsula.radius = 0.35
		capsula.height = 1.8
		forma = capsula
	var radio := 0.4
	var alto := 1.8
	if forma is CapsuleShape3D:
		radio = (forma as CapsuleShape3D).radius
		alto = (forma as CapsuleShape3D).height
	var lado := mitad.x + config.margen_bajar + radio
	var largo := mitad.z + config.margen_bajar + radio
	var candidatos := [Vector3(-lado, 0, -0.3), Vector3(lado, 0, -0.3), Vector3(-lado, 0, 1.2),
		Vector3(lado, 0, 1.2), Vector3(0, 0, largo), Vector3(0, 0, -largo)]
	var espacio := get_world_3d().direct_space_state
	var consulta := PhysicsShapeQueryParameters3D.new()
	consulta.shape = forma
	consulta.exclude = [get_rid()]
	for c in candidatos:
		var p: Vector3 = global_transform * c
		var piso := _piso_en(p, espacio)
		if is_nan(piso):
			continue
		p.y = piso
		# La colisión de los edificios es solo de muros: una cápsula completamente
		# adentro no toca nada. Por eso también se exige que no haya muro entre el
		# carro y el lugar (rayo a media altura).
		var medio := Vector3.UP * (alto * 0.5)
		var rayo := PhysicsRayQueryParameters3D.create(global_position + medio, p + medio)
		rayo.exclude = [get_rid()]
		if quien is CollisionObject3D:
			rayo.exclude.append((quien as CollisionObject3D).get_rid())
		if not espacio.intersect_ray(rayo).is_empty():
			continue
		consulta.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (alto * 0.5 + 0.08))
		if espacio.intersect_shape(consulta, 1).is_empty():
			return p + Vector3.UP * 0.05
	return global_position + Vector3.UP * (mitad.y * 2.0 + 0.3)


func _piso_en(p: Vector3, espacio: PhysicsDirectSpaceState3D) -> float:
	var rayo := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 1.5)
	rayo.exclude = [get_rid()]
	var hit := espacio.intersect_ray(rayo)
	return NAN if hit.is_empty() else (hit.position as Vector3).y


# ---------------------------------------------------------------- cámara

func _mover_camara(delta: float, t: float) -> void:
	if _camara == null:
		return
	var stick := Input.get_vector("mirar_izq", "mirar_der", "mirar_arriba", "mirar_abajo")
	if stick != Vector2.ZERO:
		_mover_camara_a_mano(-stick.x * config.sensibilidad_stick * delta, -stick.y * config.sensibilidad_stick * delta)
	_cam_reloj += delta
	if _cam_reloj > config.camara_regreso_seg:
		var k := 1.0 - exp(-config.camara_suavizado * 0.5 * delta)
		_cam_giro = lerp_angle(_cam_giro, 0.0, k)
		_cam_inclina = lerpf(_cam_inclina, 0.0, k)

	var atras := global_basis.z.slide(Vector3.UP)
	if atras.length_squared() < 0.01:
		atras = (_camara.global_position - global_position).slide(Vector3.UP)
	atras = atras.normalized().rotated(Vector3.UP, _cam_giro)
	var mira := global_position + Vector3.UP * config.camara_mira_altura
	var dist := config.camara_distancia + config.camara_distancia_extra * t
	var brazo := atras * dist + Vector3.UP * (config.camara_altura - config.camara_mira_altura)
	brazo = brazo.rotated(atras.cross(Vector3.UP).normalized(), _cam_inclina)
	var deseada := mira + brazo
	var k2 := 1.0 - exp(-config.camara_suavizado * delta)
	var pos := _camara.global_position.lerp(deseada, k2)
	# que la cámara no se meta en los edificios
	var rayo := PhysicsRayQueryParameters3D.create(mira, pos)
	rayo.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(rayo)
	if not hit.is_empty():
		pos = (hit.position as Vector3) + (mira - pos).normalized() * 0.3
	_camara.global_position = pos
	_camara.look_at(mira)
	_camara.fov = config.camara_fov + config.camara_fov_extra * t


func camara() -> Camera3D:
	return _camara
