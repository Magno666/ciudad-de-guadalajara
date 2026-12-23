extends Node
## Prueba de las misiones con el juego corriendo (la crea scripts/misiones/misiones.gd):
##   xvfb-run -a godot --path . res://escenas/Mundo.tscn -- --misiones-prueba=/ruta/misiones [--solo=0|1|2]
## Juega solas las tres misiones: va al marcador, aprieta la acción, avanza los
## diálogos (uno con «saltar»), deja que un critico lo interrumpa y luego los
## corre, recoge las reliquias, llega en carro, corre la reta (PilotoCarrera
## apretando el Input) y escapa de la patrulla manejando por la ruta.
## Fotos: *_marcador, *_dialogo, *_objetivo, *_criticos, *_cumplida, *_rango,
## *_reliquia, *_carrera, *_escapar, *_fallida…
## No deja rastro: deshace lo que sumó a Progreso, usa user://misiones_prueba.cfg
## y regresa user://carreras.cfg como estaba.

const ARCHIVO_PRUEBA := "user://misiones_prueba.cfg"
const CARRERAS_CFG := "user://carreras.cfg"

var _base := "/tmp/misiones"
var _solo := -1
## --nuevas[=id,id…]: juega las misiones nuevas (2026-12-20) por id, en el modo cargado.
var _nuevas := PackedStringArray()
var _con_nuevas := false
const NUEVAS := ["historias_primer_dia", "catedra_minerva", "tour_5_febrero", "persecucion_lopez_mateos",
	"mision_privada", "historias_reparto_mercado", "carrera_huentitan", "historias_carrera_huentitan"]
var _deltas := {}
var _carreras_antes: PackedByteArray
var _carreras_existia := false
var _misiones_antes := ""
var _rango_subio := ""
var _foto_rango := ""            ## último rango fotografiado
var _resultados := []
var m: Misiones


func _ready() -> void:
	m = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--misiones-prueba="):
			_base = a.trim_prefix("--misiones-prueba=")
		elif a.begins_with("--solo="):
			_solo = int(a.trim_prefix("--solo="))
		elif a == "--nuevas" or a.begins_with("--nuevas="):
			_con_nuevas = true
			_nuevas = PackedStringArray(NUEVAS) if a == "--nuevas" else a.trim_prefix("--nuevas=").split(",", false)
	m.config = m.config.duplicate()
	m.config.archivo = ARCHIVO_PRUEBA
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVO_PRUEBA))
	m._hechas = ConfigFile.new()
	_carreras_existia = FileAccess.file_exists(CARRERAS_CFG)
	if _carreras_existia:
		_carreras_antes = FileAccess.get_file_as_bytes(CARRERAS_CFG)
	if FileAccess.file_exists("user://misiones.cfg"):
		_misiones_antes = FileAccess.get_file_as_string("user://misiones.cfg")
	Progreso.cambio.connect(func(k: String, _v: int, d: int, _m: String) -> void: _deltas[k] = int(_deltas.get(k, 0)) + d)
	if Progreso.rango:
		Progreso.rango.rango_subio.connect(func(_i: int, nombre: String) -> void: _rango_subio = nombre)
	_correr.call_deferred()


func _salir(codigo := 0) -> void:
	m.fallar("fin de la prueba")
	await _esperar(0.2)
	var c := ConfigFile.new()
	if c.load(Progreso.RUTA) == OK:
		for k in _deltas:
			c.set_value("progreso", k, int(c.get_value("progreso", k, 0)) - int(_deltas[k]))
		c.save(Progreso.RUTA)
	if _carreras_existia:
		var f := FileAccess.open(CARRERAS_CFG, FileAccess.WRITE)
		f.store_buffer(_carreras_antes)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CARRERAS_CFG))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVO_PRUEBA))
	var ahora := FileAccess.get_file_as_string("user://misiones.cfg") if FileAccess.file_exists("user://misiones.cfg") else ""
	print("prueba misiones: progreso restaurado (la prueba sumó %s); misiones.cfg intacto=%s" % [_deltas, ahora == _misiones_antes])
	print("prueba misiones: RESULTADOS %s" % [_resultados])
	# en la web quit() no avisa a la página: esta línea cierra la corrida de la lap
	# (herramientas/pruebas_web/pruebas_web.js busca «: OK n / FALLA m» al final)
	var ok := 0
	for r: String in _resultados:
		if r.contains(": OK"):
			ok += 1
	print("prueba misiones: OK %d / FALLA %d" % [ok, _resultados.size() - ok])
	# web (lap): quit() no pone FIN.txt; se cierra la corrida a mano (como prueba_tren.gd)
	if OS.has_feature("web"):
		await get_tree().create_timer(14.0).timeout
		JavaScriptBridge.eval("window.__kvFin && window.__kvFin('el juego terminó (prueba_misiones)', %d)" % (0 if ok == _resultados.size() else 1))
		await get_tree().create_timer(4.0).timeout
	get_tree().quit(codigo)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var r := "%s_%s.png" % [_base, nombre]
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _accion(nombre: String) -> void:
	for presionada in [true, false]:
		var ev := InputEventAction.new()
		ev.action = nombre
		ev.pressed = presionada
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _jugador() -> Jugador:
	return m.jugador


## Lleva al jugador (o su carro) a la posición real `p`.
func _llevar(p: Vector3, mirar_a := Vector3.INF, esperar_carga := true) -> void:
	var escena := m.ciudad.a_escena(Vector3(p.x, Relieve.altura(p.x, p.z), p.z))
	var j := _jugador()
	if j.carro:
		var dir := Vector3(0, 0, -1)
		if mirar_a.is_finite():
			dir = Vector3(mirar_a.x - p.x, 0, mirar_a.z - p.z).normalized()
		j.carro.linear_velocity = Vector3.ZERO
		j.carro.angular_velocity = Vector3.ZERO
		var tr := Transform3D(Basis.looking_at(dir, Vector3.UP), escena + Vector3.UP * 0.3)
		j.carro.global_transform = tr
		# un carro que ya anda en el mundo a veces no se deja mover con solo el nodo (ver carreras.gd)
		PhysicsServer3D.body_set_state(j.carro.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, tr)
	else:
		j.global_position = escena + Vector3.UP * 0.6
		j.velocity = Vector3.ZERO
	m.ciudad.cargar_ya(m.ciudad.a_escena(Vector3(p.x, 0.0, p.z)))
	if not esperar_carga:
		await _esperar(0.3)
		return
	var t := 0.0
	while m.ciudad.cuadros_pendientes() > 0 and t < 15.0:
		await _esperar(0.25)
		t += 0.25
	# en la web la Ciudad pausa el árbol («Cargando la ciudad…») hasta que bajan los
	# cuadros; los timers de la prueba sí corren en pausa: hay que esperarla
	await _esperar(0.6)   # la Ciudad se da cuenta del cuadro que falta unos cuadros después
	t = 0.0
	while (get_tree().paused or m.ciudad.cuadros_pendientes() > 0) and t < 150.0:
		await _esperar(0.25)
		t += 0.25
	if t > 0.0:
		print("prueba misiones: esperó %.1f s a que cargara la ciudad" % t)
	await get_tree().process_frame


## Gira la cámara del jugador a pie hacia el punto real `p`.
func _mirar_a(p: Vector3) -> void:
	var yo := m.posicion_real()
	if _jugador().carro == null:
		# un poco de lado: que el muñeco no tape lo que se quiere ver
		_jugador().get_node("PivoteCamara").rotation.y = atan2(-(p.x - yo.x), -(p.z - yo.z)) + 0.35
	await _esperar(0.2)


func _avanzar_dialogo(foto := "", saltar := false) -> void:
	var t := 0.0
	while not m.dialogo.abierto and t < 3.0:
		await _esperar(0.1)
		t += 0.1
	var lineas := 0
	while m.dialogo.abierto and lineas < 20:
		await _esperar(0.9)
		if foto != "" and lineas == 0:
			await _foto(foto)
		if saltar:
			print("prueba misiones: salta el diálogo (%s)" % m.config.tecla_saltar)
			await _accion(Misiones.SALTAR)
			break
		print("  diálogo: %s: %s" % [m.dialogo._nombre.text, m.dialogo._texto.text])
		if not m.dialogo.linea_completa():
			await _accion(Misiones.ACCION)   # completa la línea
			await _esperar(0.2)
		await _accion(Misiones.ACCION)       # pasa a la que sigue
		lineas += 1
	await _esperar(0.3)


func _empezar(mision: Mision, nombre: String) -> bool:
	if Progreso.valor("fama") < mision.fama_minima:
		Progreso.sumar("fama", mision.fama_minima - Progreso.valor("fama"), "prueba: requisito")
	await _llevar(mision.inicio + Vector3(1.5, 0, 1.0))
	await _esperar(1.0)
	var te := 0.0
	while not m._al_alcance and te < 40.0:
		await _esperar(0.5)
		te += 0.5
	print("prueba misiones: junto a «%s»: cercana=%s al_alcance=%s panel='%s / %s'" % [mision.titulo,
		m._cercana.titulo if m._cercana else "-", m._al_alcance, m._p_titulo.text, m._p_objetivo.text])
	await _foto(nombre + "_marcador")
	await _accion(Misiones.ACCION)
	await _esperar(0.6)
	if m.activa != mision:
		print("prueba misiones: «%s» NO empezó" % mision.titulo)
		_resultados.append("%s: no empezó" % mision.id)
		return false
	return true


func _esperar_paso(tipo: String, limite := 10.0) -> bool:
	var t := 0.0
	while (m.paso == null or m.paso.tipo != tipo) and t < limite:
		await _esperar(0.1)
		t += 0.1
	return m.paso != null and m.paso.tipo == tipo


## Espera el letrero grande y toma foto (y la del rango si subió).
func _final(nombre: String, mision: Mision) -> void:
	var t := 0.0
	while not m._grande.visible and t < 15.0:
		await _esperar(0.1)
		t += 0.1
	await _esperar(0.5)
	var texto := m._grande.text
	print("prueba misiones: «%s» → %s / %s; fama=%d rango=%s" % [mision.titulo, texto, m._grande_sub.text,
		Progreso.valor("fama"), Progreso.rango.rangos.nombre(Progreso.rango.indice) if Progreso.rango else "-"])
	await _foto(nombre + ("_cumplida" if texto == "MISIÓN CUMPLIDA" else "_fallida"))
	if _rango_subio != "" and _rango_subio != _foto_rango:
		_foto_rango = _rango_subio
		print("prueba misiones: subió de rango a «%s»" % _rango_subio)
		await _foto(nombre + "_rango")
	_resultados.append("%s: %s (hecha=%s)" % [mision.id, texto, m.hecha(mision)])
	await _esperar(m.config.segundos_resultado)


func _correr() -> void:
	# fotos más limpias: sin la ventanita de «¿Dónde está streameando?» (arranca sola a los 6 s)
	await _esperar(6.5)
	var streaming := m.get_parent().get_node_or_null("Streaming")
	if streaming and streaming.estado != "apagado":
		streaming.desactivar()
	if _con_nuevas:
		await _correr_nuevas()
		await _salir()
		return
	var lista := m.config.misiones
	if _solo < 0 or _solo == 0:
		await _catedra(lista[0])
	if _solo < 0 or _solo == 1:
		await _reliquias(lista[1])
	if _solo < 0 or _solo == 2:
		await _reta(lista[2])
	await _salir()


# ---------------------------------------------------------------- 1

func _catedra(mision: Mision) -> void:
	if not await _empezar(mision, "catedra"):
		return
	await _foto("catedra_titulo")
	await _avanzar_dialogo("catedra_dialogo")
	if not await _esperar_paso("ir_a"):
		_resultados.append("catedra: no llegó a ir_a")
		return
	await _mirar_a(m.paso.lugar)
	await _foto("catedra_objetivo")
	print("prueba misiones: objetivo='%s' extra='%s' flecha=%s" % [m._p_objetivo.text, m._p_extra.text, m._flecha.visible])
	var lugar := mision.pasos[1].lugar
	await _llevar(lugar + Vector3(11, 0, 0))
	if not await _esperar_paso("esperar_en_lugar"):
		_resultados.append("catedra: no llegó a esperar_en_lugar")
		return
	var t := 0.0
	var foto_criticos := false
	var foto_conteo := false
	while m.paso and m.paso.tipo == "esperar_en_lugar" and t < 150.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var yo := m.posicion_real()
		var cerca := INF
		var hacia := Vector2.ZERO
		for h in m._criticos:
			if h["huye"] < 0.0:
				var n: Node3D = h["nodo"]
				var dh := Vector2(n.position.x - yo.x, n.position.z - yo.z)
				if dh.length() < cerca:
					cerca = dh.length()
					hacia = dh
		if not foto_criticos and cerca < 9.0:
			foto_criticos = true
			# la cámara del jugador hacia el critico
			_jugador().get_node("PivoteCamara").rotation.y = atan2(-hacia.x, -hacia.y)
			await _esperar(0.15)
			await _foto("catedra_criticos")
		# el primero lo deja llegar (para ver que reinicia el conteo); a los demás los corre
		if m.interrupciones > 0 and cerca < m.paso.criticos_radio_rebatir - 0.5:
			await _accion(Misiones.ACCION)
		if not foto_conteo and m.interrupciones > 0 and m.conteo > 12.0:
			foto_conteo = true
			await _foto("catedra_conteo")
	print("prueba misiones: cátedra en %.1f s, interrupciones=%d rebatidos=%d" % [t, m.interrupciones, m.rebatidos])
	await _avanzar_dialogo("catedra_dialogo2")
	await _final("catedra", mision)


# ---------------------------------------------------------------- 2

func _reliquias(mision: Mision) -> void:
	if not await _empezar(mision, "reliquias"):
		return
	await _avanzar_dialogo("reliquias_dialogo")
	var k := 0
	while m.activa == mision and k < 3:
		if not await _esperar_paso("recoger"):
			break
		var p := m.paso
		await _llevar(p.lugar + Vector3(7, 0, 5))
		await _esperar(1.0)
		await _mirar_a(p.lugar)
		print("prueba misiones: reliquia %d objetivo='%s' extra='%s'" % [k + 1, m._p_objetivo.text, m._p_extra.text])
		await _foto("reliquias_reliquia%d" % (k + 1))
		await _llevar(p.lugar + Vector3(1, 0, 0))
		await _esperar(0.5)
		k += 1
		# el segundo diálogo lo salta con la tecla de saltar
		await _avanzar_dialogo("", k == 2)
	await _final("reliquias", mision)


# ---------------------------------------------------------------- 3

func _reta(mision: Mision) -> void:
	var carreras := m.carreras
	if not await _empezar(mision, "reta"):
		return
	await _avanzar_dialogo("reta_dialogo")
	if not await _esperar_paso("llegar_en_carro"):
		return
	var p := m.paso
	# a pie no cuenta
	await _llevar(p.lugar)
	await _esperar(1.0)
	print("prueba misiones: a pie en el parque: paso=%s extra='%s'" % [m.paso.tipo, m._p_extra.text])
	await _foto("reta_a_pie")
	# un carro junto al parque, sobre la ruta
	var base: RutaCarrera = p.ruta if p.ruta else mision.pasos[4].ruta
	var s_c := base.largo() - 30.0
	var q := base.punto_en(s_c)
	var dq := base.direccion_en(s_c)
	var carro: Carro = Carreras.CARRO.instantiate()
	carro.modelo = load("res://escenas/vehiculos/modelos/taxi.tscn")
	m.get_parent().add_child(carro)
	carro.global_transform = RutaCarrera.sobre_piso(q, dq, 0.15, Vector2(m.ciudad.origen.x, m.ciudad.origen.z))
	_jugador().global_position = carro.global_position + carro.global_basis.x * -2.2
	await _esperar(0.6)
	carro.subir(_jugador())
	await _esperar(1.0)
	print("prueba misiones: ¿en el carro? %s" % (_jugador().carro == carro))
	await _llevar(Vector3(p.lugar.x, 0, p.lugar.z) - Vector3(dq.x, 0, dq.y) * 4.0, Vector3(p.lugar.x, 0, p.lugar.z) + Vector3(dq.x, 0, dq.y) * 30.0)
	await _esperar(0.5)
	print("prueba misiones: en carro en el parque: paso=%s dist=%.1f" % [m.paso.tipo if m.paso else "-", m._distancia(p.lugar)])
	await _avanzar_dialogo("reta_dialogo2")
	if not await _esperar_paso("ir_a"):
		return
	await _foto("reta_objetivo")
	var s0 := 6.0
	var p0 := base.punto_en(s0)
	var d0 := base.direccion_en(s0)
	await _llevar(Vector3(p0.x, 0, p0.y), Vector3(p0.x + d0.x * 20.0, 0, p0.y + d0.y * 20.0))
	await _esperar(0.3)
	print("prueba misiones: en la salida: dist=%.1f carro=%s paso=%s real=%s" % [m._distancia(Vector3(p0.x, 0, p0.y)), _jugador().carro != null,
		m.paso.tipo if m.paso else "-", m.posicion_real()])
	if not await _esperar_paso("carrera"):
		print("prueba misiones: no llegó a la carrera; dist a la salida=%.1f" % m._distancia(m.paso.lugar))
		return
	var t := 0.0
	while carreras.estado == Carreras.Estado.LIBRE and t < 5.0:
		await _esperar(0.1)
		t += 0.1
	print("prueba misiones: carrera «%s» estado=%s largo=%.0f controles=%s" % [carreras.ruta.nombre if carreras.ruta else "-",
		carreras.estado, carreras.ruta.largo() if carreras.ruta else 0.0, carreras.ruta.controles if carreras.ruta else []])
	await _esperar(1.0)
	await _foto("reta_cuenta")
	var r := carreras.ruta
	var piloto := PilotoCarrera.new(carro, r, carreras.config, carreras.s_jugador, 0.15, 1.0)
	piloto.por_input = true
	var foto_carrera := false
	while carreras.estado != Carreras.Estado.LIBRE and carreras.tiempo < 240.0:
		await get_tree().physics_frame
		var corriendo := carreras.estado == Carreras.Estado.CORRIENDO
		piloto.s = carreras.s_jugador
		if m.busqueda and m.busqueda.estrellas > 0 and m.paso and m.paso.tipo == "carrera":
			# el piloto de la prueba choca y atropella: aquí se prueba la ruta, no a la policía
			print("  (prueba: se quitan %d estrellas que sacó el piloto)" % m.busqueda.estrellas)
			m.busqueda.forzar_estrellas(0)
		# ni choques: el piloto de prueba se estrella en calles angostas y el carro explota
		for quien: Node in [carro, _jugador()]:
			var salud := ComponenteSalud.de(quien) if is_instance_valid(quien) else null
			if salud and not salud.muerto and salud.vida < salud.vida_max:
				salud.sanar(salud.vida_max)
		piloto.paso(get_physics_process_delta_time(), Vector2(m.ciudad.origen.x, m.ciudad.origen.z), carreras.s_jugador, carro.global_position, corriendo)
		if corriendo and not foto_carrera and carreras.tiempo > 6.0:
			foto_carrera = true
			await _foto("reta_carrera")
	piloto.soltar_input()
	print("prueba misiones: carrera terminada: lugar=%d tiempo=%.1f rescates=%d; paso ahora=%s" % [carreras.lugar, carreras.tiempo,
		piloto.rescates, m.paso.tipo if m.paso else "(ninguno)"])
	if m.activa != mision:
		await _final("reta", mision)
		return
	await _avanzar_dialogo("reta_dialogo3")
	if not await _esperar_paso("escapar"):
		return
	# huye manejando por el resto del circuito
	var huida := PilotoCarrera.new(carro, base, carreras.config, mision.pasos[4].largo_carrera_m, 0.15, 1.0)
	huida.por_input = true
	t = 0.0
	var foto_escapar := false
	var reloj := 0.0
	while m.activa == mision and t < 75.0 and huida.s < base.largo() - 120.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		huida.paso(dt, Vector2(m.ciudad.origen.x, m.ciudad.origen.z), huida.s, carro.global_position, not huida.terminado)
		reloj += dt
		if reloj > 3.0:
			reloj = 0.0
			print("  huida t=%.0f s=%.0f v=%.0f estrellas=%d patrullas=%d" % [t, huida.s, carro.velocidad_kmh, m.busqueda.estrellas, m.busqueda.patrullas().size()])
		if not foto_escapar and t > 4.0:
			foto_escapar = true
			await _foto("reta_escapar")
	huida.soltar_input()
	if m.activa == mision:
		print("prueba misiones: en %.0f s no escapó manejando; RESPALDO: se quitan las estrellas a mano" % t)
		m.busqueda.forzar_estrellas(0)
	else:
		print("prueba misiones: escapó de la patrulla manejando en %.0f s" % t)
	await _final("reta", mision)


# ---------------------------------------------------------------- misiones nuevas (genérico)

## Revisa que TODO lo de las misiones del modo (inicio, lugares, trazos de
## carrera) quede dentro del límite de la versión pública (8 km).
func _revisar_limite() -> void:
	var cfg: ConfigLimiteMapa = load(LimiteMapa.RUTA)
	var centro: Vector2 = cfg.centro_xz
	var radio: float = cfg.radio_m
	print("prueba misiones: público=%s límite %.0f m" % [LimiteMapa.es_publico(), radio])
	for mi: Mision in m.config.misiones:
		var lejos := Vector2(mi.inicio.x, mi.inicio.z).distance_to(centro)
		for p: PasoMision in mi.pasos:
			if p.tipo in ["ir_a", "llegar_en_carro", "esperar_en_lugar", "recoger"]:
				lejos = maxf(lejos, Vector2(p.lugar.x, p.lugar.z).distance_to(centro))
			if p.ruta:
				for q in p.ruta.trazo:
					lejos = maxf(lejos, q.distance_to(centro))
		var ok := lejos <= radio
		print("prueba misiones: LIMITE %s «%s» lo más lejos %.0f m → %s" % ["OK" if ok else "FALLA", mi.titulo, lejos, "dentro" if ok else "FUERA"])
		if not ok:
			_resultados.append("%s: LIMITE FALLA (%.0f m)" % [mi.id, lejos])


func _correr_nuevas() -> void:
	_revisar_limite()
	for id in _nuevas:
		var mi: Mision = null
		for x: Mision in m.config.misiones:
			if x.id == id:
				mi = x
		if mi == null:
			continue   # es del otro modo
		await _jugar(mi)
		# sin carro ni estrellas para la que sigue
		if _jugador().carro:
			_jugador().carro.bajar()
			await _esperar(0.5)
		if m.busqueda and m.busqueda.estrellas > 0:
			m.busqueda.forzar_estrellas(0)
	for r in _resultados:
		print("prueba misiones: RESULTADO %s" % r)


## Juega una misión cualquiera paso por paso (teletransportando entre pasos).
func _jugar(mi: Mision) -> void:
	var n := mi.id
	print("prueba misiones: ===== %s «%s» (requiere %d)" % [n, mi.titulo, mi.fama_minima])
	if not await _empezar(mi, n):
		_resultados.append("%s: FALLA (no empezó)" % n)
		return
	await _foto(n + "_titulo")
	var dialogos := 0
	var respaldo := ""
	while m.activa == mi:
		var i := m.paso_i
		var p := m.paso
		print("prueba misiones: %s paso %d %s objetivo='%s'" % [n, i, p.tipo, m._p_objetivo.text])
		match p.tipo:
			"hablar":
				dialogos += 1
				await _avanzar_dialogo("%s_dialogo%d" % [n, dialogos])
			"ir_a", "llegar_en_carro":
				var en_carro := p.en_carro or p.tipo == "llegar_en_carro"
				if en_carro and _jugador().carro == null:
					await _dar_carro(mi, i)
				if n == "historias_primer_dia" and p.nombre_lugar.contains("Plaza Universidad"):
					await _viajar_tren("l3_santuario", "l2_plaza_universidad")
				else:
					var yo := m.posicion_real()
					var desde := Vector2(yo.x - p.lugar.x, yo.z - p.lugar.z)
					desde = desde.normalized() * 24.0 if desde.length() > 1.0 else Vector2(24, 0)
					await _llevar(p.lugar + Vector3(desde.x, 0, desde.y), p.lugar)
					await _esperar(1.0)
					await _mirar_a(p.lugar)
					await _foto("%s_paso%d_objetivo" % [n, i])
					# si sigue una carrera, arranca en cuanto llegas: sin esperar más carga
					var sigue_carrera := i + 1 < mi.pasos.size() and mi.pasos[i + 1].tipo == "carrera"
					await _llevar(p.lugar + Vector3(0.5, 0, 0.5), p.lugar + Vector3(0, 0, -30), not sigue_carrera)
				await _esperar(0.6)
			"recoger":
				await _llevar(p.lugar + Vector3(6, 0, 4))
				await _esperar(1.0)
				await _mirar_a(p.lugar)
				await _foto("%s_paso%d_recoger" % [n, i])
				await _llevar(p.lugar + Vector3(0.6, 0, 0))
				await _esperar(0.6)
			"esperar_en_lugar":
				await _esperar_criticos(n, p)
			"escapar":
				await _esperar(4.0)
				await _foto("%s_escapar" % n)
				print("prueba misiones: %s escapar: estrellas=%d patrullas=%d" % [n, m.busqueda.estrellas if m.busqueda else -1,
					m.busqueda.patrullas().size() if m.busqueda else -1])
				# huye «a saltos»: se aleja 300 m de la patrulla más cercana al empezar, cada 5 s y
				# en cuanto una se acerca a menos de 60 m (con la lap lenta la patrulla llega antes)
				var t := 0.0
				var salto := 5.0
				while m.activa == mi and m.paso == p and t < 40.0:
					var yo := m.posicion_real()
					var lejos := Vector2(1, 0)
					var dmin := INF
					for pat in m.busqueda.patrullas():
						if not is_instance_valid(pat.carro):
							continue
						var pr := m.ciudad.a_real(pat.carro.global_position)
						var dd := Vector2(yo.x - pr.x, yo.z - pr.z)
						if dd.length() < dmin and dd.length() > 0.1:
							dmin = dd.length()
							lejos = dd.normalized()
					if m.busqueda.estrellas > 0 and (salto >= 5.0 or dmin < 60.0):
						salto = 0.0
						var destino := Vector2(yo.x, yo.z) + lejos * 300.0
						if destino.length() > 7000.0:
							destino = destino.normalized() * 7000.0
						print("  huida: estrellas=%d, salta a %s (patrulla a %.0f m)" % [m.busqueda.estrellas, destino, dmin])
						# sin esperar la carga: mientras carga el cuadro la patrulla llega y lo agarra
						await _llevar(Vector3(destino.x, 0, destino.y), Vector3.INF, false)
					await _esperar(0.25)
					t += 0.25
					salto += 0.25
				if m.activa == mi and m.paso == p:
					respaldo = " (respaldo: estrellas quitadas a mano)"
					print("prueba misiones: %s RESPALDO: se quitan las estrellas a mano" % n)
					m.busqueda.forzar_estrellas(0)
					await _esperar(0.6)
			"carrera":
				await _correr_carrera(mi, p, n)
		if m.activa == mi and m.paso_i == i and m.paso == p:
			await _esperar(0.5)
			if m.activa == mi and m.paso_i == i:
				print("prueba misiones: %s se atoró en el paso %d (%s)" % [n, i, p.tipo])
				break
	var t2 := 0.0
	while not m._grande.visible and t2 < 3.0:
		await _esperar(0.1)
		t2 += 0.1
	var texto := m._grande.text
	await _foto(n + ("_cumplida" if texto == "MISIÓN CUMPLIDA" else "_fallida"))
	var ok := texto == "MISIÓN CUMPLIDA" and m.hecha(mi)
	print("prueba misiones: %s → %s / %s" % [n, texto, m._grande_sub.text])
	_resultados.append("%s: %s%s" % [n, "OK" if ok else "FALLA (" + texto + " " + m._grande_sub.text + ")", respaldo])
	if m.activa == mi:
		m.fallar("prueba atorada")
	await _esperar(m.config.segundos_resultado)


## Un carro para el jugador junto al lugar del paso `i` (sobre la ruta de la
## carrera que sigue, si hay).
func _dar_carro(mi: Mision, i: int) -> void:
	var p := mi.pasos[i]
	var donde := Vector2(p.lugar.x, p.lugar.z) + Vector2(-30, 0)
	var dir := Vector2(1, 0)
	if i + 1 < mi.pasos.size() and mi.pasos[i + 1].ruta:
		var r: RutaCarrera = mi.pasos[i + 1].ruta
		donde = r.punto_en(6.0)
		dir = r.direccion_en(6.0)
	await _llevar(Vector3(donde.x, 0, donde.y))
	var carro: Carro = Carreras.CARRO.instantiate()
	carro.modelo = load("res://escenas/vehiculos/modelos/taxi.tscn")
	m.get_parent().add_child(carro)
	carro.global_transform = RutaCarrera.sobre_piso(donde - dir * 12.0, dir, 0.15, Vector2(m.ciudad.origen.x, m.ciudad.origen.z))
	_jugador().global_position = carro.global_position + carro.global_basis.x * -2.2
	await _esperar(0.6)
	carro.subir(_jugador())
	await _esperar(1.0)
	print("prueba misiones: carro de la prueba; ¿arriba? %s" % (_jugador().carro == carro))


func _viajar_tren(desde: String, hacia: String) -> void:
	var tren := m.get_parent().get_node_or_null("TrenLigero")
	if tren == null:
		print("prueba misiones: no hay TrenLigero")
		return
	var e: Dictionary = tren.red.estaciones[desde]
	var a: Vector2 = tren.punto_abordar(e)
	await _llevar(Vector3(a.x, 0, a.y))
	await _esperar(1.5)
	await _foto("historias_primer_dia_estacion")
	print("prueba misiones: dinero=%d, viaja en tren %s → %s" % [Progreso.valor("dinero"), desde, hacia])
	tren.viajar(desde, hacia)
	var t := 0.0
	var foto := false
	while (not tren.viajando) and t < 3.0:
		await _esperar(0.1)
		t += 0.1
	while tren.viajando and t < 120.0:
		await _esperar(0.25)
		t += 0.25
		if not foto and t > 3.0:
			foto = true
			await _foto("historias_primer_dia_tren")
	print("prueba misiones: llegó en tren: %s en %.1f s (dinero=%d)" % [tren.ultimo_viaje.get("pos_real", "-"), t, Progreso.valor("dinero")])
	await _esperar(1.0)


func _esperar_criticos(n: String, p: PasoMision) -> void:
	await _llevar(p.lugar + Vector3(p.radio * 0.8, 0, 0))   # en la Minerva: en el pasto, fuera del estanque
	var t := 0.0
	var foto_criticos := false
	while m.paso == p and t < 150.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var yo := m.posicion_real()
		var cerca := INF
		var hacia := Vector2.ZERO
		for h in m._criticos:
			if h["huye"] < 0.0:
				var nodo: Node3D = h["nodo"]
				var dh := Vector2(nodo.position.x - yo.x, nodo.position.z - yo.z)
				if dh.length() < cerca:
					cerca = dh.length()
					hacia = dh
		if not foto_criticos and cerca < 8.0:
			foto_criticos = true
			_jugador().get_node("PivoteCamara").rotation.y = atan2(-hacia.x, -hacia.y)
			await _esperar(0.15)
			var letreros := []
			for h in m._criticos:
				letreros.append(((h["nodo"] as Node3D).get_child(1) as Label3D).text.replace("\n", " | "))
			print("prueba misiones: %s letreros: %s" % [n, letreros])
			await _foto(n + "_criticos")
		if cerca < p.criticos_radio_rebatir - 0.5:
			await _accion(Misiones.ACCION)
	print("prueba misiones: %s cátedra en %.1f s, interrupciones=%d rebatidos=%d" % [n, t, m.interrupciones, m.rebatidos])


func _correr_carrera(mi: Mision, p: PasoMision, n: String) -> void:
	var carreras := m.carreras
	var t := 0.0
	while carreras.estado == Carreras.Estado.LIBRE and t < 6.0:
		await _esperar(0.1)
		t += 0.1
	if carreras.estado == Carreras.Estado.LIBRE:
		print("prueba misiones: %s la carrera no arrancó (dist salida %.1f, carro=%s)" % [n, m._distancia(p.lugar), _jugador().carro != null])
		return
	print("prueba misiones: %s carrera «%s» largo=%.0f rivales=%d nombres=%s" % [n, carreras.ruta.nombre, carreras.ruta.largo(),
		carreras.pilotos.size(), carreras.ruta.nombres_rivales])
	# el piloto de prueba maneja con cuidado (~100 km/h): se frena a los rivales para
	# que la prueba recorra la misión completa; que se les pueda ganar lo decide la ruta
	for pr in carreras.pilotos:
		if pr is PilotoCarrera:
			(pr as PilotoCarrera).habilidad *= 0.7
	# sin caos durante la carrera de prueba: un carro que explota junto al piloto lo mata
	var caos: Node = m.busqueda.get_parent().get_node_or_null("Caos") if m.busqueda else null
	var caos_antes: bool = caos.get("activo") if caos else false
	if caos:
		caos.set("activo", false)
	await _esperar(1.0)
	await _foto(n + "_cuenta")
	var carro: Carro = _jugador().carro
	var piloto := PilotoCarrera.new(carro, carreras.ruta, carreras.config, carreras.s_jugador, 0.15, 1.0)
	piloto.por_input = true
	var foto := false
	var reloj := 0.0
	while carreras.estado != Carreras.Estado.LIBRE and carreras.tiempo < 520.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		var corriendo := carreras.estado == Carreras.Estado.CORRIENDO
		piloto.s = carreras.s_jugador
		if m.busqueda and m.busqueda.estrellas > 0 and m.paso and m.paso.tipo == "carrera":
			# el piloto de la prueba choca y atropella: aquí se prueba la ruta, no a la policía
			print("  (prueba: se quitan %d estrellas que sacó el piloto)" % m.busqueda.estrellas)
			m.busqueda.forzar_estrellas(0)
		# ni choques: el piloto de prueba se estrella en calles angostas y el carro explota
		for quien: Node in [carro, _jugador()]:
			var salud := ComponenteSalud.de(quien) if is_instance_valid(quien) else null
			if salud and not salud.muerto and salud.vida < salud.vida_max:
				salud.sanar(salud.vida_max)
		piloto.paso(dt, Vector2(m.ciudad.origen.x, m.ciudad.origen.z), carreras.s_jugador, carro.global_position, corriendo)
		reloj += dt
		if reloj > 5.0:
			reloj = 0.0
			print("  %s t=%.0f s=%.0f v=%.0f lugar=%d control=%d/%d tiempo_paso=%.0f/%.0f" % [n, carreras.tiempo, carreras.s_jugador,
				carro.velocidad_kmh, carreras.lugar, carreras.control, carreras.ruta.controles.size(), m.t_paso, p.limite_s])
		if corriendo and not foto and carreras.tiempo > 2.5:
			foto = true
			# que se vean los rivales (con su nombre) si hay
			await _foto(n + "_carrera")
	piloto.soltar_input()
	if caos:
		caos.set("activo", caos_antes)
	print("prueba misiones: %s carrera terminada lugar=%d tiempo=%.1f rescates=%d" % [n, carreras.lugar, carreras.tiempo, piloto.rescates])
