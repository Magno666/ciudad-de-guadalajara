extends Node
## Prueba del transporte físico y los parques (docs/transporte.md):
##   godot res://escenas/Mundo.tscn -- --transporte-prueba=/carpeta [--solo=a,b] [--sin-transporte]
## Para cada toma: lleva al jugador, espera a que carguen los cuadros y lo del
## transporte, busca en el horario un momento en que pase un tren/camión por
## ahí (si la toma lo pide), pone la cámara y guarda la foto. Mide draw calls y
## primitivas CON y SIN lo del transporte en el mismo cuadro. Revisa
## colisiones (rayos contra el viaducto, la barda y el andén), que el letrero
## del parque salga al entrar y que un tren a nivel atropelle.

var carpeta := ""
var solo := PackedStringArray()
var sin_transporte := false
var sin_fotos := false   ## --sin-fotos (con --headless): solo las revisiones de lógica
var tv: TransporteVisible
var ciudad: Ciudad
var fallas := 0
var revisiones := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--transporte-prueba="):
			carpeta = a.trim_prefix("--transporte-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a == "--sin-transporte":
			sin_transporte = true
		elif a == "--sin-fotos":
			sin_fotos = true
	DirAccess.make_dir_recursive_absolute(carpeta)
	tv = get_parent() as TransporteVisible
	ciudad = tv.ciudad
	var raiz := get_tree().current_scene
	for n in ["Streaming"]:
		var nodo := raiz.get_node_or_null(n)
		if nodo:
			nodo.queue_free()
	_correr.call_deferred()


func _revisar(ok: bool, que: String) -> void:
	revisiones += 1
	if not ok:
		fallas += 1
	print("transporte: [%s] %s" % ["OK" if ok else "FALLA", que])


func _s_estacion(id: String, lid: String) -> float:
	return float(tv.estaciones[id]["s"][lid])


## Tomas: [nombre, tipo, datos]. tipo "via": [linea, s, lateral, alto, atras, vehiculo];
## "punto": [x, z, dx, dz, alto, mira_alto]; "parque": nombre.
func _tomas() -> Array:
	var t := []
	var L1: CurvaTransporte = tv.ejes["L1"]
	var L3: CurvaTransporte = tv.ejes["L3"]
	t.append(["l3_viaducto_avila_camacho", "via", ["L3", _buscar_s(L3, Vector2(-1773, -3130)), 35.0, 14.0, 60.0, "tren"]])
	t.append(["l3_viaducto_lejos", "via", ["L3", _buscar_s(L3, Vector2(-1500, -2900)), 140.0, 40.0, 260.0, ""]])
	t.append(["l3_estacion_elevada", "via", ["L3", _s_estacion("l3_circunvalacion_country", "L3"), 26.0, 5.0, 45.0, "tren"]])
	t.append(["l3_viaducto_revolucion", "via", ["L3", _buscar_s(L3, Vector2(2373, 1894)), 30.0, 12.0, 70.0, "tren"]])
	t.append(["l1_a_nivel_colon", "via", ["L1", _buscar_s(L1, Vector2(-2453, 3430)), 16.0, 6.0, 40.0, "tren"]])
	t.append(["l1_estacion_a_nivel", "via", ["L1", _s_estacion("l1_unidad_deportiva", "L1"), 24.0, 8.0, 50.0, "tren"]])
	t.append(["l1_a_nivel_norte", "via", ["L1", _buscar_s(L1, Vector2(-653, -5123)), 16.0, 6.0, 40.0, "tren"]])
	t.append(["l1_rampa_tunel", "via", ["L1", _rampa(L1), 18.0, 8.0, 40.0, ""]])
	for nombre in ["Juárez", "Plaza Universidad", "San Juan de Dios"]:
		for a: Dictionary in tv.accesos:
			if (a["nombre"] as String).begins_with(nombre):
				t.append(["boca_" + nombre.replace(" ", "_"), "boca", a])
				break
	for nombre in ["San Juan De Dios", "Bicentenario", "Agua Azul"]:
		for id: String in tv.estaciones_macro:
			if tv.estaciones_macro[id]["nombre"] == nombre:
				t.append(["macro_" + nombre.replace(" ", "_"), "macro", tv.estaciones_macro[id]])
				break
	for id: String in tv.estaciones_macro:
		if tv.estaciones_macro[id]["linea"] == "MP":
			t.append(["macro_periferico_" + (tv.estaciones_macro[id]["nombre"] as String).replace(" ", "_"), "macro", tv.estaciones_macro[id]])
			break
	# Macro Periférico: la ampliación oriente (Barranca de Huentitán → Los Conejos)
	for nombre in ["Comisaría de Guadalajara", "El Bethel", "Colonia Jalisco", "Zapotlanejo", "Los Conejos"]:
		for id: String in tv.estaciones_macro:
			if tv.estaciones_macro[id]["nombre"] == nombre:
				t.append(["mpamp_" + nombre.replace(" ", "_"), "macro", tv.estaciones_macro[id]])
				break
	# tren de carga: pasando por el patio, por un cruce a nivel y por la troncal
	if tv.tren_carga and not tv.tren_carga.recorridos.is_empty():
		var cc: CurvaTransporte = tv.tren_carga.recorridos[0]["curva"]
		t.append(["carga_patio", "carga", [cc.proyectar(Vector2(600, 3700)).x, 40.0, 14.0, 70.0]])
		t.append(["carga_troncal", "carga", [cc.proyectar(Vector2(-3360, 1125)).x, 22.0, 6.0, 45.0]])
		t.append(["carga_locomotora", "carga", [cc.proyectar(Vector2(-5200, 560)).x, 9.0, 3.0, -14.0]])
		for cr: Array in tv.tren_carga.recorridos[0]["cruces"]:
			if (cr[1] as Vector2).length() < 6000.0:
				t.append(["carga_cruce_%d" % roundi(float(cr[0])), "carga", [float(cr[0]), 26.0, 7.0, 30.0]])
				break
	for est: Dictionary in tv.estadios:
		t.append(["estadio_" + (est["nombre"] as String).replace(" ", "_"), "estadio", est])
	# dos paradas de camión: las más cercanas a la Catedral y a la Minerva
	for cerca: Vector2 in [Vector2(300, 150), Vector2(-3900, -350)]:
		var mejor := Vector2.ZERO
		var dmin := INF
		for q: Vector2 in tv.paradas:
			if q.distance_to(cerca) < dmin:
				dmin = q.distance_to(cerca)
				mejor = q
		if dmin < 2000.0:
			t.append(["parada_%d_%d" % [roundi(mejor.x), roundi(mejor.y)], "parada", mejor])
	# ferrocarril: el patio, un cruce a nivel (Díaz de León) y la troncal
	if not tv.ferrocarril.is_empty():
		t.append(["fc_patio", "punto", [300.0, 3240.0, 70.0, 55.0, 45.0, 0.0]])
		t.append(["fc_cruce_diaz_de_leon", "punto", [-1527.9, 1865.4, 22.0, 18.0, 9.0, 1.0]])
		t.append(["fc_troncal", "punto", [-3360.0, 1125.0, 40.0, 30.0, 18.0, 0.0]])
	# plazas comerciales: las 3 más grandes (por id de OSM: el nombre del juego es genérico)
	var pzs := tv.plazas.duplicate()
	pzs.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x["caja"] as Rect2).get_area() > (y["caja"] as Rect2).get_area())
	for pz: Dictionary in pzs.slice(0, 3):
		t.append(["plaza_" + str(pz["id"]), "estadio", pz])
	for nombre in ["Tucson", "Colomos", "Morelos", "Agua Azul", "Alcalde", "Revolución", "Ávila Camacho", "González Gallo", "Liberación", "Santuario"]:
		for p: Dictionary in tv.parques:
			if nombre in p["nombre"] and not (p["nombre"] as String).begins_with("Club") and not (p["nombre"] as String).begins_with("Deportivo") \
					and not (p["nombre"] as String).begins_with("Polideportivo") and not (p["nombre"] as String).begins_with("Unidad Deportiva CODE") \
					and not (p["nombre"] as String).begins_with("Unidad Deportiva Morelos"):
				t.append(["parque_" + nombre.replace(" ", "_"), "parque", p])
				break
	return t


func _buscar_s(c: CurvaTransporte, p: Vector2) -> float:
	return c.proyectar(p).x


## Una rampa de túnel a la vista: primer punto con -6 < h < -1 en la L1 sur.
func _rampa(c: CurvaTransporte) -> float:
	var s := c.largo * 0.5
	while s < c.largo:
		var h := c.alto(s)
		if h < -1.0 and h > -5.0:
			return s
		s += 5.0
	return c.largo * 0.6


func _correr() -> void:
	var jugador := ciudad.objetivo
	var cam := Camera3D.new()
	cam.near = 0.2
	cam.far = 6000.0
	get_tree().current_scene.add_child(cam)
	if sin_transporte:
		tv.mostrar(false)
	for toma: Array in _tomas():
		var nombre: String = toma[0]
		if not solo.is_empty() and not Array(solo).any(func(s: String) -> bool: return nombre.begins_with(s)):
			continue
		# primero a dónde (en planta), luego esperar cuadros y relieve, y ya con
		# alturas buenas (en la web llegan por HTTP) la cámara
		var pos := _posiciones(toma)
		var mira: Vector3 = pos[1]
		var donde := Vector2(mira.x, mira.z)
		jugador.global_position = ciudad.a_escena(Vector3(donde.x, Relieve.altura(donde.x, donde.y) + 60.0, donde.y))
		jugador.set("velocity", Vector3.ZERO)
		jugador.process_mode = Node.PROCESS_MODE_DISABLED
		await _esperar(donde, Vector2((pos[0] as Vector3).x, (pos[0] as Vector3).z))
		jugador.global_position = ciudad.a_escena(Vector3(donde.x, Relieve.altura(donde.x, donde.y) + 60.0, donde.y))
		pos = _posiciones(toma)
		var pc: Vector3 = pos[0]
		mira = pos[1]
		var vehiculo: String = pos[2]
		var objetivo: Vector2 = pos[3]
		if vehiculo != "" and tv.vehiculos:
			_buscar_vehiculo(vehiculo, objetivo)
		if toma[1] == "carga":
			# la punta del tren 60 m pasada la toma (la locomotora: 10 m antes de llegar)
			var adel := -10.0 if nombre == "carga_locomotora" else 60.0
			tv.tren_carga.poner_punta(0, float((toma[2] as Array)[0]) + adel, 1)
		pc = _sin_estorbo(pc, mira)
		cam.global_position = ciudad.a_escena(pc)
		cam.look_at(ciudad.a_escena(mira))
		cam.current = true
		for i in 25:
			await get_tree().physics_frame
		var ruta := carpeta.path_join("%s.png" % nombre)
		if not sin_fotos:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ruta)
		var dc := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var pr := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var linea := "transporte: toma %s -> %s | draw_calls=%d primitivas=%d" % [nombre, ruta.get_file(), dc, pr]
		if not sin_transporte and not sin_fotos:
			tv.mostrar(false)
			for i in 3:
				await RenderingServer.frame_post_draw
			linea += " | sin_transporte: draw_calls=%d primitivas=%d" % [
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
			tv.mostrar(true)
		var vis: Array = tv.vehiculos.visibles if tv.vehiculos else []
		linea += " | vehiculos=%d %s" % [vis.size(), str(vis.map(func(v: Dictionary) -> String: return "%s:%.0fm" % [v["linea"], v["dist"]]))]
		print(linea)
		if toma[1] == "parque":
			jugador.global_position = ciudad.a_escena(Vector3(objetivo.x, Relieve.altura(objetivo.x, objetivo.y) + 1.0, objetivo.y))
			await get_tree().create_timer(0.6).timeout
			_revisar(tv.parque_actual() == (toma[2] as Dictionary)["nombre"], "letrero del parque al entrar: '%s'" % tv.parque_actual())
		if toma[1] == "carga":
			await _revisar_carga(nombre, objetivo)
		if nombre == "l3_viaducto_avila_camacho":
			_colision_viaducto(objetivo)
		if nombre == "l1_a_nivel_colon":
			await _atropello(tv.ejes["L1"], _buscar_s(tv.ejes["L1"], objetivo))
		jugador.process_mode = Node.PROCESS_MODE_INHERIT
	print("transporte: estadisticas %s" % str(tv.stats))
	print("transporte: %d revisiones, %d fallas" % [revisiones, fallas])
	print("transporte: listo")
	print("PRUEBA FIN")
	await _cerrar_web()
	get_tree().quit()


## En la web (pruebas en la lap, docs/pruebas_web.md) get_tree().quit() no
## siempre alcanza a subir lo último ni a poner FIN.txt (la lap esperaba al
## tope): se da tiempo al subidor y se avisa el fin a la página.
func _cerrar_web() -> void:
	if not OS.has_feature("web"):
		return
	await get_tree().create_timer(14.0).timeout
	JavaScriptBridge.eval("window.__kvFin && window.__kvFin('el juego terminó (prueba_transporte)', 0)")
	await get_tree().create_timer(4.0).timeout


## [cámara (real), a dónde ve (real), vehículo a buscar, objetivo en planta]
func _posiciones(toma: Array) -> Array:
	var pc := Vector3.ZERO
	var mira := Vector3.ZERO
	var vehiculo := ""
	var objetivo := Vector2.ZERO
	match toma[1]:
		"punto":
			var q: Array = toma[2]
			var o := Vector2(q[0], q[1])
			var cam2 := o + Vector2(q[2], q[3])
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + float(q[4]), cam2.y)
			mira = Vector3(o.x, Relieve.altura(o.x, o.y) + float(q[5]), o.y)
			objetivo = o
		"via":
			var d: Array = toma[2]
			var c: CurvaTransporte = tv.ejes[d[0]]
			var s: float = d[1]
			var p := c.punto(s)
			var dir := c.direccion(s)
			var r := CurvaTransporte.derecha(dir)
			var g := Relieve.altura(p.x, p.y)
			var cam2 := p + r * float(d[2]) - dir * float(d[4])
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + float(d[3]), cam2.y)
			mira = Vector3(p.x, g + maxf(0.0, c.alto(s)) + 1.5, p.y)
			vehiculo = d[5]
			objetivo = p
		"boca":
			var a: Dictionary = toma[2]
			var p: Vector2 = a["p"]
			var est: Dictionary = tv.estaciones.get(a["estacion"], {})
			var hacia: Vector2 = est.get("pos", p + Vector2(0, 1))
			var dd := (p - hacia).normalized() if p.distance_to(hacia) > 1.0 else Vector2(1, 0)
			var cam2 := p + dd * 11.0 + CurvaTransporte.derecha(dd) * 5.0
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + 4.5, cam2.y)
			mira = Vector3(p.x, Relieve.altura(p.x, p.y) + 1.2, p.y)
		"macro":
			var e: Dictionary = toma[2]
			var p: Vector2 = e["pos"]
			var dir := Vector2(sin(float(e["rumbo"])), cos(float(e["rumbo"])))
			var cam2 := p + CurvaTransporte.derecha(dir) * 16.0 - dir * 34.0
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + 7.0, cam2.y)
			mira = Vector3(p.x, Relieve.altura(p.x, p.y) + 1.5, p.y)
			vehiculo = "camion"
			objetivo = p
		"carga":
			var d: Array = toma[2]
			var c: CurvaTransporte = tv.tren_carga.recorridos[0]["curva"]
			var s: float = d[0]
			var p := c.punto(s)
			var dir := c.direccion(s)
			var cam2 := p + CurvaTransporte.derecha(dir) * float(d[1]) - dir * float(d[3])
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + float(d[2]), cam2.y)
			mira = Vector3(p.x, Relieve.altura(p.x, p.y) + 2.5, p.y)
			objetivo = p
		"estadio":
			var est: Dictionary = toma[2]
			var cen: Vector2 = est["centro"]
			var r: Rect2 = est["caja"]
			var lado := clampf(maxf(r.size.x, r.size.y) * 0.75, 90.0, 260.0)
			var cam2 := cen + Vector2(lado * 0.75, lado * 0.85)
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + lado * 0.42, cam2.y)
			mira = Vector3(cen.x, Relieve.altura(cen.x, cen.y) + 4.0, cen.y)
			objetivo = cen
		"parada":
			var q: Vector2 = toma[2]
			var cam2 := q + Vector2(9.0, 7.0)
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + 4.0, cam2.y)
			mira = Vector3(q.x, Relieve.altura(q.x, q.y) + 1.2, q.y)
			objetivo = q
		"parque":
			var par: Dictionary = toma[2]
			var r: Rect2 = par["caja"]
			# el centro que calcula el extractor (punto de adentro, no el de la caja:
			# Colomos es irregular y el de la caja caía en la colonia de junto)
			var cen: Vector2 = par["centro"]
			if not Geometry2D.is_point_in_polygon(cen, par["poly"]):
				cen = r.get_center()
			if not Geometry2D.is_point_in_polygon(cen, par["poly"]):
				# un punto adentro: el más cercano al centro en una rejilla de 10 m
				var mejor := cen
				var dmin := INF
				var x := r.position.x
				while x < r.end.x:
					var z := r.position.y
					while z < r.end.y:
						var q := Vector2(x, z)
						if Geometry2D.is_point_in_polygon(q, par["poly"]) and q.distance_to(cen) < dmin:
							dmin = q.distance_to(cen)
							mejor = q
						z += 10.0
					x += 10.0
				cen = mejor
			var lado := clampf(sqrt(r.get_area()) * 0.45, 40.0, 180.0)
			var cam2 := cen + Vector2(lado * 0.8, lado * 0.9)
			pc = Vector3(cam2.x, Relieve.altura(cam2.x, cam2.y) + lado * 0.45, cam2.y)
			mira = Vector3(cen.x, Relieve.altura(cen.x, cen.y), cen.y)
			objetivo = cen
	return [pc, mira, vehiculo, objetivo]


## Si algo tapa la vista de la cámara al objetivo, prueba otras posiciones
## (girando alrededor del objetivo y subiendo) hasta tener vista libre.
func _sin_estorbo(pc: Vector3, mira: Vector3) -> Vector3:
	var espacio := get_viewport().world_3d.direct_space_state
	var rel := pc - mira
	var plano := Vector2(rel.x, rel.z)
	for alto in [1.0, 1.6, 2.4]:
		for giro in [0.0, 0.5, -0.5, 1.0, -1.0, PI, 2.0, -2.0]:
			var p2 := plano.rotated(giro)
			var cand := mira + Vector3(p2.x, rel.y * alto, p2.y)
			var piso := Relieve.altura(cand.x, cand.z)
			cand.y = maxf(cand.y, piso + 3.0)
			var q := PhysicsRayQueryParameters3D.create(ciudad.a_escena(cand), ciudad.a_escena(mira), 1)
			var r := espacio.intersect_ray(q)
			if r.is_empty() or ciudad.a_real(r["position"]).distance_to(mira) < 9.0:
				return cand
	return pc


func _esperar(donde: Vector2, cam: Vector2) -> void:
	var t0 := Time.get_ticks_msec()
	var quietos := 0
	while Time.get_ticks_msec() - t0 < 150000:
		await get_tree().process_frame
		# (no tv.pendientes(): en la web queda en cola algún cuadro lejano esperando
		# su relieve y la espera se iba hasta el tope; basta con el cuadro de la toma)
		var listo := ciudad.cuadros_pendientes() == 0
		listo = Relieve.lista(donde.x, donde.y, 0.1) and Relieve.lista(cam.x, cam.y, 0.2) and listo
		listo = listo and ciudad.cuadros_actuales().has(Vector2i(floori(donde.x / 250.0), floori(donde.y / 250.0))) and tv.armado_en(donde)
		quietos = quietos + 1 if listo else 0
		if quietos > 30 and Time.get_ticks_msec() - t0 > 2500:
			return
	print("transporte: [aviso] no terminó de cargar en 150 s (%s)" % str(donde))


## Adelanta el reloj de los vehículos hasta que uno pase a < 40 m del objetivo.
func _buscar_vehiculo(tipo: String, objetivo: Vector2) -> void:
	var vl: VehiculosLinea = tv.vehiculos
	var base := vl.reloj
	for paso in 1500:
		var t := base + paso * 2.0
		for sv: Dictionary in vl.get("_servicios"):
			if sv["tipo"] != tipo:
				continue
			var c: CurvaTransporte = sv["curva"]
			for n in int(sv["n"]):
				var tau := fposmod(t + float(sv["fase"]) - n * float(sv["intervalo"]), float(sv["n"]) * float(sv["intervalo"]))
				if tau > float(sv["ciclo"]):
					continue
				var u := VehiculosLinea.posicion(sv, tau)
				var s := u if int(sv["sentido"]) > 0 else c.largo - u
				if c.punto(s).distance_to(objetivo) < 25.0:
					vl.reloj = t
					return


## Tren de carga: se ve (carros dibujados), tiene colisión (rayo de lado pega
## en un carro) y, en un cruce a nivel, la pluma es obstáculo para el tránsito
## y ningún carro del tránsito queda adentro del tren.
func _revisar_carga(nombre: String, p: Vector2) -> void:
	var tc := tv.tren_carga
	var vis: Array = tc.visibles
	_revisar(not vis.is_empty() and int(vis[0]["carros"]) > 3, "%s: tren de carga visible (%s)" % [nombre, str(vis)])
	var espacio := get_viewport().world_3d.direct_space_state
	var c: CurvaTransporte = tc.recorridos[0]["curva"]
	var s := c.proyectar(p).x
	var r := CurvaTransporte.derecha(c.direccion(s))
	var y := Relieve.altura(p.x, p.y) + 2.5
	var rc := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(
		ciudad.a_escena(Vector3(p.x + r.x * 8.0, y, p.y + r.y * 8.0)), ciudad.a_escena(Vector3(p.x, y, p.y)), 1))
	_revisar(not rc.is_empty() and rc["collider"] is AnimatableBody3D, "%s: rayo de lado pega en un carro del tren (%s)" % [nombre, str(rc.get("collider"))])
	if not nombre.begins_with("carga_cruce"):
		return
	var lista := []
	tc.obstaculos_transito(lista)
	var pluma := false
	for o: Array in lista:
		var q := ciudad.a_real(o[0])
		if Vector2(q.x, q.z).distance_to(p) < 3.0 and int(o[4]) == 3:
			pluma = true
	_revisar(pluma, "%s: pluma del cruce es obstáculo para el tránsito (%d obstáculos del tren)" % [nombre, lista.size()])
	# 12 s viendo que ningún carro del tránsito se meta al tren
	var jugador := ciudad.objetivo
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	var adentro := 0
	var vistos := {}
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000:
		await get_tree().physics_frame
		var obst := []
		tc.obstaculos_transito(obst)
		for n in get_tree().get_nodes_in_group("vehiculos"):
			var carro := n as Node3D
			if carro == null:
				continue
			var cr := ciudad.a_real(carro.global_position)
			if Vector2(cr.x, cr.z).distance_to(p) > 120.0:
				continue
			vistos[carro.get_instance_id()] = true
			for o: Array in obst:
				if float(o[3]) > 12.0:
					continue   # pluma (no es carro del tren)
				var rel: Vector3 = carro.global_position - (o[0] as Vector3)
				var f: Vector3 = o[1]
				var lat := absf(rel.x * f.z - rel.z * f.x)
				var lon := absf(rel.x * f.x + rel.z * f.z)
				if lat < float(o[2]) + 0.6 and lon < float(o[3]) and absf(rel.y) < 4.0:
					adentro += 1
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	_revisar(adentro == 0, "%s: ningún carro del tránsito atraviesa el tren (%d carros cerca, %d cuadros con choque)" % [nombre, vistos.size(), adentro])


func _colision_viaducto(p: Vector2) -> void:
	var espacio := get_viewport().world_3d.direct_space_state
	var c: CurvaTransporte = tv.ejes["L3"]
	var s := c.proyectar(p).x
	var q := c.punto(s)
	var arriba := ciudad.a_escena(Vector3(q.x, Relieve.altura(q.x, q.y) + 40.0, q.y))
	var abajo := ciudad.a_escena(Vector3(q.x, Relieve.altura(q.x, q.y) - 5.0, q.y))
	var r := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(arriba, abajo, 1))
	var alto := (ciudad.a_real(r["position"]).y - Relieve.altura(q.x, q.y)) if r else -99.0
	_revisar(alto > 5.0, "rayo de arriba pega en el tablero del viaducto (%.1f m sobre la calle)" % alto)
	# una columna: rayo horizontal a 2 m del piso a lo largo del eje
	var sc := ceilf(s / tv.config.paso_columnas) * tv.config.paso_columnas
	var pc := c.punto(sc)
	var dir := c.direccion(sc)
	var r2 := CurvaTransporte.derecha(dir)
	var y := Relieve.altura(pc.x, pc.y) + 2.0
	var desde := ciudad.a_escena(Vector3(pc.x + r2.x * 6.0, y, pc.y + r2.y * 6.0))
	var hasta := ciudad.a_escena(Vector3(pc.x - r2.x * 6.0, y, pc.y - r2.y * 6.0))
	var rc := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(desde, hasta, 1))
	_revisar(not rc.is_empty(), "rayo de lado pega en una columna del viaducto")


## Pone al jugador en la vía a nivel justo antes de que llegue un tren y
## revisa que lo atropelle (pierde vida) y que la barda tenga colisión.
func _atropello(c: CurvaTransporte, s: float) -> void:
	var espacio := get_viewport().world_3d.direct_space_state
	var p := c.punto(s)
	var r := CurvaTransporte.derecha(c.direccion(s))
	var y := Relieve.altura(p.x, p.y) + 0.6
	var desde := ciudad.a_escena(Vector3(p.x + r.x * 7.0, y, p.y + r.y * 7.0))
	var hasta := ciudad.a_escena(Vector3(p.x, y, p.y))
	var rb := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(desde, hasta, 1))
	_revisar(not rb.is_empty(), "la barda de la vía a nivel tiene colisión (o hay cruce justo ahí)")
	var vl: VehiculosLinea = tv.vehiculos
	var jugador := ciudad.objetivo
	var salud := ComponenteSalud.de(jugador)
	if salud == null or vl == null:
		_revisar(false, "atropello: no hay salud o vehículos")
		return
	# busca el momento en que la punta de un tren está 60 m antes de s
	var base := vl.reloj
	var hallado := false
	for paso in 3000:
		var t := base + paso * 0.5
		for sv: Dictionary in vl.get("_servicios"):
			if sv["tipo"] != "tren" or sv["curva"] != c:
				continue
			for n in int(sv["n"]):
				var tau := fposmod(t + float(sv["fase"]) - n * float(sv["intervalo"]), float(sv["n"]) * float(sv["intervalo"]))
				if tau > float(sv["ciclo"]):
					continue
				var u := VehiculosLinea.posicion(sv, tau)
				var su := u if int(sv["sentido"]) > 0 else c.largo - u
				var falta := (s - su) * float(sv["sentido"])
				if falta > 50.0 and falta < 70.0:
					vl.reloj = t
					hallado = true
					var lado := r * float(sv["sentido"]) * tv.config.entre_vias * 0.5
					var pj := p + lado
					jugador.global_position = ciudad.a_escena(Vector3(pj.x, Relieve.altura(pj.x, pj.y) + tv.config.sobre_calle + 0.5, pj.y))
					break
			if hallado:
				break
		if hallado:
			break
	if not hallado:
		_revisar(false, "atropello: no encontré un tren que pase")
		return
	var vida0 := salud.vida
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and salud.vida >= vida0 and not salud.muerto:
		await get_tree().physics_frame
	_revisar(salud.vida < vida0 or salud.muerto, "un tren a nivel atropella al jugador (vida %.0f -> %.0f)" % [vida0, salud.vida])
	salud.sanar(salud.vida_max)
