extends Node
## Pasos a desnivel con el juego corriendo (docs/pasos_desnivel.md):
##   godot res://escenas/Mundo.tscn -- --desnivel-prueba=/tmp/salida/desnivel [--sitios=a,b] [--sin-manejo] [--sin-fotos]
## Para cada sitio (puente o deprimido de OSM; coordenadas reales, origen = Catedral):
##  1. Fotos: aérea, desde el nivel de ARRIBA (sobre el puente / la calle que
##     pasa encima del deprimido) y desde ABAJO (la calle bajo el puente / dentro
##     de la trinchera), mirando al cruce.
##  2. Rayos: altura de lo que hay arriba y abajo en el cruce (¿hay losa? ¿hay
##     piso en la trinchera?).
##  3. Manejo (sitios con "manejo"): un carro con el jugador cruza por arriba y
##     por abajo (volante automático hacia la recta del sitio); registra la altura
##     contra el terreno, si se cae bajo el piso, si se atora y si llegó.
## Escribe <carpeta>/resultados.txt y .json; imprime «PRUEBA FIN» y sale.

## c = cruce (real), u = rumbo de la vía a desnivel, v = rumbo de la otra,
## dy = cuánto sube (+) o baja (-) la vía a desnivel en el cruce.
const SITIOS := [
	{"id": "lc_colon", "nombre": "Lázaro Cárdenas sobre Cristóbal Colón (puente)", "c": [-2100.1, 2943.3], "u": [0.864, 0.504], "v": [-0.604, 0.797], "dy": 6.0, "manejo": true},
	{"id": "mo_lc", "nombre": "Mariano Otero sobre Lázaro Cárdenas (puente)", "c": [-3839.0, 1921.9], "u": [0.854, -0.52], "v": [-0.868, -0.496], "dy": 6.0},
	{"id": "lm_norte", "nombre": "López Mateos Norte bajo Colomos/Américas (deprimido)", "c": [-2844.4, -1942.9], "u": [0.558, -0.83], "v": [-0.746, -0.666], "dy": -6.5},
	{"id": "lm_ninos_heroes", "nombre": "López Mateos Sur bajo la Glorieta de la Estampida (deprimido)", "c": [-4770.1, 1141.8], "u": [-0.535, 0.845], "v": [-1.0, 0.024], "dy": -6.5, "manejo": true},
	{"id": "vallarta_inglaterra", "nombre": "Av. Vallarta sobre Av. Inglaterra (puente)", "c": [-5485.7, 259.5], "u": [-1.0, 0.003], "v": [-0.913, -0.409], "dy": 6.0},
	{"id": "inglaterra_lm", "nombre": "Av. Inglaterra sobre López Mateos (puente)", "c": [-4466.0, 662.0], "u": [-0.926, -0.377], "v": [0.526, -0.851], "dy": 6.0},
	{"id": "circunvalacion_avila", "nombre": "Circunvalación sobre Ávila Camacho (puente)", "c": [-1788.3, -3126.3], "u": [0.562, -0.827], "v": [0.825, 0.565], "dy": 6.0},
	{"id": "avila_americas", "nombre": "Ávila Camacho bajo Américas (deprimido)", "c": [-4206.8, -4893.8], "u": [0.378, 0.926], "v": [0.302, -0.953], "dy": -6.5},
	{"id": "federalismo_periferico", "nombre": "Federalismo Norte bajo Periférico (deprimido, nivel -2)", "c": [-536.7, -6005.1], "u": [0.284, -0.959], "v": [-0.932, -0.364], "dy": -13.0},
	{"id": "hidalgo_centro", "nombre": "Túnel de Av. Hidalgo (Centro), boca poniente", "c": [-371.9, -48.8], "u": [0.999, -0.042], "v": [-0.063, 0.998], "dy": -6.5},
	{"id": "juan_pablo", "nombre": "Juan Pablo II sobre Circunvalación Dr. Atl (puente)", "c": [3739.8, -1647.6], "u": [0.921, -0.389], "v": [0.975, 0.223], "dy": 6.0},
]

var carpeta := "/tmp/desnivel"
var mundo: Node
var ciudad: Ciudad
var jugador: Node3D
var _pivote: Node3D
var _lineas: PackedStringArray = []
var _res := {}
var _errores := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--desnivel-prueba="):
			carpeta = a.trim_prefix("--desnivel-prueba=")
	DirAccess.make_dir_recursive_absolute(carpeta)
	mundo = get_parent()
	ciudad = mundo.get_node("Ciudad")
	jugador = mundo.get_node("Jugador")
	_pivote = jugador.get_node("PivoteCamara")
	_correr.call_deferred()


func _log(t: String) -> void:
	print("desnivel: ", t)
	_lineas.append(t)


func _seg(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _fisicos(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [carpeta, nombre])


func _esperar_carga(max_s := 60.0) -> void:
	var limite := Time.get_ticks_msec() + int(max_s * 1000.0)
	await _fisicos(3)
	while Time.get_ticks_msec() < limite:
		if ciudad.cuadros_pendientes() == 0 and ciudad.cuadros_cargados() > 0:
			break
		await _seg(0.25)
	await _seg(2.0)


func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


## Superficie (y REAL) bajo el punto real p, buscando de `desde` (y real) hacia abajo.
func _piso(p: Vector2, desde: float, hasta := -60.0) -> float:
	var ini := ciudad.a_escena(Vector3(p.x, desde, p.y))
	var fin := ciudad.a_escena(Vector3(p.x, desde + hasta, p.y))
	var q := PhysicsRayQueryParameters3D.create(ini, fin)
	q.collision_mask = 1
	var r := jugador.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return NAN
	return ciudad.a_real(r.position).y


## Lo que hay ARRIBA de un punto (techo/losa): del piso + 0.5 hacia arriba.
func _techo(p: Vector2, desde: float) -> float:
	var ini := ciudad.a_escena(Vector3(p.x, desde, p.y))
	var fin := ciudad.a_escena(Vector3(p.x, desde + 40.0, p.y))
	var q := PhysicsRayQueryParameters3D.create(ini, fin)
	q.collision_mask = 1
	q.hit_back_faces = true
	var r := jugador.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return NAN
	return ciudad.a_real(r.position).y


func _camara(pos_real: Vector3, mira_real: Vector3) -> Camera3D:
	var cam := Camera3D.new()
	cam.far = 900.0
	mundo.add_child(cam)
	cam.global_position = ciudad.a_escena(pos_real)
	cam.look_at(ciudad.a_escena(mira_real))
	cam.make_current()
	return cam


func _correr() -> void:
	var t0 := Time.get_ticks_msec()
	var solo := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sitios="):
			solo = a.trim_prefix("--sitios=").split(",", false)
	var con_manejo := not "--sin-manejo" in OS.get_cmdline_user_args()
	var con_fotos := not "--sin-fotos" in OS.get_cmdline_user_args()
	var cam_jugador := get_viewport().get_camera_3d()
	for s: Dictionary in SITIOS:
		if not solo.is_empty() and not solo.has(s["id"]):
			continue
		var r := {"nombre": s["nombre"]}
		_res[s["id"]] = r
		var c := _v2(s["c"])
		var u := _v2(s["u"]).normalized()
		var v := _v2(s["v"]).normalized()
		var dy := float(s["dy"])
		_log("== %s (%s)" % [s["id"], s["nombre"]])
		ciudad.cargar_ya(ciudad.a_escena(Vector3(c.x, 0.0, c.y)))
		await _poner_jugador(c + v * 30.0 if dy > 0 else c + u * 30.0)
		await _esperar_carga()
		await _esperar_carga()
		var h := Relieve.altura(c.x, c.y)
		# rayos en el cruce: de arriba (h + 20) al primer piso, y desde el piso de abajo hacia arriba
		var y_arriba := _piso(c, h + 25.0)
		var y_abajo_bajo := _piso(c, h + dy + 2.0 if dy < 0 else h + 2.0)
		var y_techo := _techo(c, (y_abajo_bajo if not is_nan(y_abajo_bajo) else h) + 0.5)
		r["terreno"] = h
		r["piso_arriba"] = y_arriba - h
		r["piso_abajo"] = y_abajo_bajo - h
		r["techo_sobre_abajo"] = y_techo - h
		_log("  terreno %.2f; primer piso desde arriba %+.2f; piso de abajo %+.2f; techo sobre el de abajo %+.2f (relativos al terreno)" % [
			h, r["piso_arriba"], r["piso_abajo"], r["techo_sobre_abajo"]])
		if con_fotos:
			# aérea: de lado, viendo el cruce
			# desde atrás de la vía a desnivel y un poco de lado, alto (que no la tapen edificios)
			var n := Vector2(-u.y, u.x)
			var cam := _camara(Vector3(c.x - u.x * 45.0 + n.x * 18.0, h + 55.0, c.y - u.y * 45.0 + n.y * 18.0), Vector3(c.x + u.x * 10.0, h, c.y + u.y * 10.0))
			await _seg(1.0)
			await _foto("%s_aerea" % s["id"])
			cam.queue_free()
			# ARRIBA: sobre la vía de arriba, 45 m antes del cruce, viendo al cruce
			var dir_arriba := u if dy > 0 else v
			var pa := c - dir_arriba * 45.0
			var ya := _piso(pa, Relieve.altura(pa.x, pa.y) + maxf(dy, 0.0) + 3.0)
			if is_nan(ya):
				ya = Relieve.altura(pa.x, pa.y)
			cam = _camara(Vector3(pa.x, ya + 1.7, pa.y), Vector3(c.x + dir_arriba.x * 20.0, ya + 1.2, c.y + dir_arriba.y * 20.0))
			await _seg(1.0)
			await _foto("%s_arriba" % s["id"])
			cam.queue_free()
			# ABAJO: en la vía de abajo, 35 m antes del cruce, viendo al cruce
			var dir_abajo := v if dy > 0 else u
			var pb := c - dir_abajo * 35.0
			var hb := Relieve.altura(pb.x, pb.y)
			var yb := _piso(pb, hb + minf(dy, 0.0) + 2.5)
			if is_nan(yb):
				yb = hb
			cam = _camara(Vector3(pb.x, yb + 1.7, pb.y), Vector3(c.x + dir_abajo.x * 10.0, yb + 3.0, c.y + dir_abajo.y * 10.0))
			await _seg(1.0)
			await _foto("%s_abajo" % s["id"])
			cam.queue_free()
			if cam_jugador:
				cam_jugador.make_current()
		if con_manejo and s.get("manejo", false):
			var dir_arriba := u if dy > 0 else v
			var dir_abajo := v if dy > 0 else u
			if not s.get("sin_arriba", false):  # arriba hay glorieta con monumento: no se cruza derecho
				r["manejo_arriba"] = await _manejar(s["id"] + "_arriba", c, dir_arriba, dy if dy > 0 else 0.0, 140.0 if dy > 0 else 70.0)
			r["manejo_abajo"] = await _manejar(s["id"] + "_abajo", c, dir_abajo, dy if dy < 0 else 0.0, 140.0 if dy < 0 else 70.0)
	_res["ms"] = Time.get_ticks_msec() - t0
	_res["errores"] = _errores
	var fa := FileAccess.open(carpeta + "/resultados.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(_res, "\t"))
	fa = FileAccess.open(carpeta + "/resultados.txt", FileAccess.WRITE)
	fa.store_string("\n".join(_lineas) + "\n")
	fa.close()
	await _seg(15.0)
	print("PRUEBA FIN")
	get_tree().quit()


func _poner_jugador(real: Vector2) -> void:
	var p := ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	p.y = ciudad.altura_escena(p) + 30.0  # alto: que no aparezca dentro de algo mientras carga
	jugador.global_position = p
	jugador.set("velocity", Vector3.ZERO)
	await _fisicos(2)


## Carro con el jugador: arranca `largo` m antes del cruce sobre la recta c + t·dir y
## maneja hasta `largo` m después. `esperado` = dy de esa vía en el cruce.
func _manejar(nombre: String, c: Vector2, dir: Vector2, esperado: float, largo: float) -> Dictionary:
	var out := {}
	var ini := c - dir * largo
	var fin := c + dir * largo
	ciudad.cargar_ya(ciudad.a_escena(Vector3(ini.x, 0.0, ini.y)))
	await _esperar_carga()
	var h0 := Relieve.altura(ini.x, ini.y)
	var y0 := _piso(ini, h0 + 3.0)
	if is_nan(y0):
		y0 = h0
	var carro: Carro = load("res://escenas/vehiculos/Carro.tscn").instantiate()
	mundo.add_child(carro)
	var p := ciudad.a_escena(Vector3(ini.x, y0 + 0.9, ini.y))
	carro.global_transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP), p)
	await _fisicos(4)
	jugador.global_position = carro.global_position + Vector3.UP * 2.0
	carro.subir(jugador)
	await _fisicos(10)
	var t := 0.0
	var min_rel := INF   # altura del carro sobre el terreno (mín)
	var max_rel := -INF
	var en_cruce := NAN
	var lento := 0.0
	var atorado := false
	var cayo := false
	var foto := false
	var registro := []
	Input.action_press("mover_adelante", 0.75)
	while t < 40.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var real := ciudad.a_real(carro.global_position)
		var q := Vector2(real.x, real.z)
		var a_lo_largo := (q - c).dot(dir)
		var lateral := (q - c).dot(Vector2(-dir.y, dir.x))
		# volante: volver a la recta y al rumbo
		var adelante := Vector2(-carro.global_basis.z.x, -carro.global_basis.z.z).normalized()
		var err := adelante.angle_to(dir) + clampf(-lateral * 0.08, -0.5, 0.5)
		var vol := clampf(err * 2.5, -1.0, 1.0)
		Input.action_release("mover_der")
		Input.action_release("mover_izq")
		if vol > 0.02:
			Input.action_press("mover_der", vol)
		elif vol < -0.02:
			Input.action_press("mover_izq", -vol)
		var rel := real.y - Relieve.altura(q.x, q.y)
		min_rel = minf(min_rel, rel)
		max_rel = maxf(max_rel, rel)
		if is_nan(en_cruce) and absf(a_lo_largo) < 3.0:
			en_cruce = rel
		if rel < -1.0 and esperado >= 0.0:
			cayo = true
		if esperado < 0.0 and rel < esperado - 2.0:
			cayo = true
		if not foto and a_lo_largo > -25.0:
			foto = true
			await _foto("%s_manejo" % nombre)
		if fmod(t, 0.5) < dt:
			registro.append([snappedf(t, 0.1), snappedf(a_lo_largo, 0.1), snappedf(lateral, 0.1), snappedf(rel, 0.01), snappedf(carro.velocidad_kmh, 0.1)])
		if t > 3.0 and absf(carro.velocidad_kmh) < 3.0:
			lento += dt
			if lento > 3.0:
				atorado = true
				out["estorbo"] = _que_estorba(carro)
				_log("  atorado en %+.1f m del cruce (lateral %+.1f): %s" % [a_lo_largo, lateral, out["estorbo"]])
				break
		else:
			lento = 0.0
		if a_lo_largo > largo - 10.0 or q.distance_to(c) > largo * 1.6:
			break
	Input.action_release("mover_adelante")
	Input.action_release("mover_der")
	Input.action_release("mover_izq")
	var real_f := ciudad.a_real(carro.global_position)
	var llego := (Vector2(real_f.x, real_f.z) - c).dot(dir) > largo - 15.0
	out.merge({"llego": llego, "atorado": atorado, "cayo": cayo, "altura_en_cruce": en_cruce, "min_sobre_terreno": min_rel,
		"max_sobre_terreno": max_rel, "esperado": esperado, "segundos": snappedf(t, 0.1), "registro": registro})
	var bien := llego and not atorado and not cayo and (is_nan(en_cruce) or absf(en_cruce - esperado) < 1.5)
	if not bien:
		_errores += 1
	_log("  manejo %s: %s llegó=%s atorado=%s cayó=%s altura en el cruce %+.2f (esperado %+.1f), sobre el terreno min %+.2f max %+.2f, %.1f s" % [
		nombre, "BIEN" if bien else "MAL", llego, atorado, cayo, en_cruce, esperado, min_rel, max_rel, t])
	carro.bajar()
	await _fisicos(5)
	carro.queue_free()
	await _fisicos(2)
	return out


## Qué tiene enfrente un carro atorado: rayos hacia adelante a varias alturas y
## lados; devuelve los cuerpos que tocan (nombre, ruta, punto real, altura sobre el terreno).
func _que_estorba(carro: Node3D) -> Array:
	var hallados := {}
	var adelante := -carro.global_basis.z
	var lado := carro.global_basis.x
	var space := jugador.get_world_3d().direct_space_state
	for alto: float in [0.15, 0.35, 0.6, 1.0]:
		for l: float in [-0.8, 0.0, 0.8]:
			var ini := carro.global_position + Vector3.UP * (alto - 0.4) + lado * l
			var q := PhysicsRayQueryParameters3D.create(ini, ini + adelante * 4.0)
			q.exclude = [carro.get_rid(), jugador.get_rid()]
			var r := space.intersect_ray(q)
			if r.is_empty():
				continue
			var col: Object = r.collider
			var clave := str(col.get_instance_id())
			if hallados.has(clave):
				continue
			var real := ciudad.a_real(r.position)
			hallados[clave] = "%s [%s] en (%.1f, %.2f, %.1f) %.2f sobre el terreno, normal %s" % [
				col.name, (col as Node).get_path() if col is Node else "?", real.x, real.y, real.z,
				real.y - Relieve.altura(real.x, real.z), r.normal]
	return hallados.values()
