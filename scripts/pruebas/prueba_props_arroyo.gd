extends Node
## Mobiliario en el arroyo de la calle, con el juego corriendo (docs/props_arroyo.md):
##   godot res://escenas/Mundo.tscn -- --props-arroyo-prueba=/tmp/salida/props_arroyo \
##     [--props-en-calle]   (como antes: sin MobiliarioArroyo ni filtro de parques)
##     [--sin-manejo] [--pasos-manejo=N]
## En cada sitio de SITIOS (puestos, postes, semáforos… que caían en la calle):
##  1. Foto desde arriba y de lado hacia el sitio.
##  2. Cuenta en los cuadros cargados (a ≤ RADIO del sitio) los muebles DIBUJADOS
##     (Mob_*, sin los escondidos) que estorban en el arroyo (MobiliarioArroyo.HOLGURA,
##     con las calles leídas aquí del intermedio, sin depender de ArbolesOsm) y la
##     colisión que queda donde estaba uno quitado (consulta de forma: colisión fantasma).
##  3. Manejo: un Carro real recorre los carriles de las calles cercanas (a ±w/4
##     del eje) con body_test_motion paso a paso; cuenta los choques con
##     mobiliario (cuerpos de ColisionesCercanas, cajas horneadas de postes y
##     puestos en «Colision», cosas de parques de TransporteVisible). El jugador
##     va con el carro para que ColisionesCercanas arme los cuerpos de alrededor.
## Escribe <carpeta>/resultados.txt y .json; imprime «PRUEBA FIN» y sale.

const SITIOS := [
	# [nombre, x, z (REAL), qué había]
	["puesto_414", 414.3, -317.55, "puesto (reporte)"],
	["poste_742", 742.12, -82.65, "poste (reporte)"],
	["independencia_industria", 712.16, -160.23, "Calz. Independencia / Industria (Macrobús)"],
	["parque_setos", -307.2, -1572.0, "setos de parque de TransporteVisible en la calle"],
]
const RADIO := 160.0

var carpeta := "/tmp/props_arroyo"
var mundo: Node
var ciudad: Ciudad
var jugador: Node3D
var _arboles: Node
var _cc: Node
var _tv: Node
var _lineas: PackedStringArray = []
var _res := {"sitios": {}}
var _antes := false
var _con_manejo := true
var _pasos_manejo := 800
var _sitios: Array = SITIOS.duplicate(true)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--props-arroyo-prueba="):
			carpeta = a.trim_prefix("--props-arroyo-prueba=")
		elif a == "--sin-manejo":
			_con_manejo = false
		elif a.begins_with("--pasos-manejo="):
			_pasos_manejo = int(a.trim_prefix("--pasos-manejo="))
		elif a.begins_with("--sitio="):
			# --sitio=nombre,x,z (más sitios)
			var p := a.trim_prefix("--sitio=").split(",")
			if p.size() >= 3:
				_sitios.append([p[0], float(p[1]), float(p[2]), "extra"])
	_antes = "--props-en-calle" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(carpeta)
	mundo = get_parent()
	ciudad = mundo.get_node("Ciudad")
	jugador = mundo.get_node("Jugador")
	_arboles = mundo.get_node_or_null("ArbolesOsm")
	_cc = mundo.get_node_or_null("ColisionesCercanas")
	_tv = mundo.get_node_or_null("TransporteVisible")
	_correr.call_deferred()


func _log(t: String) -> void:
	print("props_arroyo: ", t)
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
		var tv_pend := int(_tv.call("pendientes")) if _tv and _tv.has_method("pendientes") else 0
		if ciudad.cuadros_pendientes() == 0 and ciudad.cuadros_cargados() > 0 and tv_pend == 0:
			break
		await _seg(0.25)
	await _seg(4.0)   # ArbolesOsm (hilos, vecinos) y los troncos/cajas en un hilo


## Lejos del arranque (web) los cuadros se bajan: esperar a los 3 × 3 del sitio.
func _esperar_vecinos(real: Vector2, max_s: float) -> void:
	var k := Vector2i(floori(real.x / ciudad.tamano_cuadro()), floori(real.y / ciudad.tamano_cuadro()))
	var limite := Time.get_ticks_msec() + int(max_s * 1000.0)
	while Time.get_ticks_msec() < limite:
		var faltan := 0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var n := k + Vector2i(dx, dz)
				if ciudad.existe_cuadro(n) and not ciudad.cuadros_actuales().has(n):
					faltan += 1
		if faltan == 0:
			return
		await _poner(real, 2.0)
		await _seg(0.5)
	_log("  (no llegaron todos los cuadros alrededor de %s)" % real)


func _poner(real: Vector2, alto := 0.35) -> void:
	var p := ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	p.y = ciudad.altura_escena(p) + alto
	jugador.global_position = p
	jugador.set("velocity", Vector3.ZERO)
	await _fisicos(2)


func _correr() -> void:
	var t0 := Time.get_ticks_msec()
	_log("modo: %s" % ("ANTES (--props-en-calle: sin filtro)" if _antes else "DESPUÉS (MobiliarioArroyo + parques)"))
	_res["modo"] = "antes" if _antes else "despues"
	var arranque := Time.get_ticks_msec()
	for s: Array in _sitios:
		var real := Vector2(float(s[1]), float(s[2]))
		ciudad.cargar_ya(ciudad.a_escena(Vector3(real.x, 0.0, real.y)))
		await _poner(real, 2.0)
		await _esperar_carga()
		await _esperar_vecinos(real, 90.0)
		await _esperar_carga(10.0)
		var r := {"que": s[3], "x": real.x, "z": real.y}
		r["conteo"] = _contar(real)
		await _fotos(String(s[0]), real)
		if _con_manejo:
			r["manejo"] = await _manejar(real, _pasos_manejo / maxi(1, _sitios.size()))
		_res["sitios"][s[0]] = r
	_res["filtro"] = {
		"mob_quitados": _arboles.get("mob_quitados") if _arboles else {},
		"mob_movidos": _arboles.get("mob_movidos") if _arboles else 0,
		"us_mobiliario_total": _arboles.get("us_mobiliario") if _arboles else 0,
		"parques_en_calle": (_tv.get("stats") as Dictionary).get("en_calle", 0) if _tv else 0,
		"parques_por_tipo": _tv.get("en_calle_por_tipo") if _tv else {},
		"parques_ejemplos": _tv.get("en_calle_ejemplos") if _tv else [],
		"cuadros_cargados": ciudad.cuadros_actuales().size(),
	}
	_log("filtro: %s" % _res["filtro"])
	_res["ms"] = Time.get_ticks_msec() - t0
	_res["ms_desde_arranque"] = Time.get_ticks_msec() - arranque
	var fa := FileAccess.open(carpeta + "/resultados.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(_res, "\t"))
	fa = FileAccess.open(carpeta + "/resultados.txt", FileAccess.WRITE)
	fa.store_string("\n".join(_lineas) + "\n")
	fa.close()
	await _seg(15.0)   # web: el subidor sube en fila
	print("PRUEBA FIN")
	get_tree().quit()


func _fotos(nombre: String, real: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	var c := ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	c.y = ciudad.altura_escena(c)
	var otra := Camera3D.new()
	otra.fov = 60.0
	mundo.add_child(otra)
	# el jugador lejos de la toma (que no tape)
	await _poner(real + Vector2(0.0, 40.0), 0.35)
	for par in [["arriba", Vector3(-12.0, 16.0, 12.0)], ["lado", Vector3(-14.0, 3.0, 6.0)]]:
		otra.global_position = c + (par[1] as Vector3)
		otra.look_at(c + Vector3(0, 1.0, 0))
		otra.make_current()
		await _seg(0.6)
		await _foto("%s_%s_%s" % [nombre, par[0], "antes" if _antes else "despues"])
	otra.queue_free()
	if cam:
		cam.make_current()


## Calles (arroyo) leídas aquí, sin depender de ArbolesOsm.
func _registrar_calles() -> void:
	for k: Vector2i in ciudad.cuadros_actuales():
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var n := k + Vector2i(dx, dz)
				if ArroyoCalles.tiene(n):
					continue
				var r := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [n.x, n.y])
				var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(r)) if not r.is_empty() and FileAccess.file_exists(r) else null
				if d is Dictionary:
					ArroyoCalles.registrar(n, ArroyoCalles.preparar(d.get("calles", []), d.get("cruces", [])))


func _contar(centro: Vector2) -> Dictionary:
	_registrar_calles()
	var dibujados := {}
	var estorban := {}
	var ejemplos := []
	var fantasmas := 0
	var revisados := 0
	var fantasma_por := {}   # qué hay donde estaba un mueble escondido (carros que pasan, etc.)
	var espacio := get_viewport().get_world_3d().direct_space_state
	var caja := BoxShape3D.new()
	caja.size = Vector3(0.24, 1.2, 0.24)
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var origen := Vector2(k.x * ciudad.tamano_cuadro(), k.y * ciudad.tamano_cuadro())
		for tipo: String in MobiliarioArroyo.HOLGURA:
			var mmi := nodo.get_node_or_null("Mob_" + tipo) as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var mm := mmi.multimesh
			for i in mm.instance_count:
				var xf := mm.get_instance_transform(i)
				var real := origen + Vector2(xf.origin.x, xf.origin.z)
				if real.distance_to(centro) > RADIO:
					continue
				if absf(xf.basis.determinant()) < 1e-6:
					# escondido: ¿sigue su caja de colisión donde estaba?
					var orig: Dictionary = mm.get_meta("mob_arroyo", {})
					if orig.has(i) and MobiliarioArroyo.HORNEADOS.has(tipo):
						var o: Transform3D = orig[i]
						var g := nodo.global_transform * o.origin
						var q := PhysicsShapeQueryParameters3D.new()
						q.shape = caja
						q.transform = Transform3D(Basis.IDENTITY, g + Vector3(0, 1.4, 0))
						q.collision_mask = 0xFFFFFFFF
						q.exclude = [(jugador as CollisionObject3D).get_rid()] if jugador is CollisionObject3D else []
						revisados += 1
						for hit: Dictionary in espacio.intersect_shape(q, 4):
							var que := _que_es(hit.get("collider"), hit.get("rid", RID()))
							fantasma_por[que] = int(fantasma_por.get(que, 0)) + 1
							if que == "colision_cuadro" or que == "mobiliario_cercano":
								fantasmas += 1
								break
					continue
				dibujados[tipo] = int(dibujados.get(tipo, 0)) + 1
				var d := float(ArroyoCalles.orilla(real, 3.0)[0])
				if d < float(MobiliarioArroyo.HOLGURA[tipo]):
					estorban[tipo] = int(estorban.get(tipo, 0)) + 1
					if ejemplos.size() < 20:
						ejemplos.append([tipo, snappedf(real.x, 0.01), snappedf(real.y, 0.01), snappedf(d, 0.01), ArroyoCalles.tipo_en(real, -float(MobiliarioArroyo.HOLGURA[tipo]))])
	# peatones parados en el arroyo y carros estacionados metidos en el carril
	var peat := mundo.get_node_or_null("Peatones")
	var parados := 0
	var caminando := 0
	var ej_peat := []
	if peat:
		for p: Dictionary in peat.get("personas"):
			var rp := ciudad.a_real(p.get("pos", Vector3.ZERO) as Vector3)
			var real := Vector2(rp.x, rp.z)
			if real.distance_to(centro) > RADIO or not ArroyoCalles.en_arroyo(real):
				continue
			if float(p.get("vel", 0.0)) > 0.2:
				caminando += 1   # cruzando la calle: sí puede
			else:
				parados += 1
				if ej_peat.size() < 10:
					ej_peat.append([snappedf(real.x, 0.01), snappedf(real.y, 0.01), ArroyoCalles.tipo_en(real)])
	var en_carril := 0
	var estacionados := 0
	for v in get_tree().get_nodes_in_group("vehiculos"):
		if not (v is Carro) or (v as Node).get_parent() == null or (v as Node).get_parent().name != &"Vehiculos":
			continue
		estacionados += 1
		var rp := ciudad.a_real((v as Node3D).global_position)
		var o := ArroyoCalles.orilla(Vector2(rp.x, rp.z), 3.0)
		# pegado a la guarnición: centro a ~1.3 m adentro del asfalto; más de 2.6 = en el carril
		if float(o[0]) < -2.6:
			en_carril += 1
	var r := {"dibujados": dibujados, "estorban_dibujados": estorban, "ejemplos": ejemplos,
		"colision_fantasma": fantasmas, "fantasma_revisados": revisados, "fantasma_por": fantasma_por,
		"peatones_parados_en_arroyo": parados, "peatones_cruzando": caminando, "ejemplos_peatones": ej_peat,
		"estacionados": estacionados, "estacionados_en_carril": en_carril}
	_log("  peatones en el arroyo: %d parados %s, %d caminando · carros estacionados %d (en el carril: %d)" % [
		parados, ej_peat, caminando, estacionados, en_carril])
	_log("  (%.0f, %.0f) dibujados %s · ESTORBAN en el arroyo %s · colisión fantasma %d de %d (ahí hay: %s)" % [
		centro.x, centro.y, dibujados, estorban, fantasmas, revisados, fantasma_por])
	if not ejemplos.is_empty():
		_log("    ejemplos: %s" % [ejemplos])
	return r


# ----------------------------------------------------------------- manejo

## Carriles (REAL) de las calles a ≤ RADIO: [a, b, media anchura] a ±w/4 del eje.
func _carriles(centro: Vector2) -> Array:
	var out := []
	var vistos := {}
	for k: Vector2i in ciudad.cuadros_actuales():
		var r := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y])
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(r)) if not r.is_empty() and FileAccess.file_exists(r) else null
		if not d is Dictionary:
			continue
		for c: Dictionary in d.get("calles", []):
			var t := str(c.get("t", ""))
			if t in ArroyoCalles.NO_VEHICULAR or t == "service":
				continue
			var s: Array = c.get("s", [])
			var w := float(c.get("w", 0.0))
			if s.size() < 4 or w < 5.0:
				continue
			var a := Vector2(float(s[0]), float(s[1]))
			var b := Vector2(float(s[2]), float(s[3]))
			if a.distance_to(b) < 6.0 or Geometry2D.get_closest_point_to_segment(centro, a, b).distance_to(centro) > RADIO:
				continue
			var clave := Vector4i(roundi(a.x), roundi(a.y), roundi(b.x), roundi(b.y))
			if vistos.has(clave):
				continue
			vistos[clave] = true
			var dir := (b - a).normalized()
			var n := Vector2(-dir.y, dir.x)
			for lado: float in [-1.0, 1.0]:
				var o := n * lado * w * 0.25
				# en el carril de ida: de a a b por la derecha, de b a a por la izquierda
				if lado > 0.0:
					out.append([b + o, a + o, w * 0.5, t])
				else:
					out.append([a + o, b + o, w * 0.5, t])
	out.sort_custom(func(x: Array, y: Array) -> bool:
		return ((x[0] as Vector2) + (x[1] as Vector2)).distance_squared_to(centro * 2.0) < ((y[0] as Vector2) + (y[1] as Vector2)).distance_squared_to(centro * 2.0))
	return out


func _manejar(centro: Vector2, pasos_max: int) -> Dictionary:
	var escena := load("res://escenas/vehiculos/Carro.tscn") as PackedScene
	var carro := escena.instantiate() as Carro
	carro.name = "CarroPrueba"
	mundo.add_child(carro)
	carro.freeze = true
	await _fisicos(2)
	var rid := carro.get_rid()
	var cc_vivos: Dictionary = _cc.get("_vivos") if _cc else {}
	var tv_cuerpos: Dictionary = _tv.get("_cuerpos") if _tv else {}
	var choques := {}
	var lugares := []
	var muebles := _muebles_horneados()
	var pasos := 0
	var carriles := _carriles(centro)
	var recorridos := 0
	var paso_m := 2.0
	var excluir := [rid]
	if jugador is CollisionObject3D:
		excluir.append((jugador as CollisionObject3D).get_rid())
	for ca: Array in carriles:
		if pasos >= pasos_max:
			break
		var a: Vector2 = ca[0]
		var b: Vector2 = ca[1]
		var largo := a.distance_to(b)
		var dir := (b - a) / largo
		recorridos += 1
		var s := 1.0
		var ultimo_choque := -100.0
		while s < largo - 1.0 and pasos < pasos_max:
			var p := a + dir * s
			var g := ciudad.a_escena(Vector3(p.x, 0.0, p.y))
			g.y = ciudad.altura_escena(g) + 0.25
			var adelante := Vector3(dir.x, 0.0, dir.y)
			var xf := Transform3D(Basis.looking_at(adelante, Vector3.UP), g)
			carro.global_transform = xf
			# ColisionesCercanas arma los cuerpos alrededor del jugador
			jugador.global_position = g + Vector3(0, 30.0, 0)
			jugador.set("velocity", Vector3.ZERO)
			await get_tree().physics_frame
			cc_vivos = _cc.get("_vivos") if _cc else {}
			var par := PhysicsTestMotionParameters3D.new()
			par.from = xf
			par.motion = adelante * paso_m
			par.exclude_bodies = excluir
			par.margin = 0.02
			var res := PhysicsTestMotionResult3D.new()
			pasos += 1
			if PhysicsServer3D.body_test_motion(rid, par, res):
				var n := res.get_collision_normal()
				var punto := res.get_collision_point()
				var piso := ciudad.altura_escena(punto)
				if n.y < 0.6 and punto.y - piso > 0.4 and s - ultimo_choque > 3.0:
					var col := res.get_collider()
					var crid := res.get_collider_rid()
					var que := "otro"
					if cc_vivos.values().has(crid):
						que = "mobiliario_cercano"
					elif tv_cuerpos.values().has(crid):
						que = "parque_transporte"
					elif col is Node and (col as Node).is_in_group("vehiculos"):
						que = "carro"
					elif col is StaticBody3D and (col as Node).name == "Colision":
						# ¿la caja horneada de un poste, semáforo o puesto (aunque ya no se dibuje)?
						var rq := ciudad.a_real(punto)
						que = "colision_cuadro"
						var cel: Variant = muebles.get(Vector2i(floori(rq.x), floori(rq.z)))
						if cel != null:
							que = "mueble_horneado:" + str(cel)
					elif col is Node:
						que = "nodo:" + String((col as Node).name)
					choques[que] = int(choques.get(que, 0)) + 1
					ultimo_choque = s
					var rp := ciudad.a_real(punto)
					if lugares.size() < 40:
						lugares.append([que, snappedf(rp.x, 0.01), snappedf(rp.z, 0.01), snappedf(punto.y - piso, 0.01), ca[3]])
			s += paso_m
	carro.queue_free()
	var r := {"carriles": recorridos, "pasos": pasos, "metros": pasos * paso_m, "choques": choques, "lugares": lugares}
	_log("  manejo a ≤ %.0f m de (%.0f, %.0f): %d carriles, %d m, choques %s" % [RADIO, centro.x, centro.y, recorridos, pasos * paso_m, choques])
	if not lugares.is_empty():
		_log("    dónde: %s" % [lugares])
	return r


## Celdas de 1 m (REAL) alrededor de cada poste, semáforo y puesto horneado de los
## cuadros cargados (posición ORIGINAL, aunque MobiliarioArroyo lo haya movido o
## escondido): para saber si un choque con «Colision» fue contra su caja.
func _muebles_horneados() -> Dictionary:
	var out := {}
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var origen := Vector2(k.x * ciudad.tamano_cuadro(), k.y * ciudad.tamano_cuadro())
		for tipo: String in MobiliarioArroyo.HORNEADOS:
			var mmi := nodo.get_node_or_null("Mob_" + tipo) as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var mm := mmi.multimesh
			var orig: Dictionary = mm.get_meta("mob_arroyo", {})
			var r := float(MobiliarioArroyo.HORNEADOS[tipo][0]) + 0.6
			for i in mm.instance_count:
				var xf: Transform3D = orig.get(i, mm.get_instance_transform(i))
				var p := origen + Vector2(xf.origin.x, xf.origin.z)
				for x in range(floori(p.x - r), floori(p.x + r) + 1):
					for z in range(floori(p.y - r), floori(p.y + r) + 1):
						out[Vector2i(x, z)] = tipo
	return out


## Qué es un cuerpo con el que se topó una consulta.
func _que_es(col: Variant, crid: RID) -> String:
	var cc_vivos: Dictionary = _cc.get("_vivos") if _cc else {}
	var tv_cuerpos: Dictionary = _tv.get("_cuerpos") if _tv else {}
	if cc_vivos.values().has(crid):
		return "mobiliario_cercano"
	if tv_cuerpos.values().has(crid):
		return "parque_transporte"
	if col is Node and (col as Node).is_in_group("vehiculos"):
		return "carro"
	if col is StaticBody3D and (col as Node).name == "Colision":
		return "colision_cuadro"
	if col is Node:
		return "nodo:" + String((col as Node).name)
	return "otro"
