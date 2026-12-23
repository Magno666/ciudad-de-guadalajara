extends Node
## Escena de prueba del combate (escenas/combate/PruebaCombate.tscn): el Mundo
## completo con TODO el combate prendido (puños, bate, pistola) y, solo aquí,
## EnemigoNPC de prueba. Sin argumentos es un arenero para jugar.
## Con pantalla (xvfb):
##   godot --path . res://escenas/combate/PruebaCombate.tscn -- --salida=/carpeta/combate [--modo=todo|punos|peleonero|enemigos|pistola|muerte|medir] [--seg=8]
## Fotos: <salida>_<fase>_N.png. Imprime estadísticas y el costo por cuadro
## (Combate y Peatones, µs). Restaura user://progreso.cfg al terminar.

const ENEMIGO := preload("res://escenas/combate/EnemigoNPC.tscn")
const TIRADOR := preload("res://recursos/combate/enemigo_tirador.tres")
const RUTA_PROGRESO := "user://progreso.cfg"

var _salida := ""
var _modo := "todo"
var _seg := 8.0
var _mundo: Node3D
var _c: Combate
var _j: Jugador
var _p: Node
var _b: Node
var _respaldo: PackedByteArray
var _habia_progreso := false
var _valores0 := {}
var _fallas: PackedStringArray = []
var _inicio := Vector3.ZERO


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--salida="):
			_salida = a.trim_prefix("--salida=")
		elif a.begins_with("--modo="):
			_modo = a.trim_prefix("--modo=")
		elif a.begins_with("--seg="):
			_seg = float(a.trim_prefix("--seg="))
	_mundo = get_parent().get_node("Mundo") if get_parent().has_node("Mundo") else get_node("Mundo")
	_c = _mundo.get_node("Combate")
	_j = _mundo.get_node("Jugador")
	_p = _mundo.get_node("Peatones")
	_b = _mundo.get_node_or_null("Busqueda")
	_c.activar(true, true)
	if _salida == "":
		# arenero: dos enemigos para practicar
		_engendrar(Vector3(6, 0, -6), null)
		_engendrar(Vector3(-6, 0, -8), TIRADOR)
		return
	_habia_progreso = FileAccess.file_exists(RUTA_PROGRESO)
	if _habia_progreso:
		_respaldo = FileAccess.get_file_as_bytes(RUTA_PROGRESO)
	_valores0 = Progreso.valores.duplicate()
	_correr.call_deferred()


func _engendrar(rel: Vector3, cfg: ConfigEnemigo) -> EnemigoNPC:
	var e: EnemigoNPC = ENEMIGO.instantiate()
	if cfg:
		e.config = cfg
	_mundo.add_child(e)
	e.global_position = _j.global_position + rel + Vector3.UP * 0.3
	return e


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg, true, false, true).timeout


var _n_foto := {}

func _foto(fase: String) -> void:
	await RenderingServer.frame_post_draw
	var n: int = _n_foto.get(fase, 0)
	_n_foto[fase] = n + 1
	var ruta := "%s_%s_%d.png" % [_salida, fase, n]
	get_viewport().get_texture().get_image().save_png(ruta)
	print("foto: ", ruta)


func _revisar(ok: bool, que: String) -> void:
	print(("OK    " if ok else "FALLA ") + que)
	if not ok:
		_fallas.append(que)


func _correr() -> void:
	Sonido.silenciar()
	# que la ciudad y los peatones se acomoden
	await _esperar(3.0)
	var fases := ["punos", "peleonero", "bate", "enemigos", "pistola", "muerte"] if _modo == "todo" else [_modo]
	_inicio = _j.global_position
	for f in fases:
		print("== fase ", f)
		if f != fases[0]:
			await _regresar()
		match f:
			"punos": await _fase_punos()
			"peleonero": await _fase_peleonero()
			"enemigos": await _fase_enemigos()
			"bate": await _fase_bate()
			"pistola": await _fase_pistola()
			"muerte": await _fase_muerte()
			"medir": await _fase_medir()
		await _esperar(0.5)
	print("stats: ", _c.stats)
	print("costo: combate %.0f us/cuadro, peatones %.0f us/cuadro, %d peatones, %d fps" % [_c.costo_us, _p.costo_us, _p.personas.size(), Engine.get_frames_per_second()])
	_terminar()


func _terminar() -> void:
	# regresar el progreso como estaba (archivo y valores en memoria)
	Progreso.valores = _valores0
	Progreso._pintar()
	if _habia_progreso:
		var f := FileAccess.open(RUTA_PROGRESO, FileAccess.WRITE)
		f.store_buffer(_respaldo)
		f.close()
	elif FileAccess.file_exists(RUTA_PROGRESO):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUTA_PROGRESO))
	Engine.time_scale = 1.0
	print("progreso restaurado: ", Progreso.valores)
	print("RESULTADO: ", "OK" if _fallas.is_empty() else "FALLAS " + str(_fallas))
	Sonido.silenciar()
	await _esperar(0.3)
	get_tree().quit(0 if _fallas.is_empty() else 1)


# ---------------------------------------------------------------- ayudas

## Pone al jugador a `dist` m de un peatón de pie (el más cercano), mirándolo,
## con la cámara de lado. Devuelve el peatón (o {}).
func _junto_a_peaton(dist: float, lado := 1.0) -> Dictionary:
	var mejor: Dictionary = {}
	var md := INF
	for i in 40:
		for p: Dictionary in _p.personas:
			if _p.tumbado(p) or p.has("control") or p.has("susto") or p.get("vida", 1.0) <= 0.0:
				continue
			var d: float = (p.pos as Vector3).distance_to(_j.global_position)
			if d < md:
				md = d
				mejor = p
		if not mejor.is_empty():
			break
		await _esperar(0.25)
	if mejor.is_empty():
		return mejor
	# quieto mientras se acomoda la toma
	mejor.control = 0.0
	var pos: Vector3 = mejor.pos
	var fin: Vector3 = mejor.fin
	var a_lo_largo := (fin - pos).slide(Vector3.UP).normalized()
	if a_lo_largo.length_squared() < 0.5:
		a_lo_largo = Vector3.FORWARD
	_j.global_position = pos - a_lo_largo * dist + Vector3.UP * 0.05
	_j.velocity = Vector3.ZERO
	var hacia := (pos - _j.global_position).slide(Vector3.UP).normalized()
	var yaw := atan2(-hacia.x, -hacia.z)
	_j.get_node("Modelo").rotation.y = yaw
	mejor.giro_huida = atan2(-hacia.x, -hacia.z)  # que lo mire de frente
	# cámara de lado (90°) y un poco arriba
	_c._pivote.rotation.y = yaw + lado * 1.25
	_c._inclinacion.rotation.x = deg_to_rad(-12)
	await _esperar(0.4)
	return mejor


func _soltar_quieto(p: Dictionary) -> void:
	p.erase("control")
	p.erase("giro_huida")


func _calor() -> float:
	return float(_b.get("calor")) if _b else 0.0


# ---------------------------------------------------------------- fases

func _fase_punos() -> void:
	_c.elegir_ranura(1)
	var p := await _junto_a_peaton(1.15)
	_revisar(not p.is_empty(), "hay un peatón para golpear")
	if p.is_empty():
		return
	var calor0 := _calor()
	var vida0: float = p.get("vida", _c.config.vida_peaton)
	_c.config.probabilidad_responder = 0.0
	_soltar_quieto(p)
	p.control = 0.0  # que no se vaya caminando entre golpes
	# combo jab, jab, patada: fotos a lo largo
	for golpe in 3:
		_c.atacar()
		for k in 3:
			await _esperar(_c.arma.duracion * 0.22)
			await _foto("punos")
	_soltar_quieto(p)
	await _esperar(0.25)
	await _foto("punos")
	var asustados := 0
	for q: Dictionary in _p.personas:
		if q.has("susto"):
			asustados += 1
	_revisar(float(p.get("vida", vida0)) < vida0, "el peatón perdió vida (%.0f → %.0f)" % [vida0, float(p.get("vida", vida0))])
	_revisar(_p.tumbado(p), "la patada lo tumbó")
	_revisar(_calor() > calor0, "subió el calor de búsqueda (%.2f → %.2f)" % [calor0, _calor()])
	print("  peatones huyendo: %d de %d" % [asustados, _p.personas.size()])
	await _esperar(1.2)
	await _foto("punos")  # huyendo


func _fase_peleonero() -> void:
	if _b:
		_b.forzar_estrellas(0)
	_c.salud.revivir()
	_c.elegir_ranura(1)
	var p := await _junto_a_peaton(1.1, -1.0)
	if p.is_empty():
		_revisar(false, "hay peatón para el peleonero")
		return
	_soltar_quieto(p)
	# sin "control" (si no, no se pone al tiro) pero sin caminar: con la máquina
	# cargada (1–2 fps) se alejaba más de un metro antes de que llegara el golpe
	var ritmo: float = p.get("ritmo", 1.0)
	p.ritmo = 0.0
	_c.config.probabilidad_responder = 1.0
	var pegados: Array = []
	_c.golpe_dado.connect(func(b: Variant, _d: float): pegados.append(b))
	_c.atacar()
	await _esperar(_c.arma.duracion + 0.05)
	var limite := Time.get_ticks_msec() + 3000
	while pegados.is_empty() and Time.get_ticks_msec() < limite:
		await get_tree().process_frame
	p.ritmo = ritmo
	_c.config.probabilidad_responder = 0.25
	if not pegados.is_empty() and pegados[0] is Dictionary:
		p = pegados[0]  # el golpe va al más cercano al frente: puede ser otro
	_revisar(p.has("control"), "el peatón golpeado se puso al tiro")
	var vida0 := _c.salud.vida
	for i in 6:
		await _esperar(0.35)
		await _foto("peleonero")
	_revisar(_c.salud.vida < vida0, "el peleonero le quitó vida al jugador (%.0f → %.0f)" % [vida0, _c.salud.vida])
	# noquearlo a puñetazos
	for i in 12:
		if p.get("vida", 1.0) <= 0.0:
			break
		_c.atacar()
		await _esperar(0.2)
	await _esperar(0.6)
	await _foto("peleonero")
	_revisar(float(p.get("vida", 1.0)) <= 0.0 or not p.has("control"), "el peleonero quedó noqueado o se fue")


func _fase_enemigos() -> void:
	if _b:
		_b.forzar_estrellas(0)
	_c.salud.revivir()
	_c.elegir_ranura(1)
	# lejos de los peatones no importa: se ponen junto al jugador
	# en dos direcciones sin nada en medio (paredes, carros)
	var libres := _direcciones_libres(5.5)
	var intentos := 0
	while libres.size() < 2 and intentos < 30:
		# buscar un lugar más abierto cerca
		intentos += 1
		var prueba := _inicio + Vector3(randf_range(-25, 25), 0, randf_range(-25, 25))
		prueba.y = _c._ciudad.altura_escena(prueba) + 1.0
		_j.global_position = prueba
		await get_tree().physics_frame
		libres = _direcciones_libres(5.5)
	await _esperar(0.3)
	_revisar(libres.size() >= 2, "hay espacio libre para los enemigos (%d direcciones)" % libres.size())
	if libres.size() < 2:
		libres = [Vector3.FORWARD, Vector3.BACK]
	var e1 := _engendrar(libres[0] * 3.5, null)
	var e2 := _engendrar(libres[libres.size() / 2] * 5.0, TIRADOR)
	var vida0 := _c.salud.vida
	var t := 0.0
	var fotos := 0
	while t < 22.0 and (is_instance_valid(e1) and not e1.esta_muerto() or is_instance_valid(e2) and not e2.esta_muerto()):
		# "piloto": encara al vivo más cercano, se acerca y golpea
		var obj: EnemigoNPC = null
		for e in [e1, e2]:
			if is_instance_valid(e) and not e.esta_muerto() and (obj == null or e.global_position.distance_to(_j.global_position) < obj.global_position.distance_to(_j.global_position)):
				obj = e
		if obj:
			var d := (obj.global_position - _j.global_position).slide(Vector3.UP)
			var yaw := atan2(-d.x, -d.z)
			_j.get_node("Modelo").rotation.y = yaw
			_c._pivote.rotation.y = lerp_angle(_c._pivote.rotation.y, yaw + 0.9, 0.2)
			if d.length() > 1.2:
				Input.action_press("mover_adelante")
				_c._pivote.rotation.y = yaw
			else:
				Input.action_release("mover_adelante")
				_c._pivote.rotation.y = yaw + 0.9
				_c.atacar()
		if _c.salud.vida < 35.0:
			Salud.curar(40.0)  # la "fonda" (API pública)
		await _esperar(0.2)
		t += 0.2
		if int(t * 5) % 10 == 0 and fotos < 8:
			fotos += 1
			await _foto("enemigos")
	Input.action_release("mover_adelante")
	await _foto("enemigos")
	_revisar(not is_instance_valid(e1) or e1.esta_muerto(), "murió el enemigo cuerpo a cuerpo")
	_revisar(not is_instance_valid(e2) or e2.esta_muerto(), "murió el enemigo tirador")
	_revisar(_c.stats.danio_recibido > 0.0, "los enemigos le pegaron al jugador (%.0f de daño en total)" % _c.stats.danio_recibido)
	print("  vida del jugador: %.0f (empezó con %.0f)" % [_c.salud.vida, vida0])


func _fase_pistola() -> void:
	if _b:
		_b.forzar_estrellas(0)
	_c.salud.revivir()
	_c.elegir_ranura(3)
	_revisar(_c.arma.id == "pistola", "sacó la pistola con la tecla 3")
	var p := await _junto_a_peaton(6.0)
	if p.is_empty():
		return
	_soltar_quieto(p)
	p.control = 0.0
	# cámara detrás del hombro apuntando al pecho del peatón
	var pecho: Vector3 = (p.pos as Vector3) + Vector3.UP * 1.25
	var d := (pecho - _j.global_position).slide(Vector3.UP)
	_c._pivote.rotation.y = atan2(-d.x, -d.z)
	_c.apuntar(true)
	await _esperar(0.6)
	await _apuntar_a(pecho)
	await _foto("pistola")
	var calor0 := _calor()
	var b0 := _c.balas("pistola")
	_c.atacar()
	await _foto("pistola")  # mismo cuadro: fogonazo y trazador
	await _esperar(0.12)
	await _foto("pistola")
	_revisar(_c.balas("pistola").x == b0.x - 1, "gastó una bala (%s → %s)" % [b0, _c.balas("pistola")])
	_revisar(_c.stats.tiros_acertados >= 1, "el tiro le dio al peatón")
	_revisar(_calor() > calor0, "disparar sube el calor")
	_soltar_quieto(p)
	# vaciar el cargador hacia un carro (humo) o al aire
	var carro: Node3D = null
	var estacionados := _mundo.get_node_or_null("Vehiculos")
	var md := 120.0
	for n in get_tree().get_nodes_in_group("vehiculos"):
		# uno estacionado (no patrulla ni del tránsito), parado en el piso
		if n is Carro and estacionados and estacionados.is_ancestor_of(n) and (n as Carro).linear_velocity.length() < 0.3:
			var dn := (n as Node3D).global_position.distance_to(_j.global_position)
			# y que se vea desde el jugador (si no, a veces escogía uno detrás
			# de un edificio y la prueba fallaba al azar)
			if dn < md and _se_ve(n as Node3D):
				md = dn
				carro = n
	if carro:
		# acercarse caminando (sin teletransportar: el piso de los cuadros manda)
		var t_ir := 0.0
		while (carro.global_position - _j.global_position).slide(Vector3.UP).length() > 7.0 and t_ir < 12.0:
			var dc := (carro.global_position - _j.global_position).slide(Vector3.UP)
			_c._pivote.rotation.y = atan2(-dc.x, -dc.z)
			Input.action_press("mover_adelante")
			await get_tree().physics_frame
			t_ir += get_physics_process_delta_time()
		Input.action_release("mover_adelante")
		await _esperar(0.4)
		await _apuntar_a(carro.global_position + Vector3.UP * 0.6)
	var disparos := 0
	var recargo := false
	while disparos < 24 and (_c.balas("pistola").x > 0 or _c._recargando > 0.0):
		while _c._cadencia_t > 0.0 or _c._recargando > 0.0:
			if _c._recargando > 0.0:
				recargo = true
			await get_tree().physics_frame
		_c.atacar()
		disparos += 1
		if disparos % 5 == 1:
			await _foto("pistola")
		await get_tree().physics_frame
	_revisar(recargo, "recarga sola al vaciar el cargador (%s)" % _c.balas("pistola"))
	if carro:
		var s := ComponenteSalud.de(carro)
		_revisar(s != null and s.vida < s.vida_max, "el carro recibió daño (%s)" % (str(s.vida) if s else "sin salud"))
		_revisar(carro.has_node("HumoCombate"), "el carro echa humo")
		await _esperar(1.0)
		await _foto("pistola")
	_c.apuntar(false)
	await _esperar(_c.arma.segundos_recarga)


func _fase_muerte() -> void:
	_c.apuntar(false)
	_c.elegir_ranura(1)
	_c.salud.revivir()
	if _b:
		_b.forzar_estrellas(2)
	Progreso.sumar("dinero", 1000, "prueba de combate")
	var dinero0 := Progreso.valor("dinero")
	var pos0 := _j.global_position
	_c._inclinacion.rotation.x = deg_to_rad(-20)
	var reaparecio := [""]
	_c.jugador_reaparecio.connect(func(n: String): reaparecio[0] = n)
	_c.salud.danar(500.0, _j.global_position + Vector3(1, 0, 0), null)
	_revisar(_c.muerto, "murió")
	await _esperar(0.4)
	await _foto("muerte")
	await _esperar(1.2)
	await _foto("muerte")
	var t := 0.0
	while reaparecio[0] == "" and t < 15.0:
		await _esperar(0.25)
		t += 0.25
	await _esperar(_c.config.segundos_negro + 0.3)
	await _foto("muerte")
	await _esperar(1.0)
	await _foto("muerte")
	_revisar(reaparecio[0] != "", "reapareció en «%s»" % reaparecio[0])
	_revisar(not _c.muerto and _c.salud.vida > 0.0, "revivió con vida")
	_revisar(Progreso.valor("dinero") < dinero0, "perdió dinero ($%d → $%d)" % [dinero0, Progreso.valor("dinero")])
	_revisar(_b == null or int(_b.get("estrellas")) == 0, "sin estrellas")
	_revisar(_j.global_position.distance_to(pos0) > 20.0, "lo movieron al hospital (%.0f m)" % _j.global_position.distance_to(pos0))
	_revisar(is_equal_approx(Engine.time_scale, 1.0), "el tiempo volvió a la normalidad")


## Costo por cuadro con 30 peatones: quietos vs. con medio barrio huyendo y
## peleoneros (los hooks del combate en peatones.gd).
func _fase_medir() -> void:
	_c.salud.resistencia = 0.0
	var t := 0.0
	while _p.personas.size() < _p.config.cantidad and t < 10.0:
		await _esperar(0.5)
		t += 0.5
	print("  peatones: %d" % _p.personas.size())
	var base := await _muestrear(_seg)
	_c.config.max_peleoneros = 3
	var golpeados := 0
	for p: Dictionary in _p.personas.duplicate():
		if golpeados < 3 and not _p.tumbado(p):
			_c._hacer_peleonero(p)
			golpeados += 1
	_p.asustar(_j.global_position, 200.0, _seg + 5.0, 4.0)
	var pelea := await _muestrear(_seg)
	print("MEDIR sin pelea : peatones %.0f us, combate %.0f us, fisica %.2f ms, fps %.0f" % base)
	print("MEDIR con pelea : peatones %.0f us, combate %.0f us, fisica %.2f ms, fps %.0f" % pelea)
	_c.salud.resistencia = 1.0


func _muestrear(seg: float) -> Array:
	var sp := 0.0
	var sc := 0.0
	var sf := 0.0
	var n := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await get_tree().physics_frame
		sp += _p.costo_us
		sc += _c.costo_us
		sf += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		n += 1
	n = maxi(n, 1)
	return [sp / n, sc / n, sf / n, Engine.get_frames_per_second()]


func _fase_bate() -> void:
	if _b:
		_b.forzar_estrellas(0)
	_c.salud.revivir()
	_c.elegir_ranura(2)
	_revisar(_c.arma.id == "bate", "sacó el bate con la tecla 2")
	var p := await _junto_a_peaton(1.5)
	if p.is_empty():
		return
	_soltar_quieto(p)
	p.control = 0.0
	var pegados: Array = []
	_c.golpe_dado.connect(func(b: Variant, _d: float): pegados.append(b))
	_c.atacar()
	for k in 5:
		await _esperar(_c.arma.duracion * 0.17)
		await _foto("bate")
	_soltar_quieto(p)
	await _esperar(0.5)
	await _foto("bate")
	_revisar(not pegados.is_empty() and pegados[0] is Dictionary and _p.tumbado(pegados[0]), "el batazo tumbó a un peatón")
	_c.elegir_ranura(1)


## Direcciones (8) en que no hay nada a `dist` m del pecho del jugador y hay piso.
func _direcciones_libres(dist: float) -> Array:
	var lista: Array = []
	var espacio := _j.get_world_3d().direct_space_state
	var pecho := _j.global_position + Vector3.UP * 1.0
	for i in 8:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0)
		var q := PhysicsRayQueryParameters3D.create(pecho, pecho + d * dist)
		q.exclude = [_j.get_rid()]
		if not espacio.intersect_ray(q).is_empty():
			continue
		var abajo := PhysicsRayQueryParameters3D.create(pecho + d * dist, pecho + d * dist + Vector3.DOWN * 3.0)
		if espacio.intersect_ray(abajo).is_empty():
			continue
		lista.append(d)
	return lista


## De regreso al punto de inicio (calle con banquetas y peatones) entre fases.
func _regresar() -> void:
	_j.global_position = _inicio + Vector3.UP * 0.3
	_j.velocity = Vector3.ZERO
	Input.action_release("mover_adelante")
	await _esperar(2.0)


## Gira la cámara para que el centro de la pantalla pase por `punto`.
func _apuntar_a(punto: Vector3) -> void:
	for i in 5:
		var cam := _c._camara
		var hacia := (punto - cam.global_position).normalized()
		var adelante := -cam.global_basis.z
		var dyaw := atan2(-hacia.x, -hacia.z) - atan2(-adelante.x, -adelante.z)
		_c._pivote.rotation.y += wrapf(dyaw, -PI, PI)
		_c._inclinacion.rotation.x += asin(clampf(hacia.y, -1, 1)) - asin(clampf(adelante.y, -1, 1))
		await _esperar(0.1)


## ¿Hay línea directa del pecho del jugador al carro (lo primero que toca el
## rayo es el carro)?
func _se_ve(carro: Node3D) -> bool:
	var desde := _j.global_position + Vector3.UP * 1.4
	var q := PhysicsRayQueryParameters3D.create(desde, carro.global_position + Vector3.UP * 0.6)
	q.exclude = [_j.get_rid()]
	var r := _j.get_world_3d().direct_space_state.intersect_ray(q)
	return r.is_empty() or r.collider == carro or carro.is_ancestor_of(r.collider)
