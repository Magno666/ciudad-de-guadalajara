extends Node
## Prueba de física del jugador con el juego corriendo (números + fotos):
##   a) APARICIÓN: hace reaparecer al jugador (AparicionSegura.colocar) en puntos
##      problemáticos —el Hospital del Santo Curita (Centro Barranquitas), la
##      colonia Barranquitas, los otros hospitales, guaridas y puntos al azar— y
##      revisa que quede libre (con piso, sin empalmarse, sin encierro) y que
##      pueda caminar 10 m. También dice si el método viejo (banqueta más cercana
##      sin revisar la física) lo dejaba en un lugar malo.
##   b) BANQUETAS: camina perpendicular contra varias guarniciones y revisa que
##      suba; y contra fachadas, que NO se trepe a la pared.
##   c) CARRO: cruza un bordillo de frente y revisa que pase sin atorarse.
##   d) DESATORADOR: mete al jugador dentro de un edificio y revisa que lo saque.
##   e) ESQUINA Morelos × 16 de Septiembre (junto a la Catedral, reporte:
##      «pared invisible»): camina en 16 direcciones y dice con qué choca.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --fisica-prueba=/ruta/carpeta [--solo=aparicion,banqueta,carro,desatorador,esquina,recorrido]
## Imprime "fisica: OK n / FALLA m" al final y sale con código 0/1.

## Puntos REALES (x este, z sur; m desde la Catedral) [nombre, x, z].
const PUNTOS := [
	["Hospital del Santo Curita (Centro Barranquitas)", 594.0, -1034.0],
	["Corazón de manzana en Centro Barranquitas (a 42 m de la calle)", 572.0, -1040.0],
	["Barranquitas (nodo OSM de la colonia)", 524.8, -1832.3],
	["Alcalde Barranquitas", 1057.1, -1868.7],
	["Clínica San Funado", 2156.0, 691.0],
	["Cruz Verdolaga", -1781.0, 260.0],
	["Guarida Santa Tere", -1767.0, -510.8],
	["Guarida Analco", 714.3, 765.0],
]
const AL_AZAR := 6
const RADIO_AZAR := 3000.0

var ciudad: Ciudad
var jugador: Jugador
var segura: AparicionSegura
var carpeta := ""
var solo := PackedStringArray()
var ok := 0
var fallas := 0
var _azar := RandomNumberGenerator.new()
var _atorones_foto := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fisica-prueba="):
			carpeta = a.trim_prefix("--fisica-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
	DirAccess.make_dir_recursive_absolute(carpeta)
	_azar.seed = 20261219
	var raiz := get_tree().current_scene
	ciudad = raiz.get_node("Ciudad")
	jugador = raiz.get_node("Jugador")
	for n in ["Streaming", "Peatones", "Transito", "Misiones", "Carreras", "Busqueda"]:
		var nodo := raiz.get_node_or_null(n)
		if nodo:
			nodo.queue_free()
	_correr.call_deferred()


func _check(cond: bool, que: String) -> void:
	if cond:
		ok += 1
		print("fisica: OK    ", que)
	else:
		fallas += 1
		print("fisica: FALLA ", que)


func _toca(parte: String) -> bool:
	return solo.is_empty() or solo.has(parte)


func _correr() -> void:
	await _cuadros(5)
	segura = get_tree().current_scene.get_node("AparicionSegura")
	segura.config.desatorador_activo = false  # que no se meta en las pruebas b y c
	print("fisica: jugador floor_max_angle=%.0f° snap=%.2f safe_margin=%.3f escalón=%.2f m, capa=%d máscara=%d" % [
		rad_to_deg(jugador.floor_max_angle), jugador.floor_snap_length, jugador.safe_margin,
		jugador.config.altura_escalon, jugador.collision_layer, jugador.collision_mask])
	if _toca("aparicion"):
		await _aparicion()
	if _toca("banqueta"):
		await _banquetas()
	if _toca("carro"):
		await _carro()
	if _toca("desatorador"):
		await _desatorador()
	if _toca("esquina"):
		await _esquina()
	if _toca("recorrido"):
		await _recorridos()
	print("fisica: OK %d / FALLA %d" % [ok, fallas])
	get_tree().quit(0 if fallas == 0 else 1)


# ---------------------------------------------------------------- a) aparición

func _aparicion() -> void:
	var lista := PUNTOS.duplicate()
	for i in AL_AZAR:
		var ang := _azar.randf() * TAU
		var r := sqrt(_azar.randf()) * RADIO_AZAR
		lista.append(["al azar %d" % (i + 1), cos(ang) * r, sin(ang) * r])
	var malos_viejo := 0
	for p in lista:
		var real := Vector3(p[1], 0.0, p[2])
		var escena := ciudad.a_escena(Vector3(real.x, ciudad.altura_en(real) + 1.0, real.z))
		var t0 := Time.get_ticks_msec()
		var quedo := await segura.colocar(escena, "prueba")
		var ms := Time.get_ticks_msec() - t0
		# método viejo: banqueta más cercana sin revisar la física
		var viejo := _banqueta_vieja(ciudad.a_escena(real))
		var descartes := segura.descartes.duplicate()
		var viejo_ok := not is_nan(viejo.x) and not is_nan(segura.validar(viejo, 2).x)
		var crudo_ok := not is_nan(segura.validar(ciudad.a_escena(real), 2).x)
		if not viejo_ok:
			malos_viejo += 1
		await _cuadros(10)
		for i in 20:
			await get_tree().physics_frame
		var pies := jugador.global_position
		var libre := not segura.empalmado(pies) and segura.rayos_libres(pies) >= 1
		var a_banqueta := _dist_banqueta(pies)
		var en_piso := jugador.is_on_floor()
		var real_pies := ciudad.a_real(pies)  # (el origen se recorre al teletransportar lejos)
		var dist := Vector2(real_pies.x - real.x, real_pies.z - real.z).length()
		var camino := await _caminar_10(pies)
		print("fisica: aparición '%s' → a %.1f m del punto pedido, %d revisados %s, %d ms; punto crudo %s, método viejo %s; en_piso=%s libre=%s caminó %.1f m" % [
			p[0], dist, segura.revisados, descartes, ms, "libre" if crudo_ok else "MALO (dentro/encerrado/sin piso)",
			"libre" if viejo_ok else "MALO", en_piso, libre, camino])
		_check(en_piso and libre, "aparición '%s': queda en el piso y libre" % p[0])
		_check(a_banqueta <= 3.0, "aparición '%s': queda en la banqueta/calle (a %.1f m del eje de banqueta)" % [p[0], a_banqueta])
		_check(camino >= 10.0, "aparición '%s': camina 10 m (%.1f)" % [p[0], camino])
		if str(p[0]).begins_with("Hospital del Santo"):
			await _foto("a_santo_curita")
	print("fisica: el método viejo dejaba %d de %d puntos en lugar malo" % [malos_viejo, lista.size()])


func _dist_banqueta(p: Vector3) -> float:
	var mejor := INF
	var cuadros := ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var local := nodo.to_local(p)
		for i in range(0, pts.size() - 1, 2):
			var q := Geometry3D.get_closest_point_to_segment(local, pts[i], pts[i + 1])
			mejor = minf(mejor, Vector2(q.x - local.x, q.z - local.z).length())
	return mejor


## Lo que hacía combate.gd antes: el punto más cercano a los ejes de banqueta.
func _banqueta_vieja(p: Vector3) -> Vector3:
	var mejor := Vector3(NAN, NAN, NAN)
	var mejor_d := 120.0 * 120.0
	var cuadros := ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var local := nodo.to_local(p)
		for i in range(0, pts.size() - 1, 2):
			var q := Geometry3D.get_closest_point_to_segment(local, pts[i], pts[i + 1])
			var dd := Vector2(q.x - local.x, q.z - local.z).length_squared()
			if dd < mejor_d:
				mejor_d = dd
				mejor = nodo.to_global(q)
	return mejor


## Intenta caminar 10 m en la dirección más abierta; devuelve cuánto avanzó.
func _caminar_10(desde: Vector3) -> float:
	var espacio := jugador.get_world_3d().direct_space_state
	var mejor_dir := Vector3.FORWARD
	var mejor_l := -1.0
	for i in 16:
		var ang := TAU * i / 16.0
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var o := desde + Vector3.UP * 1.0
		var q := PhysicsRayQueryParameters3D.create(o, o + d * 14.0, jugador.collision_mask, [jugador.get_rid()])
		var g := espacio.intersect_ray(q)
		var l := 14.0 if g.is_empty() else o.distance_to(g["position"])
		if l > mejor_l:
			mejor_l = l
			mejor_dir = d
	_mirar(mejor_dir)
	Input.action_press("mover_adelante")
	var lejos := 0.0
	for i in int(7.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		var p := jugador.global_position
		lejos = maxf(lejos, Vector2(p.x - desde.x, p.z - desde.z).length())
		if lejos >= 10.5:
			break
	Input.action_release("mover_adelante")
	await _quieto()
	return lejos


# ---------------------------------------------------------------- b) banquetas

## Muestras de guarnición, en coordenadas REALES (pasar por _esc al usarlas):
## [punto en la calle (pies), dirección hacia la banqueta, altura del piso de la
## calle, altura de la banqueta, punto del eje de banqueta].
func _muestras_guarnicion(centro_real: Vector3, cuantas: int, con_espacio_atras := 0.0) -> Array:
	await _ir(centro_real)
	var espacio := jugador.get_world_3d().direct_space_state
	var salida: Array = []
	var cuadros := ciudad.cuadros_actuales()
	var centro := ciudad.a_escena(centro_real)
	var tramos: Array = []
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, pts.size() - 1, 2):
			var a := nodo.to_global(pts[i])
			var b := nodo.to_global(pts[i + 1])
			if a.distance_to(b) < 12.0:
				continue
			var m := (a + b) * 0.5
			var d := Vector2(m.x - centro.x, m.z - centro.z).length()
			if d < 220.0:
				tramos.append([d, a, b])
	tramos.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for t in tramos:
		if salida.size() >= cuantas:
			break
		var a: Vector3 = t[1]
		var b: Vector3 = t[2]
		var eje := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var lado := Vector3(-eje.z, 0, eje.x)
		for f in [0.5, 0.3, 0.7]:
			var m := a.lerp(b, f)
			var f_m := _piso(espacio, m)
			var hecho := false
			for s in [1.0, -1.0]:
				var calle := m + lado * float(s) * 3.3
				var f_c := _piso(espacio, calle)
				if is_nan(f_m) or is_nan(f_c):
					continue
				var dif := f_m - f_c
				if dif < 0.1 or dif > 0.35:
					continue
				var pies := Vector3(calle.x, f_c, calle.z)
				var hacia := -lado * float(s)
				# camino limpio (sin poste/árbol/bote/carro): cápsula por arriba de la guarnición
				if segura.empalmado(pies) or not _camino_libre(espacio, pies + Vector3.UP * 0.45, hacia, 3.6):
					continue
				if con_espacio_atras > 0.0 and not _camino_libre(espacio, Vector3(m.x, f_m + 0.45, m.z), hacia, con_espacio_atras):
					continue
				# en coordenadas REALES: el origen se recorre si el jugador se aleja
				var o := ciudad.origen
				salida.append([pies + o, hacia, f_c + o.y, f_m + o.y, Vector3(m.x, f_m, m.z) + o])
				hecho = true
				break
			if hecho:
				break
	return salida


func _banquetas() -> void:
	var total := 0
	var subio_n := 0
	var rectas_falla := 0
	var centros := [Vector3(60, 0, 120), Vector3(594, 0, -1034), Vector3(-900, 0, 400)]
	for a in OS.get_cmdline_user_args():
		if a == "--solo-colonia":
			centros = [Vector3(-900, 0, 400)]
	for centro in centros:
		var muestras: Array = await _muestras_guarnicion(centro, 4)
		print("fisica: banquetas cerca de %s: %d muestras limpias" % [centro, muestras.size()])
		var foto := false
		for mu in muestras:
			for modo in ["camina", "corre", "camina 45°"]:
				var r: Array = await _contra_guarnicion(mu, modo, not foto)
				foto = true
				total += 1
				if r[0]:
					subio_n += 1
				elif not str(modo).ends_with("45°"):
					rectas_falla += 1
	_check(total >= 6, "hay al menos 6 guarniciones limpias para probar (%d)" % total)
	_check(subio_n == total, "a pie sube todas las banquetas, caminando, corriendo y en diagonal (%d / %d)" % [subio_n, total])
	await _paredes()


## Camina (o corre, o en diagonal) desde la calle hacia la banqueta. [subió, avance, alto]
func _contra_guarnicion(mu_real: Array, modo: String, con_foto: bool) -> Array:
	var mu := _esc(mu_real)
	var pies: Vector3 = mu[0]
	var hacia: Vector3 = mu[1]
	var f_c: float = mu[2]
	var f_m: float = mu[3]
	var dir := hacia.rotated(Vector3.UP, deg_to_rad(45.0)) if modo.ends_with("45°") else hacia
	if dir != hacia and not _camino_libre(jugador.get_world_3d().direct_space_state, pies + Vector3.UP * 0.45, dir, 4.7):
		# en diagonal se topa con una pared (esquina de una casa): no es prueba de banqueta
		print("fisica: guarnición de %.2f m (%s): en diagonal hay pared, no cuenta" % [f_m - f_c, modo])
		return [true, 0.0, 0.0]
	jugador.global_position = pies + Vector3.UP * 0.05
	jugador.velocity = Vector3.ZERO
	_mirar(dir)
	await _quieto()
	var y0 := jugador.global_position.y
	Input.action_press("mover_adelante")
	if modo == "corre":
		Input.action_press("correr")
	var max_y := y0
	for i in int(3.5 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		max_y = maxf(max_y, jugador.global_position.y)
		if con_foto and (jugador.global_position - pies).dot(hacia) > 1.9:
			con_foto = false
			await _foto("b_banqueta_%s" % modo.replace(" ", "_").replace("°", ""))
		if (jugador.global_position - pies).dot(hacia) >= 3.3:
			break  # ya está en el eje de la banqueta
	Input.action_release("mover_adelante")
	Input.action_release("correr")
	await _quieto()
	var p := jugador.global_position
	var avance := (p - pies).dot(hacia)
	var arriba := p.y - f_c
	var alto := f_m - f_c
	var subio := avance > 2.6 and arriba > alto * 0.6 and max_y - y0 > alto * 0.6
	var f_fin := _piso(jugador.get_world_3d().direct_space_state, p)
	if not subio and avance >= 3.2 and not is_nan(f_fin) and f_fin - f_c < alto * 0.6:
		# en diagonal llegó a donde ya no hay banqueta (el corte del cruce): no cuenta
		print("fisica: guarnición de %.2f m (%s): llegó a un tramo sin banqueta (cruce), no cuenta" % [alto, modo])
		return [true, avance, arriba]
	if not subio:
		var espacio := jugador.get_world_3d().direct_space_state
		var params := PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.37
		cap.height = 1.8
		params.shape = cap
		params.collision_mask = jugador.collision_mask
		params.exclude = [jugador.get_rid()]
		params.transform = Transform3D(Basis(), p + Vector3.UP * 0.92 + dir * 0.05)
		print("fisica:   (no subió: la cápsula toca %s; escalones subidos %d)" % [_describir(espacio.get_rest_info(params)), jugador.escalones_subidos])
	print("fisica: guarnición de %.2f m (%s): avanzó %.2f m hacia la banqueta, quedó %.2f m arriba de la calle (máx %.2f), en_piso=%s → %s" % [
		alto, modo, avance, arriba, max_y - y0, jugador.is_on_floor(), "SUBE" if subio else "NO SUBE"])
	return [subio, avance, arriba]


## Desde la banqueta contra la fachada: no se trepa.
func _paredes() -> void:
	await _ir(Vector3(60, 0, 120))
	var espacio := jugador.get_world_3d().direct_space_state
	var cuadros := ciudad.cuadros_actuales()
	var probadas := 0
	var trepo := 0
	var centro := jugador.global_position
	for k in cuadros:
		if probadas >= 4:
			break
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, pts.size() - 1, 2):
			if probadas >= 4:
				break
			var a := nodo.to_global(pts[i])
			var b := nodo.to_global(pts[i + 1])
			if a.distance_to(b) < 12.0 or Vector2(a.x - centro.x, a.z - centro.z).length() > 200.0:
				continue
			var m := (a + b) * 0.5
			var eje := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var lado := Vector3(-eje.z, 0, eje.x)
			for s in [1.0, -1.0]:
				var o := Vector3(m.x, _piso(espacio, m) + 1.0, m.z)
				if is_nan(o.y):
					break
				var q := PhysicsRayQueryParameters3D.create(o, o + lado * s * 3.0, 1, [jugador.get_rid()])
				var g := espacio.intersect_ray(q)
				if g.is_empty() or (g["collider"] is PhysicsBody3D and not g["collider"] is StaticBody3D):
					continue
				if absf((g["normal"] as Vector3).y) > 0.3 or o.distance_to(g["position"]) < 1.0:
					continue
				jugador.global_position = Vector3(m.x, o.y - 0.95, m.z)
				jugador.velocity = Vector3.ZERO
				_mirar(lado * s)
				await _quieto()
				var y0 := jugador.global_position.y
				Input.action_press("mover_adelante")
				var max_y := y0
				for f in int(2.0 * Engine.physics_ticks_per_second):
					await get_tree().physics_frame
					max_y = maxf(max_y, jugador.global_position.y)
				Input.action_release("mover_adelante")
				await _quieto()
				probadas += 1
				if max_y - y0 > 0.45:
					trepo += 1
				print("fisica: contra la fachada a %.1f m: subió máx %.2f m" % [o.distance_to(g["position"]), max_y - y0])
				if probadas == 1:
					await _foto("b_fachada")
				break
	_check(probadas >= 2 and trepo == 0, "no se trepa a las paredes (%d probadas, %d treparon)" % [probadas, trepo])


# ---------------------------------------------------------------- c) carro

func _carro() -> void:
	var muestras: Array = []
	for centro in [Vector3(60, 0, 120), Vector3(-300, 0, 300), Vector3(594, 0, -1034), Vector3(-900, 0, 400)]:
		muestras = await _muestras_guarnicion(centro, 1, 9.0)
		if not muestras.is_empty():
			break
	_check(not muestras.is_empty(), "carro: hay un bordillo con espacio atrás para cruzarlo")
	if muestras.is_empty():
		return
	var mu: Array = _esc(muestras[0])
	var pies: Vector3 = mu[0]
	var hacia: Vector3 = mu[1]
	var f_c: float = mu[2]
	var f_m: float = mu[3]
	var bordillo: Vector3 = mu[4] - hacia * 1.25
	var carro := _un_carro()
	var salida := bordillo - hacia * 3.6  # calles de 8 m: más atrás quedaría encimado en la banqueta de enfrente
	salida.y = f_c + 0.8
	carro.global_transform = Transform3D(Basis(Vector3.UP, atan2(-hacia.x, -hacia.z)), salida)
	carro.linear_velocity = Vector3.ZERO
	carro.angular_velocity = Vector3.ZERO
	var y_puesto := carro.global_position.y
	for i in 30:
		await get_tree().physics_frame
	print("fisica: carro puesto en y=%.2f (calle %.2f), a los 30 cuadros y=%.2f, dormido=%s, capa=%d máscara=%d" % [
		y_puesto, f_c, carro.global_position.y, carro.sleeping, carro.collision_layer, carro.collision_mask])
	jugador.global_position = carro.lugar_para_bajar(jugador)
	carro.subir(jugador)
	await _cuadros(10)
	var x0 := carro.global_position
	var y_min := x0.y
	var max_incl := 0.0
	var foto := false
	Input.action_press("mover_adelante")
	var pasado := 0.0
	for i in int(5.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		max_incl = maxf(max_incl, rad_to_deg(carro.global_basis.y.angle_to(Vector3.UP)))
		y_min = minf(y_min, carro.global_position.y)
		pasado = (carro.global_position - bordillo).dot(hacia)
		if not foto and pasado > -1.0:
			foto = true
			await _foto("c_carro_bordillo")
		if pasado > 4.0:
			break
	Input.action_release("mover_adelante")
	var kmh := carro.linear_velocity.length() * 3.6
	print("fisica: carro cruzando bordillo de %.2f m: el centro pasó %.1f m del bordillo, %.0f km/h al final, inclinación máx %.1f°, recorrió %.1f m" % [
		f_m - f_c, pasado, kmh, max_incl, carro.global_position.distance_to(x0)])
	_check(pasado > 2.0, "carro: cruza el bordillo sin atorarse (%.1f m pasado)" % pasado)
	_check(max_incl < 25.0, "carro: no se voltea (%.1f°)" % max_incl)
	var y_fin := carro.global_position.y
	print("fisica: carro: y al salir %.2f, mínima %.2f, final %.2f (banqueta %.2f)" % [x0.y, y_min, y_fin, f_m])
	_check(y_min > f_c - 0.6 and y_fin > f_m - 0.6, "carro: no se hunde bajo el piso")
	carro.bajar()
	await _cuadros(5)
	carro.queue_free()


## Un sedán nuevo (los estacionados se quedan donde los puso su nodo).
func _un_carro() -> Carro:
	var c: Carro = (load("res://escenas/vehiculos/Carro.tscn") as PackedScene).instantiate()
	get_tree().current_scene.add_child(c)
	return c


# ---------------------------------------------------------------- d) desatorador

func _desatorador() -> void:
	segura.config.desatorador_activo = true
	# un punto dentro de un edificio: el punto crudo del hospital, si está adentro;
	# si no, se busca alrededor uno encerrado
	await _ir(Vector3(594, 0, -1034))
	var adentro := Vector3(NAN, NAN, NAN)
	var base := jugador.global_position
	for r in range(0, 60, 3):
		for i in 12:
			var ang := TAU * i / 12.0
			var q := base + Vector3(cos(ang), 0, sin(ang)) * r
			q.y = ciudad.altura_escena(q) + 0.1
			if segura.rayos_libres(q) == 0:
				adentro = q
				break
		if not is_nan(adentro.x):
			break
	_check(not is_nan(adentro.x), "desatorador: hay un punto dentro de un edificio para probar")
	if is_nan(adentro.x):
		return
	var antes := segura.rescates
	jugador.global_position = adentro + Vector3.UP * 0.2
	jugador.velocity = Vector3.ZERO
	await _foto("d_adentro")
	var t := 0
	while segura.rescates == antes and t < int(8.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		t += 1
	while segura.ocupado():
		await get_tree().process_frame
	await _quieto()
	var p := jugador.global_position
	var libre := segura.rayos_libres(p) >= 1 and not segura.empalmado(p)
	print("fisica: desatorador: %d rescates (%s) en %.1f s de juego, quedó a %.1f m, libre=%s" % [
		segura.rescates - antes, segura.ultimo_motivo, t / float(Engine.physics_ticks_per_second),
		Vector2(p.x - adentro.x, p.z - adentro.z).length(), libre])
	_check(segura.rescates > antes and libre, "desatorador: lo saca de adentro del edificio")
	await _foto("d_afuera")
	# empujando una pared libre NO debe sacarlo
	segura.rescates = 0
	var camino := await _caminar_10(p)
	var desde := jugador.global_position
	_mirar(Vector3.RIGHT)
	var muestras: Array = await _muestras_guarnicion(ciudad.a_real(desde), 6)
	muestras = muestras.filter(func(m: Array) -> bool: return not is_nan(segura.validar(_esc(m)[4], segura.config.min_rayos_libres).x))
	if not muestras.is_empty():
		var mu: Array = _esc(muestras[0])
		# contra una pared: de la banqueta hacia la fachada 6 s
		jugador.global_position = (mu[4] as Vector3) + Vector3.UP * 0.05
		_mirar(mu[1])
		Input.action_press("mover_adelante")
		for i in int(6.0 * Engine.physics_ticks_per_second):
			await get_tree().physics_frame
		Input.action_release("mover_adelante")
		if segura.rescates > 0:
			print("fisica: desatorador: lo movió empujando la pared en %s (%s)" % [ciudad.a_real(mu[4] as Vector3), segura.ultimo_motivo])
		_check(segura.rescates == 0, "desatorador: empujar una pared estando libre no lo teletransporta (%d)" % segura.rescates)
	print("fisica: tras desatorar caminó %.1f m" % camino)
	segura.config.desatorador_activo = false


# ---------------------------------------------------------------- e) esquina

const ESQUINA_MORELOS := Vector3(-54.5, 0, 31.1)  ## Calle Morelos × Av. 16 de Septiembre (nodo OSM)

func _esquina() -> void:
	var bloqueos := 0
	var invisibles := 0
	var foto := 0
	for desde_off in [Vector3.ZERO]:
		await _ir(ESQUINA_MORELOS + desde_off)
		var inicio := jugador.global_position
		var espacio := jugador.get_world_3d().direct_space_state
		for i in 16:
			var ang := TAU * i / 16.0
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			# qué hay enfrente (cápsula por arriba de un escalón)
			var params := PhysicsShapeQueryParameters3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.35
			cap.height = 1.4
			params.shape = cap
			params.transform = Transform3D(Basis(), inicio + Vector3.UP * 1.1)
			params.collision_mask = jugador.collision_mask
			params.exclude = [jugador.get_rid()]
			params.motion = dir * 12.0
			var r := espacio.cast_motion(params)
			var que := "nada"
			var dist_choque := 12.0
			if r.size() == 2 and r[1] < 1.0:
				dist_choque = 12.0 * r[1]
				params.transform = params.transform.translated(dir * 12.0 * r[1])
				params.motion = Vector3.ZERO
				var info := espacio.get_rest_info(params)
				que = _describir(info)
			# y camina
			jugador.global_position = inicio
			jugador.velocity = Vector3.ZERO
			_mirar(dir)
			await _quieto()
			Input.action_press("mover_adelante")
			var lejos := 0.0
			for f in int(4.5 * Engine.physics_ticks_per_second):
				await get_tree().physics_frame
				var p := jugador.global_position
				lejos = maxf(lejos, Vector2(p.x - inicio.x, p.z - inicio.z).length())
				if lejos >= 10.0:
					break
			Input.action_release("mover_adelante")
			var atorado := lejos < minf(dist_choque, 10.0) - 1.0
			if lejos < 9.5:
				bloqueos += 1
			if atorado:
				invisibles += 1
				if foto < 3:
					foto += 1
					await _foto("e_esquina_atorado_%d" % foto)
			print("fisica: esquina %s dir %3d°: caminó %.1f m; cápsula choca a %.1f m con %s%s" % [
				ciudad.a_real(inicio).snapped(Vector3.ONE * 0.1), int(rad_to_deg(ang)), lejos, dist_choque, que,
				"  ← SE ATORÓ ANTES DE LO QUE CHOCA" if atorado else ""])
		jugador.global_position = inicio
		await _quieto()
		if desde_off == Vector3.ZERO:
			await _foto("e_esquina")
	print("fisica: esquina: %d caminatas cortas (pared/edificio de verdad o algo), %d atoradas sin causa" % [bloqueos, invisibles])
	_check(invisibles == 0, "esquina Morelos × 16 de Septiembre: no se atora antes de lo que choca (%d)" % invisibles)


## A lo largo de Morelos hacia el poniente (los locales amarillos a la derecha,
## el edificio alto al fondo: como en la captura de prueba), de regreso, y por
## 16 de Septiembre. Cada atorón dice con qué chocó y toma foto.
func _recorridos() -> void:
	var total := 0
	for ruta in [[Vector3(10, 0, 30.0), Vector3(-85, 0, 33.0)], [Vector3(-85, 0, 33.0), Vector3(10, 0, 30.0)],
			[Vector3(-56, 0, 110), Vector3(-60, 0, -50)], [Vector3(-40, 0, 45), Vector3(-75, 0, 20)]]:
		var r: Array = await _recorrer(ruta[0], ruta[1])
		total += int(r[0])
	print("fisica: recorridos por la esquina: %d atorones (ver fotos e_atoron_*)" % total)


## Camina de `desde` a `hasta` (reales) corriendo; cada vez que se queda casi
## quieto 1 s dice con qué choca la cápsula enfrente. [atorones sin causa visible]
func _recorrer(desde: Vector3, hasta: Vector3) -> Array:
	await _ir(desde)
	var largo := Vector2(hasta.x - desde.x, hasta.z - desde.z).length()
	var dir := (hasta - desde).normalized()
	dir.y = 0.0
	_mirar(dir)
	var inicio := jugador.global_position
	Input.action_press("mover_adelante")
	Input.action_press("correr")
	var quieto := 0
	var atorones := 0
	var anterior := inicio
	var avance := 0.0
	for f in int((largo / jugador.config.velocidad_correr + 8.0) * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		_mirar(dir)
		var p := jugador.global_position
		avance = (p - inicio).dot(dir)
		if avance >= largo - 1.0:
			break
		quieto = quieto + 1 if Vector2(p.x - anterior.x, p.z - anterior.z).length() < 0.02 else 0
		anterior = p
		if quieto == Engine.physics_ticks_per_second:
			atorones += 1
			var espacio := jugador.get_world_3d().direct_space_state
			var params := PhysicsShapeQueryParameters3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.37
			cap.height = 1.8
			params.shape = cap
			params.collision_mask = jugador.collision_mask
			params.exclude = [jugador.get_rid()]
			params.transform = Transform3D(Basis(), p + Vector3.UP * 0.9 + dir * 0.05)
			var info := espacio.get_rest_info(params)
			print("fisica: recorrido %s → %s: atorado en %s (avance %.1f m), choca con %s" % [
				desde, hasta, ciudad.a_real(p).snapped(Vector3.ONE * 0.1), avance, _describir(info)])
			_atorones_foto += 1
			if _atorones_foto <= 4:
				await _foto("e_atoron_%d" % _atorones_foto)
			# rodearlo de lado para seguir
			jugador.global_position = p + dir.cross(Vector3.UP) * 1.0
			quieto = 0
	Input.action_release("mover_adelante")
	Input.action_release("correr")
	print("fisica: recorrido %s → %s: avanzó %.1f / %.1f m, %d atorones" % [desde, hasta, avance, largo, atorones])
	return [atorones]


func _describir(info: Dictionary) -> String:
	if info.is_empty():
		return "?"
	var obj := instance_from_id(info["collider_id"])
	var nombre := "cuerpo sin nodo (mobiliario cercano, capa %s)" % _capas_de(info["rid"])
	if obj is Node:
		nombre = "%s (%s)" % [(obj as Node).get_path(), (obj as Node).get_class()]
	return "%s en %s normal %s" % [nombre, ciudad.a_real(info["point"]).snapped(Vector3.ONE * 0.1), (info["normal"] as Vector3).snapped(Vector3.ONE * 0.01)]


func _capas_de(rid: RID) -> String:
	var capa := PhysicsServer3D.body_get_collision_layer(rid)
	var l: PackedStringArray = []
	for b in 32:
		if capa & (1 << b):
			l.append(str(b + 1))
	return ",".join(l)


# ---------------------------------------------------------------- útiles

## Muestra de guarnición (reales) → escena actual.
func _esc(mu: Array) -> Array:
	var o := ciudad.origen
	return [(mu[0] as Vector3) - o, mu[1], float(mu[2]) - o.y, float(mu[3]) - o.y, (mu[4] as Vector3) - o]


func _piso(espacio: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var s := ciudad.altura_escena(p)
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, s + 1.5, p.z), Vector3(p.x, s - 1.0, p.z), 1, [jugador.get_rid()])
	var g := espacio.intersect_ray(q)
	if g.is_empty() or (g["normal"] as Vector3).y < 0.9:
		return NAN
	if g["collider"] is PhysicsBody3D and not g["collider"] is StaticBody3D:
		return NAN
	return (g["position"] as Vector3).y


func _camino_libre(espacio: PhysicsDirectSpaceState3D, desde_pies: Vector3, dir: Vector3, largo: float) -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.4
	params.shape = cap
	params.transform = Transform3D(Basis(), desde_pies + Vector3.UP * 0.75)
	params.collision_mask = jugador.collision_mask
	params.exclude = [jugador.get_rid()]
	if not espacio.intersect_shape(params, 1).is_empty():
		return false
	params.motion = dir * largo
	var r := espacio.cast_motion(params)
	return r.size() == 2 and r[0] >= 0.999


## Lleva al jugador a (x, z) reales y espera a que cargue todo alrededor.
func _ir(real: Vector3) -> void:
	if jugador.carro:
		jugador.carro.bajar()
	jugador.global_position = ciudad.a_escena(Vector3(real.x, Relieve.altura(real.x, real.z) + 1.0, real.z))
	jugador.velocity = Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	var quietos := 0
	while Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		quietos = quietos + 1 if ciudad.cuadros_pendientes() == 0 else 0
		if quietos > 30 and Time.get_ticks_msec() - t0 > 2000:
			break
	await _quieto()


func _quieto() -> void:
	for i in 20:
		await get_tree().physics_frame
		jugador.velocity.x = 0.0
		jugador.velocity.z = 0.0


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
	var ruta := carpeta.path_join("fisica_%s.png" % nombre)
	get_viewport().get_texture().get_image().save_png(ruta)
	print("fisica: foto %s" % ruta)
