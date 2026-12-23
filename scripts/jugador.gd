class_name Jugador
extends CharacterBody3D
## El muñeco: camina/corre/salta relativo a la cámara, y la cámara orbita
## detrás del hombro (mouse o stick derecho).

@export var config: ConfigJugador

@onready var _pivote: Node3D = $PivoteCamara
@onready var _inclinacion: Node3D = $PivoteCamara/Inclinacion
@onready var _brazo: SpringArm3D = $PivoteCamara/Inclinacion/Brazo
@onready var _modelo: Node3D = $Modelo

var _gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
## El carro que va manejando (null = a pie). Ver scripts/vehiculos/carro.gd.
var carro: Carro = null

# Hooks del combate (scripts/combate/combate.gd); sin combate se quedan así.
## false = no camina, no salta ni se sube a carros (muerto, en la pantalla TE FUNARON).
var controles_activos := true
## Multiplica la velocidad (golpeando o apuntando camina más lento).
var factor_velocidad := 1.0
## Si no es NAN, el cuerpo voltea a este ángulo (rad, como Modelo.rotation.y)
## en vez de hacia donde camina: apuntar con la cámara o encarar al golpeado.
var orientacion_forzada := NAN


func _ready() -> void:
	floor_snap_length = config.snap_piso
	_pivote.position.y = config.altura_camara
	_brazo.spring_length = config.distancia_camara
	_brazo.position.x = config.desfase_hombro
	_brazo.add_excluded_object(get_rid())
	if not PerfilCelular.tactil():  # con dedos no se captura el mouse (ver controles_tactiles.gd)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := evento as InputEventMouseMotion
		_girar_camara(-m.relative.x * config.sensibilidad_mouse, -m.relative.y * config.sensibilidad_mouse)
	elif evento.is_action_pressed("subir_carro") and controles_activos:
		var cerca := carro_cercano()
		if cerca:
			get_viewport().set_input_as_handled()
			cerca.subir(self)
	elif evento.is_action_pressed("liberar_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif evento is InputEventMouseButton and evento.pressed and evento.device != InputEvent.DEVICE_ID_EMULATION:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _girar_camara(giro: float, inclina: float) -> void:
	_pivote.rotation.y = wrapf(_pivote.rotation.y + giro, -PI, PI)
	_inclinacion.rotation.x = clampf(_inclinacion.rotation.x + inclina,
		deg_to_rad(config.inclinacion_min), deg_to_rad(config.inclinacion_max))


var _aviso_t := 0.0

func _physics_process(delta: float) -> void:
	_aviso_t -= delta
	if _aviso_t <= 0.0:
		_aviso_t = 0.2
		if carro == null and controles_activos and carro_cercano() != null:
			AvisoAccion.mostrar("carro", AvisoAccion.tecla_de("subir_carro"), "Subir al carro")
		else:
			AvisoAccion.ocultar("carro")
	var stick := Input.get_vector("mirar_izq", "mirar_der", "mirar_arriba", "mirar_abajo")
	if stick != Vector2.ZERO:
		_girar_camara(-stick.x * config.sensibilidad_stick * delta, -stick.y * config.sensibilidad_stick * delta)

	if is_on_floor():
		if Input.is_action_just_pressed("saltar") and controles_activos:
			velocity.y = config.fuerza_salto
	else:
		velocity.y -= _gravedad * config.multiplicador_gravedad * delta

	# Control clásico con flechas: ← → dan vuelta (cámara y personaje), ↑ ↓ avanzan.
	# A/D y el stick siguen caminando de lado, relativo a la cámara.
	var giro_flechas := Input.get_axis("girar_der", "girar_izq")
	if giro_flechas != 0.0:
		_girar_camara(giro_flechas * config.giro_flechas * delta, 0.0)

	# Dirección relativa a hacia dónde mira la cámara (solo el giro horizontal).
	var lado := clampf(Input.get_axis("mover_izq", "mover_der") + giro_flechas, -1.0, 1.0)  # las flechas no hacen caminar de lado
	var entrada := Vector2(lado, Input.get_axis("mover_adelante", "mover_atras")).limit_length(1.0)
	if not controles_activos:
		entrada = Vector2.ZERO
		giro_flechas = 0.0
	var dir := Basis(Vector3.UP, _pivote.rotation.y) * Vector3(entrada.x, 0.0, entrada.y)
	var rapidez := config.velocidad_correr if Input.is_action_pressed("correr") else config.velocidad_caminar
	rapidez *= factor_velocidad
	var objetivo := Vector2(dir.x, dir.z) * rapidez
	var tasa := config.aceleracion if entrada != Vector2.ZERO else config.frenado
	var plano := Vector2(velocity.x, velocity.z).move_toward(objetivo, tasa * delta)
	velocity.x = plano.x
	velocity.z = plano.y

	_subir_escalon(delta, dir)
	move_and_slide()
	_suavizar_modelo(delta)

	# El cuerpo voltea hacia donde camina (el modelo mira a -Z).
	if not is_nan(orientacion_forzada):
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, orientacion_forzada, 1.0 - exp(-config.giro_modelo * 1.5 * delta))
	elif giro_flechas != 0.0 and entrada == Vector2.ZERO:
		# girando en su lugar: el cuerpo voltea con la cámara
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, _pivote.rotation.y, 1.0 - exp(-config.giro_modelo * delta))
	elif dir.length_squared() > 0.0001:
		var angulo := atan2(-dir.x, -dir.z)
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, angulo, 1.0 - exp(-config.giro_modelo * delta))


## Si algo bajito (guarnición de banqueta, escalón) frena el paso, se sube
## encima en vez de chocar (la orilla redonda de la cápsula lo toma por pared:
## una banqueta de 0.16–0.26 m da contra la parte de abajo de la esfera con
## normal de ~55–75°, más que floor_max_angle). Se prueba con test_move:
##   1) ¿algo frena el paso?  2) ¿cabe subir `altura_escalon`? (techo)
##   3) ¿arriba se puede avanzar `tanteo_escalon`? (si no, es pared: no se trepa)
##   4) ¿bajando desde ahí hay piso plano (≤ floor_max_angle) a menos de
##      `altura_escalon` arriba de donde estaba? → la cápsula pasa ahí.
## Antes solo se alzaba sin avanzar: el centro de la cápsula seguía sobre la calle
## y se resbalaba de regreso en los cuadros siguientes (no subía las banquetas).
## `deseada`: hacia dónde quiere caminar (la entrada). Se usa esa y no la
## velocidad: en diagonal contra la guarnición, move_and_slide deja la velocidad
## casi paralela a ella y el tanteo nunca llegaba arriba de la banqueta.
func _subir_escalon(delta: float, deseada := Vector3.ZERO) -> void:
	if not is_on_floor() or velocity.y > 0.1:
		return
	var plano := Vector3(velocity.x, 0.0, velocity.z)
	# primero hacia donde quiere ir; si por ahí estorba una pared (la esquina de
	# una casa junto a la guarnición), hacia donde lo lleva el deslizar
	var dirs: Array[Vector3] = []
	if Vector2(deseada.x, deseada.z).length_squared() > 0.01:
		dirs.append(Vector3(deseada.x, 0.0, deseada.z).normalized())
	if plano.length_squared() > 0.04:  # > 0.2 m/s
		dirs.append(plano.normalized())
	var subir := config.altura_escalon
	var choque := KinematicCollision3D.new()
	var nuevo := Vector3.INF
	var techo_revisado := false
	for dir: Vector3 in dirs:
		var avance := dir * maxf(plano.length(), 0.5) * delta
		if not test_move(global_transform, dir * maxf(avance.length(), 0.05)):
			continue  # nada enfrente
		if not techo_revisado:
			techo_revisado = true
			if test_move(global_transform, Vector3.UP * subir, choque):
				subir = choque.get_travel().y - 0.01  # techo encima: lo que quepa
				if subir < config.escalon_min:
					return
		var arriba := global_transform.translated(Vector3.UP * subir)
		# lo más adelante que quepa (un poste o árbol junto a la guarnición puede
		# estorbar el tanteo largo, sobre todo entrando en diagonal)
		for f in [1.0, 0.6, 0.35]:
			var adelante := dir * maxf(avance.length(), config.tanteo_escalon * f)
			if test_move(arriba, adelante):
				continue  # arriba también choca (si ni lo más corto cabe, es pared)
			var encima := arriba.translated(adelante)
			if not test_move(encima, Vector3.DOWN * (subir + 0.05), choque):
				break  # no hay piso (es un hoyo o una bajada): que lo haga el deslizar
			if choque.get_normal().y < cos(floor_max_angle):
				continue  # aterriza en la orilla o en algo inclinado
			var alzar := subir + choque.get_travel().y
			if alzar < config.escalon_min or alzar > config.altura_escalon:
				continue
			nuevo = encima.origin + choque.get_travel()
			break
		if nuevo != Vector3.INF:
			break
	if nuevo == Vector3.INF:
		return
	var brinco := nuevo - global_position
	global_position = nuevo
	velocity.y = 0.0
	# el muñeco se queda donde estaba y alcanza a la cápsula en unos cuadros
	_desfase_modelo -= brinco
	escalones_subidos += 1


## Medición (pruebas): escalones subidos con _subir_escalon.
var escalones_subidos := 0
var _desfase_modelo := Vector3.ZERO


func _suavizar_modelo(delta: float) -> void:
	if _modelo.top_level:
		_desfase_modelo = Vector3.ZERO
		return
	if _desfase_modelo == Vector3.ZERO:
		return
	_desfase_modelo *= exp(-config.suavizar_escalon * delta)
	if _desfase_modelo.length_squared() < 0.0001:
		_desfase_modelo = Vector3.ZERO
	_modelo.position = _desfase_modelo


# ---------------------------------------------------------------- carros

## El carro libre más cercano al que alcanza a subirse (o null).
func carro_cercano() -> Carro:
	var mejor: Carro = null
	var mejor_d := INF
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c and c.puede_subir(self):
			var d := c.distancia_a(global_position)
			if d < mejor_d:
				mejor = c
				mejor_d = d
	return mejor


## Lo llama el carro al subirse: el muñeco se apaga (el carro lo lleva consigo
## para que la ciudad siga cargando alrededor). El cuerpo, si es esquelético,
## se queda visible un momento sentándose hacia el asiento del conductor y
## luego se esconde (el subir en sí es inmediato: misiones y pruebas no esperan).
func al_subir(c: Carro) -> void:
	carro = c
	velocity = Vector3.ZERO
	process_mode = Node.PROCESS_MODE_DISABLED
	AvisoAccion.ocultar("carro")  # apagado ya no lo quita _physics_process
	_cortar_animacion_carro()
	var cuerpo := _modelo.get_node_or_null("Cuerpo")
	if cuerpo == null or not cuerpo.has_method("subir_carro"):
		visible = false
		return
	# de espaldas al carro (se sienta "hacia atrás", como en el juego de verdad)
	var afuera := (global_position - c.global_position).slide(Vector3.UP)
	_modelo.top_level = true
	if afuera.length_squared() > 0.01:
		_modelo.global_rotation = Vector3(0, atan2(-afuera.x, -afuera.z), 0)
	_modelo.process_mode = Node.PROCESS_MODE_ALWAYS
	cuerpo.subir_carro()
	var desde := _modelo.global_position
	var seg: float = cuerpo.config.segundos_subir_carro
	var asiento: Vector3 = cuerpo.config.asiento_conductor
	var montado := c.asiento_visible is Vector3  # moto / bici: se ve encima
	if montado:
		asiento = c.asiento_visible
		_modelo.global_rotation = c.global_rotation
	_tween_carro = get_tree().create_tween()
	_tween_carro.tween_method(func(k: float) -> void:
		if is_instance_valid(c):
			_modelo.global_position = desde.lerp(c.global_transform * asiento, k), 0.0, 1.0, seg)
	_tween_carro.tween_callback(func() -> void:
		_cortar_animacion_carro()
		if carro != null and not montado:
			visible = false
		elif carro != null:
			_modelo.top_level = true
			_modelo.process_mode = Node.PROCESS_MODE_ALWAYS)


var _tween_carro: Tween


## Regresa el cuerpo a su lugar (hijo normal del jugador) si se estaba sentando.
func _cortar_animacion_carro() -> void:
	if _tween_carro and _tween_carro.is_valid():
		_tween_carro.kill()
	_tween_carro = null
	if _modelo.top_level:
		var giro := _modelo.global_rotation.y
		_modelo.top_level = false
		_modelo.transform = Transform3D(Basis(Vector3.UP, giro), Vector3.ZERO)
	_modelo.process_mode = Node.PROCESS_MODE_INHERIT


## Moto / bici: el vehículo pone aquí, cada cuadro, dónde va el cuerpo montado.
func montar_en(xf: Transform3D) -> void:
	if _modelo.top_level and (_tween_carro == null or not _tween_carro.is_valid()):
		_modelo.global_transform = xf


## Lo llama el carro al bajarse, con el lugar libre donde quedar parado.
func al_bajar(c: Carro, lugar: Vector3) -> void:
	carro = null
	_cortar_animacion_carro()
	global_position = lugar
	velocity = Vector3.ZERO
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	# la cámara a pie mira hacia donde apuntaba el carro
	var adelante := (-c.global_basis.z).slide(Vector3.UP)
	if adelante.length_squared() > 0.01:
		_pivote.rotation.y = atan2(-adelante.x, -adelante.z)
		_modelo.rotation.y = _pivote.rotation.y
	($PivoteCamara/Inclinacion/Brazo/Camara as Camera3D).make_current()
	var cuerpo := _modelo.get_node_or_null("Cuerpo")
	if cuerpo and cuerpo.has_method("bajar_carro"):
		cuerpo.bajar_carro()
