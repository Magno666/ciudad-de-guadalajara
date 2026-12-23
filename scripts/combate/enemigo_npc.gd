class_name EnemigoNPC
extends CharacterBody3D
## Enemigo base (lo usarán la guerra de pandillas y los zombies): persigue a
## su objetivo, le pega cuerpo a cuerpo o le dispara (si `config.dispara`),
## recibe golpes (se aturde, se tumba) y muere con su componente Salud.
## Sin navegación: va derecho (CharacterBody3D desliza contra paredes);
## las pandillas/zombies pueden heredar y cambiar `_decidir()`.
## Cuerpo: el mismo personaje esquelético del jugador (cuerpo_jugador.gd →
## scripts/personajes/personaje.gd) con otra ropa (`config.ropa`). Golpes
## recibidos, caídas y muerte se animan solos. Grupo "combatientes".
## Solo se usa en la escena de prueba (escenas/combate/PruebaCombate.tscn).

signal muerto(enemigo: EnemigoNPC)

const CUERPO := preload("res://scripts/cuerpo_jugador.gd")

@export var config: ConfigEnemigo
## A quién ataca (null = el jugador, por Salud.del_jugador()).
@export var objetivo: Node3D

var salud: ComponenteSalud
var cuerpo: Node3D
var _modelo: Node3D
var _gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _espera := 0.5            ## s para el siguiente golpe/tiro
var _golpe_t := -1.0          ## s desde que empezó el golpe (-1 = no está golpeando)
var _golpe_pego := false
var _golpe_lado := 0
var _aturdido := 0.0
var _tumbado_t := -1.0
var _muerto_t := -1.0
var _azar := RandomNumberGenerator.new()
var _ve_t := 0.0              ## el rayo de "¿lo veo?" se revisa cada 0.25 s
var _lo_ve := false


func _ready() -> void:
	if config == null:
		config = ConfigEnemigo.new()
	_azar.randomize()
	add_to_group("combatientes")
	var forma := CollisionShape3D.new()
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.33
	capsula.height = 1.8
	forma.shape = capsula
	forma.position.y = 0.9
	add_child(forma)
	_modelo = Node3D.new()
	_modelo.name = "Modelo"
	add_child(_modelo)
	cuerpo = Node3D.new()
	cuerpo.name = "Cuerpo"
	cuerpo.set_script(CUERPO)
	cuerpo.camiseta = config.camiseta
	cuerpo.short = config.short
	cuerpo.tela_sombra = config.tenis
	cuerpo.marino = config.detalle
	cuerpo.ocre = config.ocre
	cuerpo.ropa = config.ropa
	if config.ropa == null:
		cuerpo.ropa = RopaPersonaje.new()  # sin el 18 del jugador
		cuerpo.ropa.variante = "pandillero"
		cuerpo.ropa.numero = -1
		cuerpo.ropa.tenir_abajo = 0.0
		cuerpo.ropa.camiseta = config.camiseta
		cuerpo.ropa.short = config.short
		cuerpo.ropa.tenis = config.tenis
		cuerpo.ropa.marino = config.detalle
	cuerpo.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)  # el modelo mira a +Z
	_modelo.add_child(cuerpo)
	salud = ComponenteSalud.new()
	salud.name = "Salud"
	salud.vida_max = config.vida
	add_child(salud)
	salud.murio.connect(_al_morir)
	if config.dispara:
		cuerpo.arma = Andar.Arma.PISTOLA


func _objetivo() -> Node3D:
	if is_instance_valid(objetivo):
		return objetivo
	var s := Salud.del_jugador()
	return s.get_parent() as Node3D if s else null


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravedad * delta
	if _muerto_t >= 0.0:
		_muerto_t += delta
		cuerpo.tumbado = minf(cuerpo.tumbado + delta * 3.0, 1.0)
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		move_and_slide()
		if _muerto_t > config.segundos_cadaver:
			queue_free()
		return
	_espera -= delta
	_aturdido -= delta
	if _tumbado_t >= 0.0:
		_tumbado_t += delta
		var arriba := config.segundos_tumbado
		cuerpo.tumbado = clampf(_tumbado_t * 3.0, 0.0, 1.0) if _tumbado_t < arriba else 1.0 - clampf((_tumbado_t - arriba) * 2.5, 0.0, 1.0)
		if _tumbado_t > arriba + 0.4:
			_tumbado_t = -1.0
			cuerpo.tumbado = 0.0
	var quieto := _aturdido > 0.0 or _tumbado_t >= 0.0
	var obj := _objetivo()
	var deseo := Vector3.ZERO
	if obj and not quieto:
		deseo = _decidir(obj, delta)
	var frenado := 6.0 if quieto else 14.0
	velocity.x = move_toward(velocity.x, deseo.x, frenado * delta)
	velocity.z = move_toward(velocity.z, deseo.z, frenado * delta)
	move_and_slide()
	_seguir_golpe(obj, delta)


## Decide a dónde caminar (m/s) y cuándo golpear/disparar. Para heredar.
func _decidir(obj: Node3D, _delta: float) -> Vector3:
	var s_obj := ComponenteSalud.de(obj)
	if s_obj and s_obj.muerto:
		cuerpo.guardia_objetivo = 0.0
		return Vector3.ZERO
	var d := (obj.global_position - global_position).slide(Vector3.UP)
	var dist := d.length()
	if dist > config.vista or dist < 0.01:
		cuerpo.guardia_objetivo = 0.0
		return Vector3.ZERO
	var dir := d / dist
	_voltear(dir)
	if config.dispara:
		_ve_t -= get_physics_process_delta_time()
		if _ve_t <= 0.0:
			_ve_t = 0.25
			_lo_ve = dist < config.alcance_disparo and _ve(obj)
		cuerpo.apunta = 1.0 if _lo_ve else 0.0
		if _lo_ve and _espera <= 0.0:
			_disparar(obj)
		# se acerca si está lejos o si algo le tapa el tiro
		if dist > config.distancia_preferida or (not _lo_ve and dist > config.alcance * 2.0):
			return dir * config.velocidad
		return Vector3.ZERO
	cuerpo.guardia_objetivo = 1.0 if dist < 4.0 else 0.0
	if dist > config.alcance * 0.85:
		return dir * config.velocidad
	if _espera <= 0.0 and _golpe_t < 0.0:
		_golpe_t = 0.0
		_golpe_pego = false
		_golpe_lado = 1 - _golpe_lado
		cuerpo.golpear(Andar.Golpe.JAB_DER if _golpe_lado == 0 else Andar.Golpe.JAB_IZQ, config.duracion_golpe)
		_espera = config.cadencia * _azar.randf_range(0.8, 1.25)
	return Vector3.ZERO


func _voltear(dir: Vector3) -> void:
	var angulo := atan2(-dir.x, -dir.z)
	_modelo.rotation.y = lerp_angle(_modelo.rotation.y, angulo, 1.0 - exp(-config.giro * get_physics_process_delta_time()))


func _seguir_golpe(obj: Node3D, delta: float) -> void:
	if _golpe_t < 0.0:
		return
	_golpe_t += delta
	if not _golpe_pego and _golpe_t >= config.duracion_golpe * config.momento_impacto:
		_golpe_pego = true
		if obj and obj.global_position.distance_to(global_position) <= config.alcance + 0.35:
			var s := ComponenteSalud.de(obj)
			if s:
				s.danar(config.dano, global_position, self)
				Sonido.efecto(SonidosCombate.comun().golpe, obj.global_position + Vector3.UP * 1.3, -2.0, _azar.randf_range(0.9, 1.1))
		else:
			Sonido.efecto(SonidosCombate.comun().aire, global_position + Vector3.UP * 1.3, -8.0, _azar.randf_range(0.9, 1.2))
	if _golpe_t >= config.duracion_golpe:
		_golpe_t = -1.0


func _pecho() -> Vector3:
	return global_position + Vector3.UP * 1.35


func _ve(obj: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(_pecho(), obj.global_position + Vector3.UP * 1.2)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return r.is_empty() or r.collider == obj or (obj is Jugador and r.collider == (obj as Jugador).carro)


func _disparar(obj: Node3D) -> void:
	_espera = config.cadencia_disparo * _azar.randf_range(0.85, 1.2)
	cuerpo.golpear(Andar.Golpe.DISPARO, 0.25)
	var boca: Vector3 = cuerpo.boca_pistola()
	var blanco := obj.global_position + Vector3.UP * 1.2
	var pega := _azar.randf() < config.punteria
	if not pega:
		blanco += Vector3(_azar.randf_range(-1.5, 1.5), _azar.randf_range(-0.5, 1.0), _azar.randf_range(-1.5, 1.5))
	var padre := get_parent()
	EfectosCombate.fogonazo(padre, boca, false)
	EfectosCombate.trazador(padre, boca, blanco)
	Sonido.efecto(SonidosCombate.comun().disparo, boca, -4.0, _azar.randf_range(0.95, 1.08))
	if pega:
		var s := ComponenteSalud.de(obj)
		if obj is Jugador and (obj as Jugador).carro:
			s = ComponenteSalud.de((obj as Jugador).carro)
		if s:
			s.danar(config.dano_disparo, global_position, self)


## Lo llama Combate al pegarle (dir = hacia dónde sale empujado).
func recibir_golpe(dir: Vector3, tumbar: bool, _arma: ConfigArma = null) -> void:
	if _muerto_t >= 0.0:
		return
	var plano := dir.slide(Vector3.UP).normalized()
	velocity += plano * config.empuje
	_aturdido = config.segundos_aturdido
	_golpe_t = -1.0
	if tumbar and _tumbado_t < 0.0:
		_tumbado_t = 0.0


func esta_muerto() -> bool:
	return _muerto_t >= 0.0


func _al_morir(_autor: Node) -> void:
	_muerto_t = 0.0
	cuerpo.guardia_objetivo = 0.0
	cuerpo.apunta = 0.0
	remove_from_group("combatientes")
	# que ya no estorbe ni lo pegue la cámara
	collision_layer = 0
	muerto.emit(self)
