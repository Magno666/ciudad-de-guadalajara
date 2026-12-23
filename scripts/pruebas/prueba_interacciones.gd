extends Node
## Prueba de las interacciones a pie con el juego corriendo (fotos + números):
##   1. banca de la Plaza de Armas: aviso «E · Sentarte», E, sentado, se para al caminar
##   2. sube al kiosco de la Plaza de Armas por la escalinata oriente
##   3. sube la escalinata de la Catedral hasta la puerta
##   4. sube al pórtico del Teatro Degollado (1.5 m)
##   5. camina por Av. Juárez y pasa la esquina con Av. 16 de Septiembre: el
##      letrero tiene que decir «… esq. …»
##   6. en carro contra la escalinata de la Catedral y el pórtico del Degollado:
##      no se sube ni se queda atorado (se echa en reversa)
##   7. placas (scripts/placas/): frente a la estatua de un ilustre de la Rotonda
##      sale «E · Leer placa», la E (como la manda el botón táctil) abre el panel
##      con su texto y otra E lo cierra; por detrás del pedestal no sale; y la
##      estela de la Catedral también se lee
##   8. jardineras-banca de la Plaza Guadalajara (redonda y cuadrada): «E ·
##      Sentarte» en la orilla, sentado, se para; y caminando contra una, choca
##   9. portales (Edificio Plaza y Portal Quemado): se camina por debajo a lo
##      largo, se entra por un arco, una columna y el muro de los locales detienen
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --interacciones-prueba=/ruta/carpeta [--solo=banca,kiosco,catedral,degollado,esquina,carro,placa,jardinera,portal]
## Imprime "interacciones: OK n / FALLA m" al final y sale con código 0/1.

const KIOSCO := Vector2(-1.0, 69.0)          ## ancla real del kiosco (monumentos.json)
const ESQUINA := Vector2(-45.0, 188.36)      ## Av. Juárez × Av. 16 de Septiembre (nodo OSM)

var ciudad: Ciudad
var jugador: Jugador
var inter: Interacciones
var nombre_calle: Node
var monumentos: Monumentos
var carpeta := ""
var solo := PackedStringArray()
var ok := 0
var fallas := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--interacciones-prueba="):
			carpeta = a.trim_prefix("--interacciones-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
	DirAccess.make_dir_recursive_absolute(carpeta)
	var raiz := get_tree().current_scene
	ciudad = raiz.get_node("Ciudad")
	jugador = raiz.get_node("Jugador")
	inter = raiz.get_node("Interacciones")
	nombre_calle = raiz.get_node("NombreCalle")
	monumentos = raiz.get_node("Monumentos")
	for n in ["Streaming", "Peatones", "Transito", "Misiones", "Carreras", "Busqueda"]:
		var nodo := raiz.get_node_or_null(n)
		if nodo:
			nodo.queue_free()
	_correr.call_deferred()


func _check(cond: bool, que: String) -> void:
	if cond:
		ok += 1
		print("interacciones: OK   ", que)
	else:
		fallas += 1
		print("interacciones: FALLA ", que)


func _correr() -> void:
	if _toca("banca"):
		await _banca()
	if _toca("kiosco"):
		await _subir("kiosco", _kiosco_ruta(), 1.9, 0.15)
	if _toca("catedral"):
		await _subir("catedral", _ruta_monumento("catedral", Vector3(-42.0, 0, 0), Vector3(-31.0, 0, 0)), 0.51, 0.15)
	if _toca("degollado"):
		await _subir("degollado", _ruta_monumento("degollado", Vector3(-52.0, 0, 0.5), Vector3(-40.0, 0, 0.5)), 1.5, 0.2)
	if _toca("esquina"):
		await _esquina()
	if _toca("placa"):
		await _placa("ilustre_valentin_gomez_farias")
		await _placa("catedral", false)
	if _toca("jardinera"):
		await _banca(Vector2(-96.9, -6.4), "jardinera_redonda_", 2.0)
		await _banca(Vector2(-84.0, -43.5), "jardinera_cuadrada_", 2.0)
		var llego := await _caminar("jardinera_choca", Vector3(-96.9, 0, 0.0), Vector3(-96.9, 0, -6.4))
		_check(llego < 6.4 - 1.25, "jardinera: caminando contra ella se detiene en la orilla (avanzó %.2f de 6.4 m)" % llego)
	if _toca("portal"):
		var a := await _caminar("portal_edificio_plaza", Vector3(-66.3, 0, 41.0), Vector3(-63.6, 0, 100.0))
		_check(a > 58.0, "Edificio Plaza: se camina por debajo del portal a lo largo (%.1f de 59.1 m)" % a)
		a = await _caminar("portal_ep_muro", Vector3(-64.4, 0, 70.0), Vector3(-72.4, 0, 70.0))
		_check(a < 3.4, "Edificio Plaza: el muro de los locales detiene (avanzó %.2f m al poniente)" % a)
		a = await _caminar("portal_quemado", Vector3(-38.0, 0, 116.3), Vector3(30.0, 0, 116.3))
		_check(a > 67.0, "Portal Quemado: se camina por debajo a lo largo (%.1f de 68 m)" % a)
		# desde DENTRO del portal hacia la plaza (en z 106 el desatorador ve «encerrado»
		# y saca al jugador; bajo el portal ya se probó que se camina)
		a = await _caminar("portal_quemado_arco", Vector3(0.37, 0, 116.3), Vector3(0.37, 0, 108.0))
		# la fachada está en z 114 (2.3 m); en z ~109.5 está el edificio OSM 1250582122
		# (building=yes, 3.3 m) en Pedro Moreno, que no es del portal
		_check(a > 4.0, "Portal Quemado: se sale por un arco a la calle (%.1f m; la fachada está a 2.3)" % a)
		a = await _caminar("portal_quemado_columna", Vector3(-1.7, 0, 116.3), Vector3(-1.7, 0, 108.0))
		_check(a < 2.0, "Portal Quemado: una columna detiene (avanzó %.2f de 8.3 m)" % a)
	if _toca("carro"):
		await _carro("catedral", Vector3(-60.0, 0, 3.0), Vector3(1, 0, 0))
		await _carro("degollado", Vector3(-70.0, 0, 6.0), Vector3(1, 0, 0))
	print("interacciones: OK %d / FALLA %d" % [ok, fallas])
	get_tree().quit(0 if fallas == 0 else 1)


func _toca(parte: String) -> bool:
	return solo.is_empty() or solo.has(parte)


# ---------------------------------------------------------------- 1. banca

## lugar = dónde buscar (real); con `max_d` > 0, el asiento debe quedar a menos
## de max_d m (en planta) de `lugar` (jardineras: la orilla de esa jardinera).
func _banca(lugar := Vector2(KIOSCO.x - 12.0, KIOSCO.y), pre := "", max_d := -1.0) -> void:
	if max_d > 0.0:
		await _ir(Vector3(lugar.x + 2.6, 0, lugar.y + 0.4))
	else:
		await _ir(Vector3(lugar.x, 0, lugar.y))
	var p := jugador.global_position
	var b := inter.banca_en(p, 45.0 if max_d < 0.0 else 3.0)
	_check(not b.is_empty(), "%shay dónde sentarse cerca" % pre)
	if b.is_empty():
		return
	if max_d > 0.0:
		var ar := ciudad.a_real(b["asiento"])
		var d := Vector2(ar.x, ar.z).distance_to(lugar)
		_check(d < max_d, "%sel asiento es la orilla de la jardinera (a %.2f m de su centro)" % [pre, d])
	var frente: Vector3 = b["frente"]
	var asiento: Vector3 = b["asiento"]
	# parado a 1 m frente al asiento, viendo hacia la banca
	var real := ciudad.a_real(asiento + frente * 1.0)
	await _ir(Vector3(real.x, 0, real.z))
	_mirar(-frente)
	await _cuadros(20)
	var pedidos: Dictionary = AvisoAccion.get("_pedidos")
	_check(pedidos.has("banca"), pre + "sale el aviso «%s · %s»" % [AvisoAccion.tecla_de(Interacciones.ACCION), inter.config.texto_aviso])
	await _foto(pre + "1_banca_aviso")
	_accion(Interacciones.ACCION)
	await get_tree().create_timer(2.2).timeout
	_check(inter.estado == Interacciones.Estado.SENTADO, pre + "sentado tras E (estado=%d)" % inter.estado)
	var cuerpo := jugador.get_node("Modelo/Cuerpo") as Personaje
	var sk := cuerpo.esqueleto
	var pelvis := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
	var d_h := Vector2(pelvis.x - asiento.x, pelvis.z - asiento.z).length()
	print("interacciones: pelvis %s asiento %s → %.2f m en el plano, %.2f m arriba de la tabla" % [
		pelvis, asiento, d_h, pelvis.y - asiento.y])
	_check(d_h < 0.25 and absf(pelvis.y - asiento.y - 0.08) < 0.2, pre + "la pelvis queda sobre el asiento")
	await _foto(pre + "2_banca_sentado")
	# vista de lado, para ver la pose contra la banca
	var cam := Camera3D.new()
	get_tree().current_scene.add_child(cam)
	var lado := frente.cross(Vector3.UP)
	cam.global_position = asiento + frente * 2.2 + lado * 1.6 + Vector3.UP * 0.6
	cam.look_at(asiento + Vector3.UP * 0.2)
	cam.current = true
	await _foto(pre + "3_banca_sentado_lado")
	cam.queue_free()
	(jugador.get_node("PivoteCamara/Inclinacion/Brazo/Camara") as Camera3D).make_current()
	Input.action_press("mover_adelante")
	await get_tree().create_timer(0.3).timeout
	Input.action_release("mover_adelante")
	await get_tree().create_timer(1.2).timeout
	_check(inter.estado == Interacciones.Estado.DE_PIE and jugador.controles_activos, pre + "se para al caminar y recupera los controles")
	await _foto(pre + "4_banca_de_pie")
	# y otra vez con E para pararse
	await _cuadros(15)
	var b2 := inter.banca_en(jugador.global_position)
	if not b2.is_empty():
		inter.sentarse(b2)
		await get_tree().create_timer(2.0).timeout
		_accion(Interacciones.ACCION)
		await get_tree().create_timer(1.3).timeout
		_check(inter.estado == Interacciones.Estado.DE_PIE, pre + "se para con E")


## Camina (corriendo no) de `desde` a `hasta` (reales) y devuelve cuánto avanzó
## en esa dirección (m). Foto al final.
func _caminar(nombre: String, desde: Vector3, hasta: Vector3) -> float:
	await _ir(desde)
	var dir := (hasta - desde).normalized()
	_mirar(dir)
	await _cuadros(10)
	Input.action_press("mover_adelante")
	var limite := int(((hasta - desde).length() / jugador.config.velocidad_caminar + 3.0) * Engine.physics_ticks_per_second)
	var avance := 0.0
	for paso in limite:
		await get_tree().physics_frame
		var real := ciudad.a_real(jugador.global_position)
		avance = (Vector3(real.x, 0, real.z) - desde).dot(dir)
		if avance >= (hasta - desde).length():
			break
	Input.action_release("mover_adelante")
	await get_tree().create_timer(0.4).timeout
	var real_fin := ciudad.a_real(jugador.global_position)
	avance = (Vector3(real_fin.x, 0, real_fin.z) - desde).dot(dir)
	print("interacciones: %s avanzó %.2f / %.2f m (queda en %s)" % [nombre, avance, (hasta - desde).length(), real_fin])
	await _foto(nombre)
	return avance


# ---------------------------------------------------------------- 2-4. subir

## [inicio, fin] en coordenadas reales (y se ignora) para caminar en línea recta.
func _kiosco_ruta() -> Array:
	return _ruta_monumento("kiosco", Vector3(11.0, 0, 0), Vector3(1.0, 0, 0))


func _ruta_monumento(id: String, desde: Vector3, hasta: Vector3) -> Array:
	var m := _monumento(id)
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(m.get("rot", 0.0)))), Vector3(m["x"], 0, m["z"]))
	return [xf * desde, xf * hasta]


func _monumento(id: String) -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/monumentos/monumentos.json"))
	for m: Dictionary in d["monumentos"]:
		if m["id"] == id:
			return m
	return {}


## Camina de ruta[0] a ruta[1] y revisa que quede a `alto` m sobre el piso del
## monumento (su ancla, Monumentos._base) al llegar.
func _subir(nombre: String, ruta: Array, alto: float, tolerancia: float) -> void:
	var desde: Vector3 = ruta[0]
	var hasta: Vector3 = ruta[1]
	await _ir(desde)
	var piso := jugador.global_position.y
	var dir := (hasta - desde).normalized()
	_mirar(dir)
	await _cuadros(10)
	piso = jugador.global_position.y
	await _foto("%s_1_abajo" % nombre)
	Input.action_press("mover_adelante")
	# límite en tiempo de juego (con el servidor cargado van pocos cuadros por segundo)
	var limite := int(((hasta - desde).length() / jugador.config.velocidad_caminar + 4.0) * Engine.physics_ticks_per_second)
	var max_y := piso
	var foto_media := false
	for paso in limite:
		await get_tree().physics_frame
		max_y = maxf(max_y, jugador.global_position.y)
		var real := ciudad.a_real(jugador.global_position)
		var avance := (Vector3(real.x, 0, real.z) - desde).dot(dir)
		if not foto_media and avance > (hasta - desde).length() * 0.6:
			foto_media = true
			await _foto("%s_2_subiendo" % nombre)
		if avance >= (hasta - desde).length():
			break
	Input.action_release("mover_adelante")
	await get_tree().create_timer(0.6).timeout
	var real_fin := ciudad.a_real(jugador.global_position)
	var avance_fin := (Vector3(real_fin.x, 0, real_fin.z) - desde).dot(dir)
	var subio := jugador.global_position.y - piso
	var m := _monumento(nombre)
	var piso_m := ciudad.a_escena(Vector3(float(m["x"]), Monumentos._base(m), float(m["z"]))).y
	var sobre := jugador.global_position.y - piso_m
	print("interacciones: %s avanzó %.1f / %.1f m, subió %.2f m desde la plaza (máx %.2f), queda a %.2f m del piso del monumento (esperado %.2f), en_piso=%s" % [
		nombre, avance_fin, (hasta - desde).length(), subio, max_y - piso, sobre, alto, jugador.is_on_floor()])
	_check(avance_fin >= (hasta - desde).length() - 0.5, "%s: llega caminando sin atorarse" % nombre)
	_check(absf(sobre - alto) < tolerancia and subio > alto * 0.6, "%s: queda arriba (%.2f m sobre el piso del monumento, esperado %.2f; subió %.2f desde la plaza)" % [nombre, sobre, alto, subio])
	await _foto("%s_3_arriba" % nombre)
	# toma de lejos para ver al jugador arriba
	var cam := Camera3D.new()
	get_tree().current_scene.add_child(cam)
	var p := jugador.global_position
	cam.global_position = p - dir * 5.0 + dir.cross(Vector3.UP) * 11.0 + Vector3.UP * 4.0
	cam.look_at(p + Vector3.UP * 1.0)
	cam.current = true
	await _foto("%s_4_lejos" % nombre)
	cam.queue_free()
	(jugador.get_node("PivoteCamara/Inclinacion/Brazo/Camara") as Camera3D).make_current()


# ---------------------------------------------------------------- 5. esquina

func _esquina() -> void:
	var desde := Vector3(ESQUINA.x + 45.0, 0, ESQUINA.y)
	var hasta := Vector3(ESQUINA.x - 45.0, 0, ESQUINA.y)
	await _ir(desde)
	var dir := (hasta - desde).normalized()
	_mirar(dir)
	await get_tree().create_timer(1.2).timeout
	var antes: String = nombre_calle.call("texto_calle")
	print("interacciones: esquina, a 45 m: '%s'" % antes)
	_check(not antes.contains("esq."), "lejos de la esquina no dice «esq.» ('%s')" % antes)
	await _foto("esquina_1_lejos")
	Input.action_press("mover_adelante")
	var visto := ""
	var foto := false
	var limite := int(((hasta - desde).length() / jugador.config.velocidad_caminar + 4.0) / 0.25)
	for paso in limite:
		await get_tree().create_timer(0.25).timeout
		var txt: String = nombre_calle.call("texto_calle")
		var real := ciudad.a_real(jugador.global_position)
		var d := Vector2(real.x, real.z).distance_to(ESQUINA)
		if txt.contains("esq.") and visto.is_empty():
			visto = txt
			print("interacciones: esquina, a %.1f m: '%s'" % [d, txt])
		if not foto and d < 6.0:
			foto = true
			Input.action_release("mover_adelante")
			await get_tree().create_timer(0.7).timeout
			print("interacciones: esquina, en el cruce: '%s'" % nombre_calle.call("texto_calle"))
			await _foto("esquina_2_cruce")
			Input.action_press("mover_adelante")
		if (Vector3(real.x, 0, real.z) - desde).dot(dir) > (hasta - desde).length():
			break
	Input.action_release("mover_adelante")
	_check(visto.contains("esq.") and visto.contains("16 de Septiembre") and visto.contains("Juárez"),
		"cerca de la esquina dice «Av. Juárez esq. Av. 16 de Septiembre» ('%s')" % visto)
	await get_tree().create_timer(1.0).timeout
	var despues: String = nombre_calle.call("texto_calle")
	print("interacciones: esquina, pasando 45 m: '%s'" % despues)
	_check(not despues.contains("esq."), "al alejarse se quita el «esq.» ('%s')" % despues)


# ---------------------------------------------------------------- 6. carro

## Maneja un carro desde `desde` (local del monumento) en dirección `dir`
## (local) hasta chocar con la fachada; luego reversa. Los escalones son de la
## capa peatonal: el carro no los ve (ni se sube ni se atora).
func _carro(id: String, desde: Vector3, dir_local: Vector3) -> void:
	var m := _monumento(id)
	var giro := Basis(Vector3.UP, deg_to_rad(float(m.get("rot", 0.0))))
	var real := Vector3(m["x"], 0, m["z"]) + giro * desde
	var dir := giro * dir_local
	await _ir(real)
	var carros := get_tree().get_nodes_in_group("vehiculos")
	if carros.is_empty():
		_check(false, "carro: hay carros")
		return
	carros.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(jugador.global_position) < b.global_position.distance_to(jugador.global_position))
	var carro: Carro = carros[0]
	var pos := ciudad.a_escena(Vector3(real.x, Relieve.altura(real.x, real.z) + 0.8, real.z))
	carro.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), pos)
	carro.linear_velocity = Vector3.ZERO
	carro.angular_velocity = Vector3.ZERO
	await _cuadros(5)
	jugador.global_position = carro.lugar_para_bajar(jugador)
	carro.subir(jugador)
	await _cuadros(10)
	var x0 := carro.global_position
	var max_incl := 0.0
	var max_alto := 0.0
	Input.action_press("mover_adelante")
	var foto := false
	for i in int(6.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		max_incl = maxf(max_incl, rad_to_deg(carro.global_basis.y.angle_to(Vector3.UP)))
		var r := ciudad.a_real(carro.global_position)
		max_alto = maxf(max_alto, r.y - Relieve.altura(r.x, r.z))
		if not foto and i > int(4.0 * Engine.physics_ticks_per_second):
			foto = true
			await _foto("carro_%s_choque" % id)
	Input.action_release("mover_adelante")
	var x1 := carro.global_position
	var adelante := (x1 - x0).dot(dir)
	Input.action_press("mover_atras")
	for i in int(3.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		max_incl = maxf(max_incl, rad_to_deg(carro.global_basis.y.angle_to(Vector3.UP)))
	Input.action_release("mover_atras")
	var atras := (x1 - carro.global_position).dot(dir)
	print("interacciones: carro %s avanzó %.1f m, reversa %.1f m, inclinación máx %.1f°, altura máx sobre el terreno %.2f m" % [
		id, adelante, atras, max_incl, max_alto])
	_check(max_incl < 20.0 and max_alto < 1.6, "carro %s: no se trepa ni se voltea en la escalinata" % id)
	_check(atras > 2.0, "carro %s: sale en reversa (no se atora)" % id)
	carro.bajar()
	await _cuadros(5)


# ---------------------------------------------------------------- 7. placas

func _placa(id: String, por_detras := true) -> void:
	var pl: Placas = monumentos.placas
	_check(pl != null, "hay sistema de placas")
	if pl == null:
		return
	# que se ubique (en la web, cuando llega el relieve del monumento)
	await _ir(Vector3(-11.5, 0, -70.0))
	var t0 := Time.get_ticks_msec()
	while pl.posicion(id) == Vector3.INF and Time.get_ticks_msec() - t0 < 30000:
		await _cuadros(5)
	var q := pl.posicion(id)
	var n := pl.normal(id)
	_check(q != Vector3.INF, "placa %s ubicada (%s)" % [id, q])
	if q == Vector3.INF:
		return
	await _ir(q + n * 1.8)
	_mirar(-n)
	await get_tree().create_timer(0.6).timeout
	var pedidos: Dictionary = AvisoAccion.get("_pedidos")
	_check(pl.cerca == id and pedidos.has(Placas.DUENO_AVISO),
		"placa %s: sale «%s · %s» (cerca='%s')" % [id, AvisoAccion.tecla_de(Placas.ACCION), pl.config.texto_aviso, pl.cerca])
	await _foto("7_placa_%s_aviso" % id)
	# la E tal como la manda el botón táctil del cel (tecla sintética)
	await _tecla_tactil(KEY_E)
	await _cuadros(10)
	var panel := pl.get_node("PanelPlaca") as PanelPlaca
	var txt := panel.texto_visible()
	print("interacciones: placa %s → «%s»" % [id, txt])
	_check(pl.esta_abierta() and txt.length() > 40, "placa %s: E abre el panel con su texto" % id)
	await _foto("7_placa_%s_abierta" % id)
	await _tecla_tactil(KEY_E)
	await _cuadros(5)
	_check(not pl.esta_abierta(), "placa %s: otra E la cierra" % id)
	if por_detras:
		await _ir(q - n * 2.6)
		_mirar(n)
		await get_tree().create_timer(0.6).timeout
		_check(pl.cerca != id, "placa %s: por detrás del pedestal no sale el aviso" % id)


## Tecla física sintética, como la manda scripts/celular/controles_tactiles.gd.
func _tecla_tactil(k: Key) -> void:
	for si: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = si
		e.set_meta("tactil", true)  # mismo device del teclado, como _mandar_tecla del cel
		Input.parse_input_event(e)
		await get_tree().process_frame


# ---------------------------------------------------------------- útiles

## Lleva al jugador a (x, z) reales y espera a que cargue todo alrededor.
func _ir(real: Vector3) -> void:
	jugador.global_position = ciudad.a_escena(Vector3(real.x, Relieve.altura(real.x, real.z) + 1.0, real.z))
	jugador.velocity = Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	var quietos := 0
	while Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		var pend := ciudad.cuadros_pendientes() + int(monumentos.estadisticas()["cargando"])
		quietos = quietos + 1 if pend == 0 else 0
		if quietos > 30 and Time.get_ticks_msec() - t0 > 2000:
			break
	# que asiente en el piso (no en el aire)
	for i in 30:
		await get_tree().physics_frame
		jugador.velocity.x = 0.0
		jugador.velocity.z = 0.0


## Cámara (y cuerpo) del jugador viendo hacia `dir`.
func _mirar(dir: Vector3) -> void:
	var giro := atan2(-dir.x, -dir.z)
	(jugador.get_node("PivoteCamara") as Node3D).rotation.y = giro
	(jugador.get_node("Modelo") as Node3D).rotation.y = giro


func _accion(accion: String) -> void:
	var e := InputEventAction.new()
	e.action = accion
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var s := InputEventAction.new()
	s.action = accion
	s.pressed = false
	Input.parse_input_event(s)


func _cuadros(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _cuadros(8)
	await RenderingServer.frame_post_draw
	var ruta := carpeta.path_join("interacciones_%s.png" % nombre)
	get_viewport().get_texture().get_image().save_png(ruta)
	print("interacciones: foto %s | draw_calls=%d primitivas=%d fps=%d | letrero='%s'" % [ruta,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Engine.get_frames_per_second(), nombre_calle.call("texto_calle")])
