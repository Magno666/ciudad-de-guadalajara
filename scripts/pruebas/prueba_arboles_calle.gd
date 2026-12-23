extends Node
## Árboles plantados en la calle, con el juego corriendo (docs/arboles_calle.md):
##   godot res://escenas/Mundo.tscn -- --arboles-calle-prueba=/tmp/salida/arboles_calle \
##     [--arboles-en-calle]   (como antes: ArbolesOsm no filtra)
## En la esquina Calle Industria / Calz. Independencia Norte (Col. San Juan de
## Dios; la de las capturas de prueba) y en los cuadros cargados alrededor:
##  1. Cuenta, por fuente, los árboles DIBUJADOS cuya base cae en el arroyo de
##     una calle (las calles de cada cuadro cargado y sus vecinos se leen aquí
##     mismo del intermedio, sin depender de ArbolesOsm):
##     banqueta (Mob_arbol horneado), osm (ArbolesOsm), transporte (parques de
##     TransporteVisible: foto, pino, palma, jacaranda; arbusto aparte).
##  2. Colisión fantasma: rayos de 1 m a 1.2 m de alto que cruzan el centro de
##     cada árbol que cae en la calle (de las fuentes horneadas): si choca algo y
##     el árbol no se dibuja, estorba al manejar sin verse.
##  3. Fotos: a pie en la esquina hacia los 4 rumbos, una aérea y la copa
##     pegada a la cámara con y sin el desvanecido (`cerca` del shader del árbol).
## Escribe <carpeta>/resultados.txt y .json; imprime «PRUEBA FIN» y sale.

const ESQUINA := Vector2(712.16, -160.23)
const RADIO_CONTEO := 400.0

var carpeta := "/tmp/arboles_calle"
var mundo: Node
var ciudad: Ciudad
var jugador: Node3D
var _pivote: Node3D
var _arboles: Node
var _lineas: PackedStringArray = []
var _res := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--arboles-calle-prueba="):
			carpeta = a.trim_prefix("--arboles-calle-prueba=")
	DirAccess.make_dir_recursive_absolute(carpeta)
	mundo = get_parent()
	ciudad = mundo.get_node("Ciudad")
	jugador = mundo.get_node("Jugador")
	_pivote = jugador.get_node("PivoteCamara")
	_arboles = mundo.get_node_or_null("ArbolesOsm")
	_correr.call_deferred()


func _log(t: String) -> void:
	print("arboles_calle: ", t)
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
	# ArbolesOsm y TransporteVisible arman en hilos / por partes
	await _seg(4.0)


func _poner(real: Vector2, rumbo: float, alto := 0.35) -> void:
	var p := ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	p.y = ciudad.altura_escena(p) + alto
	jugador.global_position = p
	jugador.set("velocity", Vector3.ZERO)
	_pivote.rotation.y = rumbo
	await _fisicos(4)


func _correr() -> void:
	var t0 := Time.get_ticks_msec()
	var antes := "--arboles-en-calle" in OS.get_cmdline_user_args()
	_log("modo: %s" % ("ANTES (--arboles-en-calle: sin filtro)" if antes else "DESPUÉS (filtro de ArroyoCalles)"))
	ciudad.cargar_ya(ciudad.a_escena(Vector3(ESQUINA.x, 0.0, ESQUINA.y)))
	await _poner(ESQUINA, 0.0, 2.0)
	await _esperar_carga()
	await _esperar_carga()
	await _poner(ESQUINA + Vector2(3.0, 1.0), 0.0)
	await _seg(2.0)
	_contar()
	# fotos a pie: hacia el norte, sur, oriente, poniente (rumbo = giro del pivote)
	for par in [["n", 0.0], ["s", PI], ["o", -PI * 0.5], ["p", PI * 0.5]]:
		await _poner(ESQUINA + Vector2(3.0, 1.0), float(par[1]))
		await _seg(1.0)
		await _foto("esquina_%s" % par[0])
	# las capturas de prueba: desde Calle Industria mirando al cruce (NO) y desde el cruce al norte
	await _poner(ESQUINA + Vector2(14.0, 0.5), 0.9)
	await _seg(1.0)
	await _foto("industria_al_cruce")
	# aérea
	var cam := get_viewport().get_camera_3d()
	var arriba := Camera3D.new()
	mundo.add_child(arriba)
	var c := ciudad.a_escena(Vector3(ESQUINA.x, 0.0, ESQUINA.y))
	c.y = ciudad.altura_escena(c)
	arriba.global_position = c + Vector3(-25.0, 45.0, 35.0)
	arriba.look_at(c + Vector3(-8.0, 0.0, 5.0))
	arriba.make_current()
	await _seg(0.5)
	await _foto("aerea")
	arriba.queue_free()
	if cam:
		cam.make_current()
	await _copa_en_camara()
	# otra vez, ya con todo asentado (los troncos se quitan en un hilo)
	_log("pendientes de ArbolesOsm: troncos=%d sin intermedio=%d" % [
		(_arboles.get("_troncos") as Dictionary).size(), (_arboles.get("_sin_intermedio") as Dictionary).size()])
	_res["primera"] = {"en_arroyo": _res.get("en_arroyo"), "colision": _res.get("colision")}
	_contar()
	_res["ms"] = Time.get_ticks_msec() - t0
	var fa := FileAccess.open(carpeta + "/resultados.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify(_res, "\t"))
	fa = FileAccess.open(carpeta + "/resultados.txt", FileAccess.WRITE)
	fa.store_string("\n".join(_lineas) + "\n")
	fa.close()
	# web: el subidor (scripts/pruebas_web/subidor_pruebas.gd) sube en fila; con
	# quit() inmediato se quedaban las últimas fotos
	await _seg(15.0)
	print("PRUEBA FIN")
	get_tree().quit()


## Datos de calles independientes de ArbolesOsm (cuadros cargados y vecinos).
func _calles() -> Dictionary:
	var out := {}
	for k: Vector2i in ciudad.cuadros_actuales():
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var n := k + Vector2i(dx, dz)
				if out.has(n):
					continue
				var r := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [n.x, n.y])
				var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(r)) if not r.is_empty() and FileAccess.file_exists(r) else null
				out[n] = ArroyoCalles.preparar(d.get("calles", []), d.get("cruces", [])) if d is Dictionary else {}
	return out


func _contar() -> void:
	var previos := {}   # cuadros con calles que ArbolesOsm ya había registrado
	for n: Vector2i in ArroyoCalles.registrados():
		previos[n] = true
	var faltan: Dictionary = _arboles.get("_faltan") if _arboles else {}
	_log("antes de la prueba: %d cuadros con calles registradas; %d cargados; ArbolesOsm esperando vecinos en %d cuadros: %s" % [
		previos.size(), ciudad.cuadros_actuales().size(), faltan.size(), faltan])
	# las calles van al registro compartido (las que ya puso ArbolesOsm son iguales)
	var calles := _calles()
	for n: Vector2i in calles:
		ArroyoCalles.registrar(n, calles[n])
	var foto_malla: Mesh = _arboles.get("config").get("malla") if _arboles and _arboles.get("config") else null
	var tipos_tv := {}
	for t in [VegetacionParque.PINO, VegetacionParque.PALMA, VegetacionParque.JACARANDA, VegetacionParque.ARBUSTO]:
		tipos_tv[VegetacionParque.malla(t)] = "transporte_arbusto" if t == VegetacionParque.ARBUSTO else "transporte"
	var tot := {}
	var en := {}
	var cerca := []
	var dibujados_en_calle := {}   # Vector2i(dm) -> true
	var diag := []
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		for mmi in nodo.find_children("*", "MultiMeshInstance3D", true, false):
			var mi := mmi as MultiMeshInstance3D
			if mi.multimesh == null or not mi.visible:
				continue
			var mm := mi.multimesh
			var fuente := ""
			if mi.name == &"Mob_arbol" or mi.name == &"ArbolesOsm":
				fuente = "osm" if mi.name == &"ArbolesOsm" else ""
			elif mm.mesh == foto_malla:
				fuente = "transporte"
			elif tipos_tv.has(mm.mesh):
				fuente = tipos_tv[mm.mesh]
			else:
				continue
			for i in mm.instance_count:
				var f := fuente
				if f.is_empty():
					f = "osm" if mm.use_custom_data and mm.get_instance_custom_data(i).a > 0.5 else "banqueta"
				var g := mi.global_transform * mm.get_instance_transform(i)
				var real3 := ciudad.a_real(g.origin)
				var real := Vector2(real3.x, real3.z)
				if real.distance_to(ESQUINA) > RADIO_CONTEO:
					continue
				tot[f] = int(tot.get(f, 0)) + 1
				var tipo := ArroyoCalles.tipo_en(real)
				if tipo.is_empty():
					continue
				en[f] = int(en.get(f, 0)) + 1
				dibujados_en_calle[Vector2i(roundi(real.x * 10.0), roundi(real.y * 10.0))] = true
				if real.distance_to(ESQUINA) < 60.0:
					cerca.append([f, snappedf(real.x, 0.01), snappedf(real.y, 0.01), tipo])
				if diag.size() < 40:
					# ¿qué cuadro trae esa calle y ArbolesOsm la tenía?
					var con := []
					for dx in range(-1, 2):
						for dz in range(-1, 2):
							var n := k + Vector2i(dx, dz)
							if calles.has(n) and _cae(real, calles[n]):
								con.append([n, previos.has(n), FuenteMapa.estado("res://mapa/intermedio/c_%d_%d.json" % [n.x, n.y])])
					diag.append([f, snappedf(real.x, 0.01), snappedf(real.y, 0.01), tipo, k, nodo.has_meta("arboles_osm"), con])
	_log("árboles dibujados a ≤ %.0f m de la esquina: %s" % [RADIO_CONTEO, tot])
	_log("de ellos con la base en el arroyo: %s" % [en])
	_log("en el arroyo a ≤ 60 m de la esquina: %s" % [cerca])
	_res["dibujados"] = tot
	_res["en_arroyo"] = en
	_res["en_arroyo_esquina_60m"] = cerca
	_log("detalle [fuente, x, z, tipo, cuadro, ArbolesOsm lo plantó, [cuadro de la calle, ArbolesOsm la tenía, estado FuenteMapa]]: %s" % [diag])
	_res["detalle"] = str(diag)
	# medición de ArbolesOsm
	if _arboles:
		_log("ArbolesOsm: quitados_calle=%s instancias=%s calles registradas=%d troncos pedidos/aplicados/caras=%s/%s/%s replantados=%s" % [
			_arboles.get("quitados_calle"), _arboles.get("instancias"), ArroyoCalles.cuantos(),
			_arboles.get("troncos_pedidos"), _arboles.get("troncos_aplicados"), _arboles.get("caras_quitadas"), _arboles.get("replantados")])
	_fantasmas(dibujados_en_calle)


## Árboles de las fuentes horneadas (Mob_arbol original del cuadro + "arboles"
## del intermedio) que caen en la calle: ¿hay colisión ahí sin árbol dibujado?
func _fantasmas(dibujados: Dictionary) -> void:
	var espacio: PhysicsDirectSpaceState3D = jugador.get_world_3d().direct_space_state
	var n := 0
	var con_choque := 0
	var visibles_con_choque := 0
	var ejemplos := []
	var yo := Vector2(ciudad.a_real(jugador.global_position).x, ciudad.a_real(jugador.global_position).z)
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var origen := Vector2(k.x, k.y) * ciudad.tamano_cuadro()
		var pts := PackedVector2Array()
		var mob := nodo.get_node_or_null("Mob_arbol") as MultiMeshInstance3D
		if mob:
			var mm: MultiMesh = mob.get_meta("mm_original", mob.multimesh)
			for i in mm.instance_count:
				if mm.use_custom_data and mm.get_instance_custom_data(i).a > 0.5:
					continue
				var o := mm.get_instance_transform(i).origin
				pts.append(origen + Vector2(o.x, o.z))
		var r := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y])
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(r)) if not r.is_empty() and FileAccess.file_exists(r) else null
		if d is Dictionary:
			for a in d.get("arboles", []):
				pts.append(Vector2(float(a[0]), float(a[1])))
		for p in pts:
			# los de banqueta solo tienen cuerpo cerca del jugador (ColisionesCercanas)
			if p.distance_to(yo) > 30.0 and p.distance_to(ESQUINA) > RADIO_CONTEO:
				continue
			if not ArroyoCalles.en_arroyo(p):
				continue
			n += 1
			var e := ciudad.a_escena(Vector3(p.x, 0.0, p.y))
			e.y = ciudad.altura_escena(e) + 1.2
			var hit := false
			var que := ""
			for dir in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0.7071, 0, 0.7071), Vector3(0.7071, 0, -0.7071)]:
				var q := PhysicsRayQueryParameters3D.create(e - dir * 0.6, e + dir * 0.6)
				q.exclude = [jugador.get_rid()]
				var h: Dictionary = espacio.intersect_ray(q)
				# carros y personas que pasan no cuentan (solo lo estático)
				if not h.is_empty() and not (h.get("collider") is RigidBody3D or h.get("collider") is CharacterBody3D or h.get("collider") is AnimatableBody3D):
					hit = true
					var col: Variant = h.get("collider")
					que = "cuerpo sin nodo (ColisionesCercanas)" if col == null else str((col as Node).get_path()).trim_prefix("/root/")
					break
			if hit:
				con_choque += 1
				var visible := dibujados.has(Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0)))
				if visible:
					visibles_con_choque += 1
				if not visible and (que as String).ends_with("Colision"):
					que += " " + _caras_cerca(nodo, p - origen)
				if ejemplos.size() < 15:
					ejemplos.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), "dibujado" if visible else "INVISIBLE", que])
	_log("árboles en la calle revisados por colisión: %d · con algo sólido en el tronco: %d (de esos, dibujados: %d; FANTASMA: %d) %s" % [
		n, con_choque, visibles_con_choque, con_choque - visibles_con_choque, ejemplos])
	_res["colision"] = {"revisados": n, "con_choque": con_choque, "dibujados": visibles_con_choque,
		"fantasmas": con_choque - visibles_con_choque, "ejemplos": ejemplos}


## Copa pegada a la cámara: el jugador junto a un árbol de banqueta de espaldas a
## él (la cámara queda dentro de la copa). Foto sin y con el desvanecido.
func _copa_en_camara() -> void:
	var foto_malla: Mesh = _arboles.get("config").get("malla") if _arboles and _arboles.get("config") else null
	if foto_malla == null:
		return
	var mat := foto_malla.surface_get_material(0) as ShaderMaterial
	var yo := Vector2(ciudad.a_real(jugador.global_position).x, ciudad.a_real(jugador.global_position).z)
	var mejor := Vector2.INF
	var alto := 0.0
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var mob := nodo.get_node_or_null("Mob_arbol") as MultiMeshInstance3D
		if mob == null:
			continue
		for i in mob.multimesh.instance_count:
			var g := mob.global_transform * mob.multimesh.get_instance_transform(i)
			var r3 := ciudad.a_real(g.origin)
			var r := Vector2(r3.x, r3.z)
			if r.distance_to(yo) < mejor.distance_to(yo) and not ArroyoCalles.en_arroyo(r):
				mejor = r
				alto = g.basis.get_scale().y
	if mejor == Vector2.INF:
		return
	_log("copa en cámara: árbol en %s (escala %.2f)" % [mejor, alto])
	# el jugador 2 m adelante del tronco, mirando lejos de él: la cámara (4 m atrás) cae en la copa
	var rumbo := 0.3
	var adelante := Vector2(-sin(rumbo), -cos(rumbo))
	await _poner(mejor + adelante * 1.6, rumbo)
	var inc := _pivote.get_node_or_null("Inclinacion") as Node3D
	if inc:
		inc.rotation.x = -0.15
	await _seg(1.0)
	var antes: Variant = mat.get_shader_parameter("cerca") if mat else null
	if mat:
		mat.set_shader_parameter("cerca", Vector2.ZERO)
	await _seg(0.3)
	await _foto("copa_camara_sin_desvanecer")
	if mat:
		mat.set_shader_parameter("cerca", antes if antes != null else Vector2(1.5, 3.5))
	await _seg(0.3)
	await _foto("copa_camara_con_desvanecer")


## ¿p cae en alguno de estos datos de ArroyoCalles? (registra y consulta aparte)
func _cae(p: Vector2, datos: Dictionary) -> bool:
	var celda := Vector2i(floori(p.x / ArroyoCalles.CELDA), floori(p.y / ArroyoCalles.CELDA))
	if not datos.has(celda):
		return false
	var d: PackedFloat32Array = datos[celda]
	var i := 0
	while i < d.size():
		var ox := p.x - d[i]
		var oz := p.y - d[i + 1]
		var r := d[i + 5] - ArroyoCalles.MARGEN
		if d[i + 4] < 0.0:
			if ox * ox + oz * oz < r * r:
				return true
		else:
			var t := ox * d[i + 2] + oz * d[i + 3]
			if t >= 0.0 and t <= d[i + 4] and absf(ox * d[i + 3] - oz * d[i + 2]) < r:
				return true
		i += ArroyoCalles.PASO
	return false


## Diagnóstico de la colisión horneada en `local`: marca de ArbolesOsm y caras cerca.
func _caras_cerca(nodo: Node3D, local: Vector2) -> String:
	var cuerpo := nodo.get_node_or_null("Colision")
	if cuerpo == null:
		return "(sin Colision)"
	for h in cuerpo.get_children():
		if h is CollisionShape3D and (h as CollisionShape3D).shape is ConcavePolygonShape3D:
			var forma := (h as CollisionShape3D).shape as ConcavePolygonShape3D
			var c := 0
			var caras := forma.get_faces()
			for v in caras:
				if Vector2(v.x, v.z).distance_to(local) < 0.3:
					c += 1
			return "(sin_troncos=%s, %d caras, %d vértices a < 0.3 m)" % [forma.get_meta("sin_troncos", "-"), caras.size() / 3, c]
	return "(sin forma cóncava)"
