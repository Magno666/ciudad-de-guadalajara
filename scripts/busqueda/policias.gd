class_name PoliciasAPie
extends Node3D
## Policías a pie y retenes (hijo "PoliciasAPie" de Busqueda). Por nivel de
## estrellas (todo en ConfigBusqueda, grupos "Policías a pie", "Retenes",
## "Tropa"):
## - 1+: cuando una patrulla llega casi parada cerca de ti, se bajan
##   `policias_por_patrulla` (la Tropa, `policias_por_tropa`). Con menos de
##   `estrellas_disparan` te persiguen a pie y te pegan; si te dejan con menos
##   de `vida_arresto` te arrestan (Busqueda.arrestar). Si vas en carro y te
##   detienes junto a ellos, te bajan (la regla de "te agarran" de la búsqueda).
## - `estrellas_disparan`+: disparan (PoliciaNPC, pistola con dispersión).
##   `policia_dispara_en_mundo` lo apaga en modos sin "combate".
## - `estrellas_retenes`+: un retén (dos patrullas atravesadas en una calle
##   adelante de ti, con policías que disparan).
## Al acabarse la búsqueda (o si te alejas en carro) regresan a la patrulla y
## desaparecen; la patrulla vuelve a perseguir.

var busqueda: Busqueda
var costo_us := 0.0
var stats := {"bajados": 0, "retenes": 0, "arrestos_golpes": 0, "muertos": 0, "tiros": 0, "aciertos": 0}

var _lista: Array[PoliciaNPC] = []
var _retenes: Array[Dictionary] = []   ## {carros: Array[Carro], pos: Vector3}
var _reten_t := 0.0
var _creados := 0
var _azar := RandomNumberGenerator.new()
var _caos: Node


func _ready() -> void:
	_azar.randomize()
	busqueda._ciudad.origen_movido.connect(_recorrer)
	_caos = busqueda.get_parent().get_node_or_null("Caos")


func _config() -> ConfigBusqueda:
	return busqueda.config


## ¿Disparan ya? (estrellas y el interruptor para modos sin combate).
func disparan() -> bool:
	var cfg := _config()
	if busqueda.estrellas < cfg.estrellas_disparan:
		return false
	if cfg.policia_dispara_en_mundo:
		return true
	var modo := get_node_or_null("/root/Modo")
	return modo != null and modo.has_method("tiene") and modo.tiene("combate")


func cantidad() -> int:
	return _lista.size()


func retenes() -> int:
	return _retenes.size()


func policias() -> Array[PoliciaNPC]:
	return _lista


## ¿Algún policía a pie (vivo) a menos de `dist` de `pos`?
func cerca(pos: Vector3, dist: float) -> bool:
	for p in _lista:
		if not p.esta_muerto() and not p.regresando and p.global_position.distance_to(pos) < dist:
			return true
	return false


## ¿Te ve algún policía a pie? (cerca: no se tira rayo, ya lo hace su IA).
func te_ven(pos: Vector3) -> bool:
	return cerca(pos, 30.0)


## Quita a los policías de esa patrulla (la búsqueda la recicló).
func quitar_de(carro: Node3D) -> void:
	for p in _lista.duplicate():
		if p.patrulla == carro:
			_quitar(p)


# ---------------------------------------------------------------- ciclo

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var cfg := _config()
	var est := busqueda.estrellas
	var yo := busqueda._objetivo()
	var jug := busqueda._jugador
	var dispara := disparan()
	# se bajan de las patrullas que llegan cerca y casi paradas
	if cfg.policias_a_pie and est > 0:
		for p in busqueda.patrullas():
			if p.a_pie or p.retirada >= 0.0 or _lista.size() >= cfg.max_policias:
				continue
			if p.carro.distancia_a(yo) > cfg.distancia_bajarse or absf(p.carro.velocidad_kmh) > cfg.velocidad_bajarse:
				continue
			var tu_parado := jug.carro == null or absf(jug.carro.velocidad_kmh) < cfg.velocidad_parado * 2.0
			if dispara or tu_parado:
				_bajar(p)
	# cada policía: pistola o puños; regresar
	# Primero se sacan los liberados por índice: erase() de un objeto ya
	# liberado en un Array tipado truena en release (ver transito.gd _mantener).
	for i in range(_lista.size() - 1, -1, -1):
		if not is_instance_valid(_lista[i]):
			_lista.remove_at(i)
	for pol in _lista.duplicate():
		if pol.esta_muerto():
			continue
		pol.poner_disparo(dispara)
		var d: float = pol.global_position.distance_to(yo)
		if est == 0 or (jug.carro != null and d > cfg.distancia_regresar):
			if not pol.regresando:
				pol.regresar()
		elif pol.regresando and d < cfg.distancia_regresar * 0.6:
			pol.regresando = false   # volviste: otra vez tras de ti
		if pol.regresando:
			var llego: bool = not is_instance_valid(pol.patrulla) or pol.global_position.distance_to(pol.patrulla.global_position) < 3.5
			if (llego or d > 150.0) and (not busqueda._a_la_vista(pol.global_position) or llego):
				_quitar(pol)
	# patrullas sin nadie afuera: otra vez a perseguir
	for p in busqueda.patrullas():
		if p.a_pie and not _tiene(p.carro):
			p.a_pie = false
	# a golpes: con poca vida te arrestan
	if est > 0 and not dispara:
		var s := ComponenteSalud.de(jug)
		if s and not s.muerto and s.fraccion() < cfg.vida_arresto and cerca(jug.global_position, 3.0):
			stats.arrestos_golpes += 1
			busqueda.arrestar()
	_retenes_ciclo(delta, yo)
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


func _tiene(carro: Node3D) -> bool:
	for pol in _lista:
		if is_instance_valid(pol) and pol.patrulla == carro and not pol.esta_muerto():
			return true
	return false


func _bajar(p: Busqueda.Patrulla) -> void:
	var cfg := _config()
	p.a_pie = true
	var n := cfg.policias_por_tropa if p.tropa else cfg.policias_por_patrulla
	n = mini(n, cfg.max_policias - _lista.size())
	var base := p.carro.lugar_para_bajar()
	var largo := p.carro.global_basis.z.slide(Vector3.UP).normalized()
	for i in n:
		var pos := base + largo * ((i - (n - 1) * 0.5) * 1.3)
		_crear(pos, p.carro, p.tropa)
	stats.bajados += n


func _crear(pos: Vector3, carro: Node3D, tropa: bool) -> PoliciaNPC:
	var cfg := _config()
	var pol := PoliciaNPC.new()
	var base: ConfigEnemigo = cfg.config_tropa if tropa and cfg.config_tropa else cfg.config_policia
	pol.config = base.duplicate() if base else ConfigEnemigo.new()
	pol.config.dispara = false
	pol.objetivo = busqueda._jugador
	pol.arma = cfg.arma_policia
	pol.patrulla = carro
	pol.caos = _caos
	pol.dispersion_base = cfg.dispersion_base
	pol.dispersion_por_m = cfg.dispersion_por_m
	pol.dano_carro = cfg.dano_disparo_carro
	pol.name = "Policia%d" % _creados
	_creados += 1
	busqueda.get_parent().add_child(pol)
	pol.global_position = pos + Vector3.UP * 0.1
	pol.salud.dano_recibido.connect(_al_danar_policia)
	pol.salud.murio.connect(_al_morir_policia)
	pol.tree_exiting.connect(func():
		_lista.erase(pol)
		stats.tiros += pol.tiros
		stats.aciertos += pol.aciertos)
	_lista.append(pol)
	return pol


func _quitar(pol: Variant) -> void:
	if is_instance_valid(pol):
		_lista.erase(pol)
		(pol as PoliciaNPC).queue_free()
	else:
		# liberado: nunca pasarlo a erase() de un Array tipado (truena en release)
		for i in range(_lista.size() - 1, -1, -1):
			if not is_instance_valid(_lista[i]):
				_lista.remove_at(i)


func _al_danar_policia(_n: float, _origen: Vector3, autor: Node) -> void:
	if autor == busqueda._jugador:
		busqueda.sumar_calor(_config().calor_golpe_policia, "golpe_policia")


func _al_morir_policia(autor: Node) -> void:
	stats.muertos += 1
	if autor == busqueda._jugador:
		busqueda.sumar_calor(_config().calor_matar_policia, "matar_policia")


func _recorrer(d: Vector3) -> void:
	for pol in _lista:
		if is_instance_valid(pol):
			pol.global_position -= d
	for r in _retenes:
		r.pos -= d


# ---------------------------------------------------------------- retenes

func _retenes_ciclo(delta: float, yo: Vector3) -> void:
	var cfg := _config()
	for r in _retenes.duplicate():
		var vivos := false
		for c in r.carros:
			if is_instance_valid(c):
				vivos = true
		var lejos := (r.pos as Vector3).distance_to(yo) > cfg.radio_quitar_reten
		if not vivos or lejos or (busqueda.estrellas < cfg.estrellas_retenes and not busqueda._a_la_vista(r.pos)):
			_quitar_reten(r)
	if busqueda.estrellas < cfg.estrellas_retenes or _retenes.size() >= cfg.retenes_max:
		return
	_reten_t -= delta
	if _reten_t > 0.0:
		return
	_reten_t = cfg.intervalo_reten
	poner_reten(yo)


## Pone un retén en una calle adelante de `yo` (hacia donde vas). Público para pruebas.
func poner_reten(yo: Vector3) -> bool:
	var cfg := _config()
	var ciudad := busqueda._ciudad
	var org := Vector2(ciudad.origen.x, ciudad.origen.z)
	var yo_real := Vector2(yo.x, yo.z) + org
	var vj := busqueda._velocidad_jugador()
	var fw := Vector2(vj.x, vj.z)
	if fw.length() < 2.0:
		var cam := get_viewport().get_camera_3d()
		var f := (-cam.global_basis.z) if cam else Vector3.FORWARD
		fw = Vector2(f.x, f.z)
	fw = fw.normalized()
	var mejor: Array = []
	var mejor_s := -INF
	for _i in 40:
		var lugar := busqueda._red.lugar_al_azar(yo_real, cfg.distancia_reten_min, cfg.distancia_reten_max, _azar)
		if lugar.is_empty():
			continue
		var s := ((lugar[0] as Vector2) - yo_real).normalized().dot(fw)
		if s > mejor_s:
			mejor_s = s
			mejor = lugar
	if mejor.is_empty() or mejor_s < 0.5:
		return false
	var q: Vector2 = mejor[0]
	var dir: Vector2 = mejor[1]
	if not busqueda._lugar_libre(Vector3(q.x - org.x, yo.y, q.y - org.y)):
		return false
	var n := Vector2(-dir.y, dir.x)
	var carros: Array[Carro] = []
	var hacia_ti := (yo_real - q).normalized()
	for lado in [-1.0, 1.0]:
		var c: Carro = Busqueda.ESCENA_CARRO.instantiate()
		c.modelo = cfg.modelo
		c.config = cfg.config_carro
		c.name = "Reten%d" % _creados
		_creados += 1
		add_child(c)
		# atravesada: el largo del carro sobre el ancho de la calle, punta con punta
		var qq: Vector2 = q + n * lado * (c.mitad.z + cfg.separacion_reten * 0.5)
		c.global_transform = RutaCarrera.sobre_piso(qq, n * lado, cfg.altura_aparicion, org)
		c.freno_mano = true
		var roja := busqueda._torreta(c, cfg.torreta_separacion)
		var azul := busqueda._torreta(c, -cfg.torreta_separacion)
		roja.material_override = busqueda._mat[0]
		azul.material_override = busqueda._mat[2]
		carros.append(c)
	var centro := Vector3(q.x - org.x, Relieve.altura(q.x, q.y), q.y - org.y)
	_retenes.append({"carros": carros, "pos": centro})
	stats.retenes += 1
	# policías del lado de donde vienes
	for i in cfg.policias_por_reten:
		if _lista.size() >= cfg.max_policias:
			break
		var c := carros[i % carros.size()]
		var p2 := Vector2(c.global_position.x, c.global_position.z) + org + hacia_ti * 2.2
		var pos := Vector3(p2.x - org.x, c.global_position.y + 0.3, p2.y - org.y)
		_crear(pos, c, false)
	return true


func _quitar_reten(r: Dictionary) -> void:
	_retenes.erase(r)
	for c in r.carros:
		if is_instance_valid(c):
			quitar_de(c)
			if (c as Carro).conductor == null and int(c.get_meta("caos_estado", 0)) == 0:
				c.queue_free()


## Caos: un carro del retén se descompuso (va a explotar); el cascarón lo
## borra Caos (carro_destruido no se implementa: queue_free normal).
func carro_descompuesto(_c: Carro) -> void:
	pass
