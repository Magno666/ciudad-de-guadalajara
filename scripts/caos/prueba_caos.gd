extends Node
## Prueba del caos con el juego corriendo (la crea caos.gd con --caos-prueba):
##   godot res://escenas/Mundo.tscn -- --caos-prueba=/ruta/caos [--modo=explosion|choque|policia|panico|medir|todo] [--estrellas=3] [--seg=40]
## Modos:
##  explosion  tres carros en fila junto a la banqueta y peatones cerca: al
##             primero se le baja la vida (humo), se descompone (fuego) y
##             explota; la onda encadena a los otros dos y tumba peatones.
##             Fotos *_exp_1_humo, _2_fuego, _3_explosion, _4_cadena, _5_cascaron.
##  choque     el jugador maneja un carro (ya golpeado) contra otro a toda
##             velocidad: el choque daña a los dos, se descompone, arde y explota
##             con el jugador adentro (TE FUNARON). Fotos *_choque_N.
##  policia    estrellas forzadas (--estrellas, 3 por defecto) a pie: las patrullas
##             llegan, los policías se bajan y disparan. Fotos *_pol_N. Con 4+
##             pone un retén, con 5 sale la Tropa.
##  panico     una balacera y una explosión en la calle: peatones huyendo, al
##             piso, tránsito frenando y conductores que abandonan su carro.
##  medir      cadena de 5 carros: tiempo de cuadro/física antes y durante.
## Imprime "RESULTADO: OK" o las fallas. Restaura user://progreso.cfg al final.

const RUTA_PROGRESO := "user://progreso.cfg"
const CARRO := preload("res://escenas/vehiculos/Carro.tscn")

var _ruta := "/tmp/caos"
var _modo := "explosion"
var _estrellas := 3
var _seg := 40.0
var _caos: Caos
var _mundo: Node3D
var _j: Jugador
var _p: Node
var _t: Node
var _b: Node
var _cam: Camera3D
var _fallas: PackedStringArray = []
var _respaldo: PackedByteArray
var _habia_progreso := false
var _valores0 := {}
var _explosiones: Array = []          ## [tiempo, pos]
var _reloj := 0.0
var _fis_ms := 0.0
var _fis_n := 0
var _proc_ms := 0.0
var _proc_max := 0.0
var _proc_n := 0


func _ready() -> void:
	_caos = get_parent()
	_mundo = _caos.get_parent()
	_j = _mundo.get_node("Jugador")
	_p = _mundo.get_node_or_null("Peatones")
	_t = _mundo.get_node_or_null("Transito")
	_b = _mundo.get_node_or_null("Busqueda")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--caos-prueba="):
			_ruta = a.trim_prefix("--caos-prueba=")
		elif a.begins_with("--modo="):
			_modo = a.trim_prefix("--modo=")
		elif a.begins_with("--estrellas="):
			_estrellas = int(a.trim_prefix("--estrellas="))
		elif a.begins_with("--seg="):
			_seg = float(a.trim_prefix("--seg="))
	_habia_progreso = FileAccess.file_exists(RUTA_PROGRESO)
	if _habia_progreso:
		_respaldo = FileAccess.get_file_as_bytes(RUTA_PROGRESO)
	_valores0 = Progreso.valores.duplicate()
	_caos.exploto.connect(func(pos: Vector3, _pot: float): _explosiones.append([_reloj, pos]))
	_correr.call_deferred()


var _cuadros := []                    ## [reloj, ms del cuadro completo]
var _t_prev := 0


func _process(delta: float) -> void:
	_reloj += delta
	var ahora := Time.get_ticks_usec()
	if _t_prev > 0:
		_cuadros.append([_reloj, (ahora - _t_prev) / 1000.0])
		if _cuadros.size() > 4000:
			_cuadros.pop_front()
	_t_prev = ahora
	var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_proc_ms += ms
	_proc_max = maxf(_proc_max, ms)
	_proc_n += 1


func _physics_process(_d: float) -> void:
	_fis_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_fis_n += 1


func _medidas(reset := true) -> Dictionary:
	var r := {"fisica_ms": _fis_ms / maxf(_fis_n, 1), "proceso_ms": _proc_ms / maxf(_proc_n, 1),
		"proceso_max_ms": _proc_max, "fps": Engine.get_frames_per_second(),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objetos": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"caos_us": _caos.costo_us}
	if reset:
		_fis_ms = 0.0
		_fis_n = 0
		_proc_ms = 0.0
		_proc_max = 0.0
		_proc_n = 0
	return r


func _foto(sufijo: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _ruta + "_" + sufijo + ".png"
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _revisar(ok: bool, que: String) -> void:
	print("  %s %s" % ["bien" if ok else "FALLA", que])
	if not ok:
		_fallas.append(que)


func _camara(desde: Vector3, hacia: Vector3) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900.0
		_cam.fov = 70.0
		add_child(_cam)
	_cam.global_position = desde
	_cam.look_at(hacia)
	_cam.make_current()


func _accion(nombre: String, si: bool) -> void:
	if si:
		Input.action_press(nombre)
	else:
		Input.action_release(nombre)


func _correr() -> void:
	await _esperar(3.0)
	print("caos prueba: modo=%s jugador=%s" % [_modo, _j.global_position])
	# los sonidos sintetizados, para oírlos/medirlos fuera del juego
	var snd := SonidosCaos.comun()
	snd.estruendo.save_to_wav(_ruta + "_estruendo.wav")
	snd.grito.save_to_wav(_ruta + "_grito.wav")
	match _modo:
		"choque":
			await _choque()
		"policia":
			await _policia()
		"panico":
			await _panico()
		"medir":
			await _medir()
		"todo":
			await _explosion()
			await _panico()
		_:
			await _explosion()
	print("stats caos: %s" % _caos.stats)
	if _fallas.is_empty():
		print("RESULTADO: OK")
	else:
		print("RESULTADO: FALLA %s" % ", ".join(_fallas))
	_terminar()


func _terminar() -> void:
	Progreso.valores = _valores0
	if _habia_progreso:
		var f := FileAccess.open(RUTA_PROGRESO, FileAccess.WRITE)
		f.store_buffer(_respaldo)
		f.close()
	elif FileAccess.file_exists(RUTA_PROGRESO):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RUTA_PROGRESO))
	var s := get_node_or_null("/root/Sonido")
	if s and s.has_method("silenciar"):
		s.silenciar()
	await _esperar(0.3)
	get_tree().quit()


# ---------------------------------------------------------------- ayudas

## El carro estacionado más cercano al jugador.
func _estacionado() -> Carro:
	var mejor: Carro = null
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c.get_parent().name != "Vehiculos" or not c.visible:
			continue
		if mejor == null or c.global_position.distance_to(_j.global_position) < mejor.global_position.distance_to(_j.global_position):
			mejor = c
	return mejor


## Carro estacionado con la calle libre `largo` m enfrente (como prueba_busqueda).
func _carro_libre(largo: float) -> Carro:
	var lista := get_tree().get_nodes_in_group("vehiculos").filter(func(n): return n is Carro and n.get_parent().name == "Vehiculos")
	lista.sort_custom(func(x, y): return x.global_position.distance_to(_j.global_position) < y.global_position.distance_to(_j.global_position))
	for c: Carro in lista:
		var ini := c.global_position + Vector3.UP * 0.7
		var rayo := PhysicsRayQueryParameters3D.create(ini, ini - c.global_basis.z * largo)
		rayo.exclude = [c.get_rid()]
		if c.get_world_3d().direct_space_state.intersect_ray(rayo).is_empty():
			return c
	return null


## Un carro nuevo con la misma orientación que `ref`, a `dz` m sobre su eje.
func _carro_junto(ref: Carro, dz: float, modelo := "sedan") -> Carro:
	var c: Carro = CARRO.instantiate()
	c.modelo = load("res://escenas/vehiculos/modelos/%s.tscn" % modelo)
	c.name = "CarroPrueba%d" % get_tree().get_nodes_in_group("vehiculos").size()
	_mundo.get_node("Vehiculos").add_child(c)
	c.global_transform = Transform3D(ref.global_basis, ref.global_transform * Vector3(0, 0.25, dz))
	return c


## Trae `n` peatones a unos metros de `pos` (sobre la banqueta de enfrente del carro).
func _peatones_cerca(pos: Vector3, lado: Vector3, n: int) -> int:
	if _p == null:
		return 0
	var k := 0
	for p: Dictionary in _p.personas:
		if k >= n:
			break
		if _p.tumbado(p) or p.has("control"):
			continue
		var q := pos + lado * (2.2 + 0.4 * k) + lado.cross(Vector3.UP) * (k * 1.6 - n * 0.8)
		p.pos = q
		p.inicio = q
		p.fin = q + lado.cross(Vector3.UP) * 30.0
		p.erase("despues")
		p.erase("susto")
		k += 1
	_p._todo = true
	return k


func _tumbados() -> int:
	var n := 0
	if _p:
		for p: Dictionary in _p.personas:
			if _p.tumbado(p):
				n += 1
	return n


func _asustados() -> int:
	var n := 0
	if _p:
		for p: Dictionary in _p.personas:
			if p.has("susto"):
				n += 1
	return n


# ---------------------------------------------------------------- explosión

func _explosion() -> void:
	var a := _estacionado()
	if a == null:
		_revisar(false, "hay un carro estacionado")
		return
	var b := _carro_junto(a, a.mitad.z * 2.0 + 1.2, "compacto")
	var c := _carro_junto(a, -(a.mitad.z * 2.0 + 1.4), "taxi")
	await _esperar(0.8)
	var lado_banqueta := a.global_basis.x  # hacia +x del carro (puede ser la calle; los peatones solo se dibujan)
	# la banqueta queda del lado donde está la guarnición: el lado más cercano a una franja de banqueta
	var hacia_j := (_j.global_position - a.global_position).slide(Vector3.UP).normalized()
	if hacia_j.dot(lado_banqueta) < 0.0:
		lado_banqueta = -lado_banqueta
	var traidos := _peatones_cerca(a.global_position, lado_banqueta, 6)
	print("explosion: A=%s B=%s C=%s peatones traídos=%d" % [a.name, b.name, c.name, traidos])
	var centro := a.global_position
	# a lo largo de la calle (los carros estacionados van paralelos a ella): de lado
	# la cámara puede quedar dentro de una casa
	var vista := centro + a.global_basis.z * 17.0 + lado_banqueta * 3.0 + Vector3.UP * 8.0
	_camara(vista, centro + Vector3.UP * 0.8)
	# balazos (sin pasar por Combate: daño directo)
	_caos.danar_carro(a, _caos.config.vida_carro * 0.6, null, a.global_position)
	await _esperar(1.5)
	await _foto("exp_1_humo")
	var s := ComponenteSalud.de(a)
	_revisar(s != null and a.get_node_or_null("HumoCombate") != null, "humo con vida baja (%.0f)" % (s.vida if s else -1.0))
	_caos.danar_carro(a, 999.0, null, a.global_position)
	_revisar(a.descompuesto and a.get_node_or_null("FuegoCaos") != null, "A descompuesto y con fuego")
	a.acelerador = 1.0
	await _esperar(1.2)
	_revisar(absf(a.velocidad_kmh) < 2.0, "descompuesto no acelera (%.1f km/h con acelerador 1)" % a.velocidad_kmh)
	a.acelerador = 0.0
	await _foto("exp_2_fuego")
	var n0 := _explosiones.size()
	var t_lim := _reloj + _caos.config.segundos_fuego_max + 2.0
	while _explosiones.size() == n0 and _reloj < t_lim:
		await get_tree().process_frame
	_revisar(_explosiones.size() > n0, "A explotó")
	var tumbados0 := _tumbados()
	await _esperar(0.06)
	await _foto("exp_3_explosion")
	await _esperar(0.12)
	print("  tras la 1ª explosión: tumbados=%d (antes %d) vB=%.1f vC=%.1f vidaB=%.0f vidaC=%.0f" % [_tumbados(), tumbados0,
		b.linear_velocity.length(), c.linear_velocity.length(), _vida(b), _vida(c)])
	_revisar(_tumbados() > 0, "peatones tumbados por la onda")
	_revisar(b.descompuesto or c.descompuesto, "la onda descompuso a otro carro (cadena)")
	await _foto("exp_3b_onda")
	t_lim = _reloj + _caos.config.segundos_cadena_max + 2.0
	while _explosiones.size() < n0 + 3 and _reloj < t_lim:
		await get_tree().process_frame
	await _esperar(0.08)
	await _foto("exp_4_cadena")
	_revisar(_explosiones.size() >= n0 + 3, "cadena: %d explosiones" % (_explosiones.size() - n0))
	await _esperar(3.0)
	_camara(centro + a.global_basis.z * 10.0 + lado_banqueta * 2.0 + Vector3.UP * 5.0, centro)
	await _foto("exp_5_cascaron")
	_revisar(int(a.get_meta("caos_estado", 0)) == 2, "A quedó en cascarón")
	print("  asustados=%d tumbados=%d stats=%s" % [_asustados(), _tumbados(), _caos.stats])
	# tanques de gas: los pone Caos al arrancar; uno más aquí, y un balazo lo revienta
	print("  tanques puestos al arrancar: %d" % _caos.tanques.size())
	_revisar(_caos.tanques.size() > 0, "hay tanques de gas junto a la banqueta")
	var t_pos := centro + lado_banqueta * 3.2 + a.global_basis.z * 9.0
	var tanque := _caos.crear_tanque(t_pos)
	var tanque2 := _caos.crear_tanque(t_pos + a.global_basis.z * 0.8)
	_camara(t_pos - a.global_basis.z * 9.0 - lado_banqueta * 4.0 + Vector3.UP * 4.0, t_pos + Vector3.UP * 0.5)
	await _esperar(1.0)
	await _foto("exp_6_tanques")
	var n1 := _explosiones.size()
	ComponenteSalud.de(tanque).danar(40.0, t_pos, _j)   # como un balazo del jugador
	t_lim = _reloj + 3.0
	while _explosiones.size() < n1 + 2 and _reloj < t_lim:
		await get_tree().process_frame
	await _esperar(0.05)
	await _foto("exp_7_tanque_explota")
	_revisar(_explosiones.size() >= n1 + 2 and not is_instance_valid(tanque2), "el tanque baleado explotó y reventó al de junto")


func _vida(c: Node) -> float:
	var s := ComponenteSalud.de(c)
	return s.vida if s else -1.0


# ---------------------------------------------------------------- choque

func _choque() -> void:
	var a := _carro_libre(48.0)
	if a == null:
		_revisar(false, "hay un carro estacionado con la calle libre enfrente")
		return
	# un obstáculo pesado 45 m adelante (otra pickup), y A ya golpeado
	var b := _carro_junto(a, -45.0, "pickup")
	await _esperar(0.6)
	b.freno_mano = true
	_caos.danar_carro(a, _caos.config.vida_carro * 0.55, null, a.global_position)
	a.subir(_j)
	var vida0 := _vida(a)
	var choques0: int = _caos.stats.choques
	var t := 0.0
	var foto := false
	var v_max := 0.0
	while t < 12.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var pego := _vida(a) < vida0 - 0.5
		v_max = maxf(v_max, a.velocidad_kmh)
		_accion("mover_adelante", not pego)
		var dz := (b.global_position - a.global_position).length()
		if not foto and dz < 18.0:
			foto = true
			await _foto("choque_1_antes")
		if pego:
			break
	_accion("mover_adelante", false)
	print("choque: v antes=%.0f km/h, ahora %.0f; vida A %.0f -> %.0f, vida B %.0f, choques=%d, último=%s" % [v_max, a.velocidad_kmh, vida0, _vida(a), _vida(b), _caos.stats.choques - choques0, _caos.ultimo_choque])
	_revisar(_caos.stats.choques > choques0, "el choque se detectó")
	_revisar(_vida(a) < vida0, "el choque le quitó vida a A")
	await _esperar(0.4)
	await _foto("choque_2_golpe")
	if not a.descompuesto:
		_caos.danar_carro(a, 999.0, null, a.global_position)  # que arda para probar el TE FUNARON
	await _esperar(1.0)
	await _foto("choque_3_fuego")
	var n0 := _explosiones.size()
	var t_lim := _reloj + _caos.config.segundos_fuego_max + 2.0
	while _explosiones.size() == n0 and _reloj < t_lim:
		await get_tree().process_frame
	await _esperar(0.1)
	await _foto("choque_4_explota")
	var s := ComponenteSalud.de(_j)
	_revisar(s != null and s.muerto, "el jugador adentro murió (TE FUNARON)")
	_revisar(_j.carro == null, "lo bajaron del carro")
	await _esperar(1.5)
	await _foto("choque_5_funaron")
	await _esperar(4.0)


# ---------------------------------------------------------------- policía

func _policia() -> void:
	var s := ComponenteSalud.de(_j)
	if s:
		s.resistencia = 0.25   # aguantar más para ver la balacera
	var pol: PoliciasAPie = _b.get_node("PoliciasAPie")
	# que no lo agarren (multa) parado junto a la patrulla antes de ver la balacera
	var atrapar0: float = _b.config.segundos_atrapar
	_b.config.segundos_atrapar = 9999.0
	_b.forzar_estrellas(_estrellas)
	var t := 0.0
	var fotos := 0
	var reten := false
	var tropa_vista := false
	var hubo_tropa := false
	var tiros := 0
	var vida0 := s.vida if s else 0.0
	while t < _seg:
		await _esperar(0.5)
		t += 0.5
		if _b.estrellas < _estrellas and not (s and s.muerto):
			_b.forzar_estrellas(_estrellas)   # que no se escape ni lo agarren antes de ver la balacera
		tiros = pol.stats.get("tiros", 0)
		var aciertos: int = pol.stats.get("aciertos", 0)
		for p in pol.policias():
			if is_instance_valid(p):
				tiros += p.tiros
				aciertos += p.aciertos
		for p in _b.patrullas():
			hubo_tropa = hubo_tropa or p.tropa
			if p.tropa and not tropa_vista and p.carro.global_position.distance_to(_j.global_position) < 35.0:
				tropa_vista = true
				_camara(p.carro.global_position + p.carro.global_basis.x * 8.0 + Vector3.UP * 11.0, p.carro.global_position)
				await _esperar(0.05)
				await _foto("pol_tropa")
		if int(t * 2) % 4 == 0:
			var e: Dictionary = _b.estadisticas()
			print("t=%.0f estrellas=%d patrullas=%d tropa=%d a_pie=%d retenes=%d tiros=%d aciertos=%d vida=%.0f caos=%s pol_us=%.0f" % [
				t, e.estrellas, e.patrullas, e.tropa, e.a_pie, e.retenes, tiros, aciertos, s.vida if s else -1.0, _caos.stats.panicos, pol.costo_us])
		if _estrellas >= _b.config.estrellas_retenes and not reten and t > 3.0:
			reten = pol.poner_reten(_j.global_position)
			if reten:
				var r: Dictionary = pol._retenes[0]
				var rp: Vector3 = r.pos
				_camara(rp + (_j.global_position - rp).slide(Vector3.UP).normalized() * 14.0 + Vector3.UP * 24.0, rp)
				await _esperar(0.3)
				await _foto("pol_reten")
		if pol.cantidad() > 0 and fotos < 4 and (tiros > 0 or not pol.disparan()):
			var mas_cerca: Node3D = null
			for p in pol.policias():
				if is_instance_valid(p) and (mas_cerca == null or p.global_position.distance_to(_j.global_position) < mas_cerca.global_position.distance_to(_j.global_position)):
					mas_cerca = p
			if mas_cerca:
				var dir := (mas_cerca.global_position - _j.global_position).slide(Vector3.UP)
				var medio := _j.global_position + dir * 0.5 + Vector3.UP * 1.1
				var lado := dir.normalized().cross(Vector3.UP) * (1.0 if fotos % 2 == 0 else -1.0)
				_camara(medio + lado * maxf(dir.length() * 0.9, 5.0) - dir.normalized() * 1.5 + Vector3.UP * 1.2, medio)
				# la foto justo después de un tiro (el trazador vive 0.06 s)
				var t_tiro := 0
				var antes := tiros
				while t_tiro < 60:
					await get_tree().process_frame
					t_tiro += 1
					var ahora: int = pol.stats.get("tiros", 0)
					for p in pol.policias():
						if is_instance_valid(p):
							ahora += p.tiros
					if ahora > antes:
						break
				await _foto("pol_%d" % fotos)
				fotos += 1
		if fotos >= 4 and (not (_estrellas >= 4) or reten) and t > 20.0:
			break
	var e2: Dictionary = _b.estadisticas()
	print("policia: estrellas=%d bajados=%d tiros=%d vida %.0f -> %.0f stats=%s" % [e2.estrellas, pol.stats.bajados, tiros, vida0, s.vida if s else -1.0, pol.stats])
	_revisar(pol.stats.bajados > 0, "los policías se bajaron de la patrulla")
	if _estrellas >= _b.config.estrellas_disparan:
		_revisar(tiros > 0 or (s and s.vida < vida0), "dispararon")
	if _estrellas >= _b.config.estrellas_retenes:
		_revisar(pol.stats.retenes > 0, "hubo retén")
	if _estrellas >= _b.config.estrellas_tropa:
		_revisar(hubo_tropa, "salió la Tropa")
	if s:
		s.resistencia = 1.0
	_b.config.segundos_atrapar = atrapar0


# ---------------------------------------------------------------- pánico

func _panico() -> void:
	await _esperar(2.0)
	# junto a un carro del tránsito (los que andan con física: a < radio_fisica del jugador)
	var c := _transito_cercano(false)
	if c:
		_j.global_position = c.global_position + c.global_basis.x * 7.0 + Vector3.UP * 1.0
		_j.velocity = Vector3.ZERO
		await _esperar(3.0)
		c = _transito_cercano(true)
	var st0: Dictionary = _t.estadisticas() if _t else {}
	var pos := (c.global_position - c.global_basis.z * 14.0) if c else _j.global_position + Vector3(10, 0, 0)
	print("panico: tránsito %s, explosión en %s (jugador %s)" % [st0, pos, _j.global_position])
	var v_antes := _vel_transito(pos)
	_camara(pos + Vector3.UP * 20.0 + Vector3(0, 0, 14), pos)
	await _foto("pan_0_antes")
	var asustados0 := _asustados()
	# balazos junto al carro de tránsito: para la foto todos los cercanos abandonan
	# (en el juego, probabilidad_abandonar_disparo)
	var prob0 := _caos.config.probabilidad_abandonar_disparo
	_caos.config.probabilidad_abandonar_disparo = 1.0
	var tiro := (c.global_position + c.global_basis.x * 5.0) if c else _j.global_position
	_caos.ruido_disparo(tiro + Vector3.UP * 1.3, _j)
	_caos.config.probabilidad_abandonar_disparo = prob0
	await _esperar(0.3)
	var asustados_tiro := _asustados()
	_camara(tiro + Vector3.UP * 7.0 + c.global_basis.z * 9.0 if c else tiro + Vector3.UP * 8.0, tiro)
	await _esperar(0.5)
	await _foto("pan_0b_abandonan")
	_camara(pos + Vector3.UP * 20.0 + Vector3(0, 0, 14), pos)
	_caos.explotar(pos + Vector3.UP * 0.6, 1.0, null)
	await _esperar(0.15)
	await _foto("pan_1_explosion")
	await _esperar(1.0)
	await _foto("pan_1_huyen")
	_camara(pos + Vector3.UP * 20.0 + Vector3(0, 0, 14), pos)
	await _esperar(1.5)
	var v_despues := _vel_transito(pos)
	await _foto("pan_2_frenan")
	var st1: Dictionary = _t.estadisticas() if _t else {}
	print("  asustados %d -> %d (tiro) -> %d; tirados=%d gritos=%d abandonados=%d testigos=%d; tránsito cerca v media %.1f -> %.1f km/h, parados %s -> %s" % [
		asustados0, asustados_tiro, _asustados(), _caos.stats.tirados, _caos.stats.gritos, _caos.stats.abandonados,
		_caos.stats.testigos, v_antes, v_despues, st0.get("parados", -1), st1.get("parados", -1)])
	_revisar(asustados_tiro > asustados0 or _caos.stats.tirados > 0, "peatones en pánico por el disparo")
	_revisar(_caos.stats.panicos >= 2, "pánico registrado")
	if _t and v_antes > 3.0:
		_revisar(v_despues < v_antes * 0.5, "el tránsito cercano frenó (%.1f -> %.1f km/h)" % [v_antes, v_despues])
	elif _t:
		print("  (no había tránsito andando cerca para medir el frenado)")


func _transito_cercano(con_fisica: bool) -> Carro:
	var mejor: Carro = null
	if _t:
		for ia in _t.activos():
			if con_fisica and not ia.fisica:
				continue
			if mejor == null or ia.carro.global_position.distance_to(_j.global_position) < mejor.global_position.distance_to(_j.global_position):
				mejor = ia.carro
	return mejor


## Velocidad media (km/h) del tránsito (activo) a menos de 50 m de `pos`.
func _vel_transito(pos: Vector3) -> float:
	var suma := 0.0
	var n := 0
	if _t:
		for ia in _t.activos():
			if ia.carro.global_position.distance_to(pos) < 50.0:
				suma += absf(ia.v) * 3.6
				n += 1
	return suma / maxf(n, 1)


# ---------------------------------------------------------------- medir

func _medir() -> void:
	var a := _estacionado()
	if a == null:
		_revisar(false, "hay un carro estacionado")
		return
	var carros: Array[Carro] = [a]
	for i in 4:
		carros.append(_carro_junto(a, -(i + 1) * (a.mitad.z * 2.0 + 1.0), ["sedan", "compacto", "taxi", "pickup"][i]))
	_camara(a.global_position + a.global_basis.x * 22.0 - a.global_basis.z * 10.0 + Vector3.UP * 10.0, carros[2].global_position)
	await _esperar(2.0)
	_medidas()
	await _esperar(3.0)
	var antes := _medidas()
	print("medir antes: %s" % antes)
	_caos.danar_carro(a, 999.0)
	var n0 := _explosiones.size()
	var t_lim := _reloj + 20.0

	var dc_max := 0.0
	var empezo := false
	var foto := false
	while _explosiones.size() < n0 + 5 and _reloj < t_lim:
		await get_tree().process_frame
		if not empezo and _explosiones.size() > n0:
			empezo = true
			_medidas()   # la mecha del primero no cuenta: desde la 1ª explosión
		if empezo:
			dc_max = maxf(dc_max, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if not foto and _explosiones.size() >= n0 + 3:
			foto = true
			await _foto("medir_cadena")   # ojo: guardar la foto da el pico de la 3ª explosión
	await _esperar(2.5)
	var durante := _medidas()
	durante.draw_calls_max = dc_max
	print("medir: de la 1ª explosión a 2.5 s después de la última")
	print("medir cadena (%d explosiones, máx. simultáneas %d, esperas %d): %s" % [_explosiones.size() - n0,
		_caos.stats.max_simultaneas, _caos.stats.esperas, durante])
	print("COSTO_CADENA_5: antes proceso=%.2f ms fisica=%.2f ms fps=%d dc=%d | durante (2.5 s tras la última) proceso=%.2f ms (máx %.2f) fisica=%.2f ms fps=%d dc_max=%d caos=%.0f µs" % [
		antes.proceso_ms, antes.fisica_ms, antes.fps, antes.draw_calls, durante.proceso_ms, durante.proceso_max_ms, durante.fisica_ms, durante.fps, dc_max, durante.caos_us])
	# pico: el cuadro más largo en los 0.3 s después de cada explosión, contra la mediana de antes
	var base := []
	for f in _cuadros:
		if f[0] < _explosiones[n0][0] - 0.5:
			base.append(f[1])
	base.sort()
	var mediana: float = base[base.size() / 2] if not base.is_empty() else 0.0
	var picos := []
	for k in range(n0, _explosiones.size()):
		var t0: float = _explosiones[k][0]
		var m := 0.0
		for f in _cuadros:
			if f[0] >= t0 and f[0] < t0 + 0.3:
				m = maxf(m, f[1])
		picos.append("%.0f" % m)
	print("PICOS por explosión (ms del cuadro más largo en 0.3 s; mediana antes %.0f ms): %s" % [mediana, ", ".join(picos)])
	_revisar(_explosiones.size() - n0 >= 5, "explotaron los 5")
	_revisar(_caos.stats.max_simultaneas <= _caos.config.max_explosiones, "tope de explosiones simultáneas")
