class_name PoliciaNPC
extends EnemigoNPC
## Policía a pie (lo crea PoliciasAPie, scripts/busqueda/policias.gd). Usa la
## interfaz pública de EnemigoNPC (Salud, recibir_golpe, _decidir):
## - Sin `dispara_ya`: te persigue y te pega (someterte); si vas en carro se
##   queda junto a la puerta (la búsqueda te baja si estás parado).
## - Con `dispara_ya`: pistola hitscan desde la boca del cañón con dispersión
##   que crece con la distancia (`dispersion_base` + `dispersion_por_m`·d
##   grados). Pega a lo que encuentre el rayo: a ti, a tu carro (Caos), a un
##   tanque de gas… Cada tiro hace ruido (pánico de peatones y tránsito).
## - `regresar()`: camina de vuelta a su patrulla y PoliciasAPie lo quita.

var dispara_ya := false
var regresando := false
var arma: ConfigArma
var patrulla: Node3D
var caos: Node                        ## nodo Caos de Mundo (daño a carros, pánico) o null
var dispersion_base := 2.0            ## grados
var dispersion_por_m := 0.16
var dano_carro := 9.0
var tiros := 0
var aciertos := 0


func _ready() -> void:
	super()
	add_to_group("policias")


## Pistola o puños (según las estrellas; lo pone PoliciasAPie).
func poner_disparo(si: bool) -> void:
	if si == dispara_ya:
		return
	dispara_ya = si
	config.dispara = si
	cuerpo.arma = Andar.Arma.PISTOLA if si else Andar.Arma.NADA
	if not si:
		cuerpo.apunta = 0.0


func regresar() -> void:
	regresando = true
	cuerpo.apunta = 0.0
	cuerpo.guardia_objetivo = 0.0


func _decidir(obj: Node3D, delta: float) -> Vector3:
	if regresando:
		if not is_instance_valid(patrulla):
			return Vector3.ZERO
		var d := (patrulla.global_position - global_position).slide(Vector3.UP)
		if d.length() < 2.5:
			return Vector3.ZERO
		_voltear(d.normalized())
		return d.normalized() * config.velocidad
	# a golpes con el jugador en su carro: a la puerta y esperar
	if not dispara_ya and obj is Jugador and (obj as Jugador).carro:
		var c := (obj as Jugador).carro
		var dc := c.distancia_a(global_position)
		var hacia := (c.global_position - global_position).slide(Vector3.UP)
		cuerpo.guardia_objetivo = 1.0 if dc < 4.0 else 0.0
		if hacia.length_squared() > 0.01:
			_voltear(hacia.normalized())
		return hacia.normalized() * config.velocidad if dc > 1.2 else Vector3.ZERO
	return super(obj, delta)


## ¿Lo ve? Como EnemigoNPC, pero sin que lo tapen su patrulla ni sus compañeros.
func _ve(obj: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(_pecho(), obj.global_position + Vector3.UP * 1.2)
	var fuera: Array[RID] = [get_rid()]
	if is_instance_valid(patrulla) and patrulla is CollisionObject3D:
		fuera.append((patrulla as CollisionObject3D).get_rid())
	for n in get_tree().get_nodes_in_group("policias"):
		if n != self and n is CollisionObject3D:
			fuera.append((n as CollisionObject3D).get_rid())
	q.exclude = fuera
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return r.is_empty() or r.collider == obj or (obj is Jugador and r.collider == (obj as Jugador).carro)


func _disparar(obj: Node3D) -> void:
	_espera = config.cadencia_disparo * _azar.randf_range(0.85, 1.2)
	cuerpo.golpear(Andar.Golpe.DISPARO, 0.25)
	tiros += 1
	var boca: Vector3 = cuerpo.boca_pistola()
	var blanco := obj.global_position + Vector3.UP * 1.15
	var jug := obj as Jugador
	if jug and jug.carro:
		blanco = jug.carro.global_position + Vector3.UP * jug.carro.mitad.y
	var dist := boca.distance_to(blanco)
	var disp := deg_to_rad(dispersion_base + dispersion_por_m * dist)
	var dir := (blanco - boca).normalized()
	var lado := dir.cross(Vector3.UP)
	lado = lado.normalized() if lado.length_squared() > 0.001 else Vector3.RIGHT
	dir = dir.rotated(lado, _azar.randf_range(-disp, disp) * 0.6).rotated(Vector3.UP, _azar.randf_range(-disp, disp))
	var alcance := arma.alcance_disparo if arma else config.alcance_disparo * 2.0
	var hasta := boca + dir * alcance
	var q := PhysicsRayQueryParameters3D.create(boca, hasta)
	var fuera: Array[RID] = [get_rid()]
	if is_instance_valid(patrulla) and patrulla is CollisionObject3D:
		fuera.append((patrulla as CollisionObject3D).get_rid())
	for n in get_tree().get_nodes_in_group("policias"):
		if n != self and n is CollisionObject3D:
			fuera.append((n as CollisionObject3D).get_rid())
	q.exclude = fuera
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var punto := hasta
	if not r.is_empty():
		punto = r.position
		var col: Object = r.collider
		if col is Carro:
			if (col as Carro) == (jug.carro if jug else null):
				aciertos += 1
			if is_instance_valid(caos) and caos.has_method("danar_carro"):
				caos.danar_carro(col, dano_carro, self, punto)
			else:
				var sc := ComponenteSalud.de(col as Node)
				if sc:
					sc.danar(dano_carro, global_position, self)
		elif col is Node:
			var s := ComponenteSalud.de(col as Node)
			if s and not col.is_in_group("policias"):
				if col == obj:
					aciertos += 1
				s.danar(config.dano_disparo, global_position, self)
	var padre := get_parent()
	EfectosCombate.fogonazo(padre, boca, true)
	EfectosCombate.trazador(padre, boca, punto, 0.03, 0.08)
	if not r.is_empty():
		EfectosCombate.impacto(padre, punto)
	Sonido.efecto(SonidosCombate.comun().disparo, boca, -2.0, _azar.randf_range(0.92, 1.08))
	if is_instance_valid(caos) and caos.has_method("ruido_disparo"):
		caos.ruido_disparo(boca, self)
