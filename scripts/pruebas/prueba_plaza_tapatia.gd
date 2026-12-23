extends Node
## Prueba de la Plaza Tapatía sobre la Calzada Independencia (losa de la
## Inmolación de Quetzalcóatl, mapa/monumentos/monumentos.json "losa"):
##   1. sube caminando la escalinata poniente hasta el piso de la losa
##   2. camina sobre la losa hacia la boca norte y hacia el pretil: no se cae
##   3. baja por la escalinata oriente
##   4. letrero: arriba «Plaza Tapatía», abajo «Calzada Independencia…» sin el monumento
##   5. un carro maneja por la Calzada por DEBAJO de la losa sin chocar ni treparse
##   6. espera a que pase un Macrobús por debajo y revisa que quepa
## Fotos de cada paso.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --plaza-tapatia-prueba=/ruta/carpeta [--solo=subir,arriba,bajar,letrero,carro,macro]

var ciudad: Ciudad
var jugador: Jugador
var nombre_calle: Node
var monumentos: Monumentos
var carpeta := ""
var solo := PackedStringArray()
var ok := 0
var fallas := 0
var m: Dictionary          ## el monumento (monumentos.json)
var l: Dictionary          ## su losa
var base := 0.0            ## altura de asiento del monumento (real)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--plaza-tapatia-prueba="):
			carpeta = a.trim_prefix("--plaza-tapatia-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
	DirAccess.make_dir_recursive_absolute(carpeta)
	var raiz := get_tree().current_scene
	ciudad = raiz.get_node("Ciudad")
	jugador = raiz.get_node("Jugador")
	nombre_calle = raiz.get_node("NombreCalle")
	monumentos = raiz.get_node("Monumentos")
	for n in ["Streaming", "Peatones", "Transito", "Misiones", "Carreras", "Busqueda"]:
		var nodo := raiz.get_node_or_null(n)
		if nodo:
			nodo.queue_free()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/monumentos/monumentos.json"))
	for x: Dictionary in d["monumentos"]:
		if x["id"] == "quetzalcoatl":
			m = x
	l = m.get("losa", {})
	_correr.call_deferred()


func _check(cond: bool, que: String) -> void:
	if cond:
		ok += 1
		print("plaza_tapatia: OK   ", que)
	else:
		fallas += 1
		print("plaza_tapatia: FALLA ", que)


func _toca(parte: String) -> bool:
	return solo.is_empty() or solo.has(parte)


func _correr() -> void:
	if l.is_empty():
		_check(false, "monumentos.json trae la losa de quetzalcoatl")
		get_tree().quit(1)
		return
	await _ir(_real(0.0, 0.0))  # carga todo y asienta el monumento
	base = Monumentos._base(m)
	print("plaza_tapatia: base %.2f, piso de la losa %.2f (real)" % [base, base + float(l["alto_m"])])
	if _toca("subir"):
		await _caminar("subir", Vector2(float(l["x0"]) - 18.0, 2.0), Vector2(float(l["x0"]) + 6.0, 2.0), true)
	if _toca("arriba"):
		await _arriba()
	if _toca("bajar"):
		await _caminar("bajar", Vector2(float(l["x1"]) - 6.0, -2.0), Vector2(float(l["x1"]) + 18.0, -2.0), false)
	if _toca("letrero"):
		await _letrero()
	if _toca("carro"):
		await _carro()
	if _toca("macro"):
		await _macro()
	print("plaza_tapatia: OK %d / FALLA %d" % [ok, fallas])
	await get_tree().create_timer(5.0).timeout  # que el subidor de la web alcance la última foto
	get_tree().quit(0 if fallas == 0 else 1)


# ---------------------------------------------------------------- marco de la losa

## Punto real de (x', z') del marco de la losa (y = 0).
func _real(xp: float, zp: float) -> Vector3:
	var giro := deg_to_rad(float(m.get("rot", 0.0)) + float(l["giro"]))
	return Vector3(float(m["x"]), 0, float(m["z"])) + Basis(Vector3.UP, giro) * Vector3(xp, 0, zp)


## (x', z') del marco para un punto real.
func _marco(real: Vector3) -> Vector2:
	var giro := deg_to_rad(float(m.get("rot", 0.0)) + float(l["giro"]))
	var q := Basis(Vector3.UP, -giro) * Vector3(real.x - float(m["x"]), 0, real.z - float(m["z"]))
	return Vector2(q.x, q.z)


func _piso_losa() -> float:
	return base + float(l["alto_m"])


# ---------------------------------------------------------------- 1–3. a pie

## Camina de `desde` a `hasta` (marco de la losa). Si `sube`, espera acabar en el
## piso de la losa; si no, en el terreno.
func _caminar(nombre: String, desde: Vector2, hasta: Vector2, sube: bool) -> void:
	var a := _real(desde.x, desde.y)
	var b := _real(hasta.x, hasta.y)
	if sube:
		await _ir(a)
	else:
		await _ir_arriba(a)
	var dir := (b - a).normalized()
	_mirar(dir)
	await _cuadros(10)
	await _foto("%s_1_inicio" % nombre)
	var y0 := ciudad.a_real(jugador.global_position).y
	Input.action_press("mover_adelante")
	var limite := int(((b - a).length() / jugador.config.velocidad_caminar + 5.0) * Engine.physics_ticks_per_second)
	var foto := false
	for paso in limite:
		await get_tree().physics_frame
		var r := ciudad.a_real(jugador.global_position)
		var avance := (Vector3(r.x, 0, r.z) - a).dot(dir)
		if not foto and avance > (b - a).length() * 0.45:
			foto = true
			await _foto("%s_2_escalinata" % nombre)
		if avance >= (b - a).length():
			break
	Input.action_release("mover_adelante")
	await get_tree().create_timer(0.8).timeout
	var r_fin := ciudad.a_real(jugador.global_position)
	var avance_fin := (Vector3(r_fin.x, 0, r_fin.z) - a).dot(dir)
	var esperado := _piso_losa() if sube else Relieve.altura(r_fin.x, r_fin.z)
	print("plaza_tapatia: %s avanzó %.1f / %.1f m; y %.2f -> %.2f (esperado %.2f), en_piso=%s" % [
		nombre, avance_fin, (b - a).length(), y0, r_fin.y, esperado, jugador.is_on_floor()])
	_check(avance_fin >= (b - a).length() - 0.6, "%s: llega caminando sin atorarse" % nombre)
	_check(absf(r_fin.y - esperado) < 0.3, "%s: queda %s (y %.2f, esperado %.2f)" % [
		nombre, "en el piso de la losa" if sube else "abajo en la plaza", r_fin.y, esperado])
	await _foto("%s_3_fin" % nombre)


## Sobre la losa: hacia la boca norte (pretil) y hacia el pretil poniente; no se cae.
func _arriba() -> void:
	for t: Array in [["boca_norte", Vector2(-8.0, -30.0), Vector2(-8.0, float(l["z0"]) - 6.0)],
			["pretil_poniente", Vector2(-5.0, 25.0), Vector2(float(l["x0"]) - 6.0, 25.0)],
			["boca_sur", Vector2(8.0, 30.0), Vector2(8.0, float(l["z1"]) + 6.0)]]:
		var nombre: String = t[0]
		var a := _real(t[1].x, t[1].y)
		var b := _real(t[2].x, t[2].y)
		await _ir_arriba(a)
		var dir := (b - a).normalized()
		_mirar(dir)
		await _cuadros(5)
		Input.action_press("mover_adelante")
		for paso in int(((b - a).length() / jugador.config.velocidad_caminar + 3.0) * Engine.physics_ticks_per_second):
			await get_tree().physics_frame
		Input.action_release("mover_adelante")
		await get_tree().create_timer(0.8).timeout
		var r := ciudad.a_real(jugador.global_position)
		var q := _marco(r)
		print("plaza_tapatia: arriba %s: quedó en x'=%.1f z'=%.1f y=%.2f (losa %.2f)" % [nombre, q.x, q.y, r.y, _piso_losa()])
		_check(absf(r.y - _piso_losa()) < 0.3 and q.x > float(l["x0"]) and q.x < float(l["x1"])
			and q.y > float(l["z0"]) and q.y < float(l["z1"]), "arriba %s: el pretil lo detiene, sigue sobre la losa" % nombre)
		await _foto("arriba_%s" % nombre)
	# junto a la Inmolación, viendo la escultura
	await _ir_arriba(_real(-6.0, -22.0))
	_mirar((_real(0.0, 0.0) - _real(-6.0, -22.0)).normalized())
	await _foto("arriba_inmolacion")


# ---------------------------------------------------------------- 4. letrero

func _letrero() -> void:
	await _ir_arriba(_real(-8.0, 20.0))
	await get_tree().create_timer(1.6).timeout
	var arriba: String = nombre_calle.call("texto_calle")
	var mon_a: String = (nombre_calle.get("_monumento") as Label).text
	print("plaza_tapatia: letrero arriba '%s' | monumento '%s'" % [arriba, mon_a])
	_check(arriba == str(l["nombre"]), "letrero arriba dice «%s» (dice «%s»)" % [l["nombre"], arriba])
	await _foto("letrero_arriba")
	# abajo, en la Calzada poniente, bajo la losa
	await _ir(_real(-11.5, 20.0))
	await get_tree().create_timer(1.6).timeout
	var abajo: String = nombre_calle.call("texto_calle")
	var mon_b: String = (nombre_calle.get("_monumento") as Label).text
	print("plaza_tapatia: letrero abajo '%s' | monumento '%s' | y %.2f" % [abajo, mon_b, ciudad.a_real(jugador.global_position).y])
	_check(abajo.begins_with("Calzada Independencia") or abajo.begins_with("Calz. Independencia"),
		"letrero abajo dice la Calzada (dice «%s»)" % abajo)
	_check(mon_b.is_empty(), "abajo no sale el monumento de arriba (sale «%s»)" % mon_b)
	await _foto("letrero_abajo")


# ---------------------------------------------------------------- 5. carro

## Sedán por la Calzada poniente (sentido sur, como en OSM) de 11 m antes de la
## boca norte a pasar la boca sur.
func _carro() -> void:
	var desde := _real(-12.5, float(l["z0"]) - 11.0)  # al sur de Hidalgo (su crucero trae banquetas)
	var hasta := _real(-11.0, float(l["z1"]) + 15.0)
	await _ir(desde)
	var c: Carro = (load("res://escenas/vehiculos/Carro.tscn") as PackedScene).instantiate()
	get_tree().current_scene.add_child(c)
	var dir := (hasta - desde).normalized()
	c.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)),
		ciudad.a_escena(Vector3(desde.x, Relieve.altura(desde.x, desde.z) + 0.8, desde.z)))
	await _cuadros(10)
	jugador.global_position = c.lugar_para_bajar(jugador)
	c.subir(jugador)
	await _cuadros(10)
	var max_alto := 0.0
	var max_incl := 0.0
	var foto := false
	Input.action_press("mover_adelante")
	var t0 := Time.get_ticks_msec()
	var llego := false
	for i in int(25.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		var r := ciudad.a_real(c.global_position)
		max_alto = maxf(max_alto, r.y - Relieve.altura(r.x, r.z))
		max_incl = maxf(max_incl, rad_to_deg(c.global_basis.y.angle_to(Vector3.UP)))
		var q := _marco(r)
		# volante: que siga la Calzada (x' de su eje)
		var desvio := q.x - lerpf(-12.7, -11.3, clampf((q.y + 36.0) / 90.0, 0.0, 1.0))
		Input.action_release("mover_izq")
		Input.action_release("mover_der")
		if desvio > 0.8:
			Input.action_press("mover_izq")
		elif desvio < -0.8:
			Input.action_press("mover_der")
		if not foto and q.y > 0.0:
			foto = true
			await _foto("carro_bajo_losa")
		if (Vector3(r.x, 0, r.z) - desde).dot(dir) >= (hasta - desde).length():
			llego = true
			break
	Input.action_release("mover_adelante")
	Input.action_release("mover_izq")
	Input.action_release("mover_der")
	var r_fin := ciudad.a_real(c.global_position)
	var q_fin := _marco(r_fin)
	print("plaza_tapatia: carro llegó=%s en x'=%.1f z'=%.1f tras %.1f s, altura máx sobre el terreno %.2f, inclinación máx %.1f°" % [
		llego, q_fin.x, q_fin.y, (Time.get_ticks_msec() - t0) / 1000.0, max_alto, max_incl])
	_check(llego, "carro: pasa por debajo de la losa de boca a boca")
	_check(max_alto < 1.4 and max_incl < 15.0, "carro: no se trepa ni choca con la losa (alto %.2f, incl %.1f°)" % [max_alto, max_incl])
	await _foto("carro_salida")
	c.bajar()
	await _cuadros(5)
	c.queue_free()


# ---------------------------------------------------------------- 6. Macrobús

func _macro() -> void:
	var lista := get_tree().current_scene.find_children("*", "VehiculosLinea", true, false)
	if lista.is_empty():
		_check(false, "macro: hay nodo VehiculosLinea")
		return
	var vl: VehiculosLinea = lista[0]
	await _ir(_real(-1.0, float(l["z0"]) - 12.0))
	_mirar((_real(-1.0, 20.0) - _real(-1.0, float(l["z0"]) - 12.0)).normalized())
	var visto := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 200000 and not visto:
		await get_tree().create_timer(0.25).timeout
		for v: Dictionary in vl.visibles:
			if v.get("tipo", "") != "camion":
				continue
			var p2: Vector2 = v.get("pos", Vector2.INF)  # (x, z) reales
			var p := Vector3(p2.x, Relieve.altura(p2.x, p2.y), p2.y)
			var q := _marco(p)
			if q.x > float(l["x0"]) and q.x < float(l["x1"]) and q.y > float(l["z0"]) + 5.0 and q.y < float(l["z1"]) - 5.0:
				visto = true
				var techo := p.y + 3.4
				print("plaza_tapatia: Macrobús bajo la losa en x'=%.1f z'=%.1f, y %.2f, techo ≈ %.2f, losa abajo %.2f" % [
					q.x, q.y, p.y, techo, _piso_losa() - float(l.get("grueso_m", 0.9))])
				_check(techo < _piso_losa() - float(l.get("grueso_m", 0.9)) - 0.3, "macro: el camión cabe bajo la losa")
				await _foto("macro_bajo_losa")
				break
	if not visto:
		print("plaza_tapatia: (no pasó ningún Macrobús bajo la losa en 200 s; visibles: %s)" % [vl.visibles])
		_check(false, "macro: pasa un Macrobús por debajo")


# ---------------------------------------------------------------- útiles

## Lleva al jugador a (x, z) reales sobre el terreno y espera a que cargue todo.
func _ir(real: Vector3, alto := -INF) -> void:
	var y := Relieve.altura(real.x, real.z) + 1.0 if alto == -INF else alto
	jugador.global_position = ciudad.a_escena(Vector3(real.x, y, real.z))
	jugador.velocity = Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	var quietos := 0
	while Time.get_ticks_msec() - t0 < 90000:
		await get_tree().process_frame
		if quietos < 2:  # hasta que carguen cuadros y losa, se queda en su lugar (no cae al túnel)
			jugador.global_position = ciudad.a_escena(Vector3(real.x, y, real.z))
			jugador.velocity = Vector3.ZERO
		var pend := ciudad.cuadros_pendientes() + int(monumentos.estadisticas()["cargando"]) + (0 if monumentos.asentados() else 1)
		quietos = quietos + 1 if pend == 0 else 0
		if quietos > 30 and Time.get_ticks_msec() - t0 > 2000:
			break
	for i in 30:
		await get_tree().physics_frame
		jugador.velocity.x = 0.0
		jugador.velocity.z = 0.0


## Como _ir, pero sobre la losa.
func _ir_arriba(real: Vector3) -> void:
	await _ir(real, _piso_losa() + 0.6)


func _mirar(dir: Vector3) -> void:
	var giro := atan2(-dir.x, -dir.z)
	(jugador.get_node("PivoteCamara") as Node3D).rotation.y = giro
	(jugador.get_node("Modelo") as Node3D).rotation.y = giro


func _cuadros(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _foto(nombre: String) -> void:
	await _cuadros(8)
	await RenderingServer.frame_post_draw
	var ruta := carpeta.path_join("plaza_tapatia_%s.png" % nombre)
	get_viewport().get_texture().get_image().save_png(ruta)
	print("plaza_tapatia: foto %s | draw_calls=%d primitivas=%d fps=%d | letrero='%s'" % [ruta,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Engine.get_frames_per_second(), nombre_calle.call("texto_calle")])
