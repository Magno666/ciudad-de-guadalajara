extends Node
## Auditoría de colisiones con el juego corriendo (docs/colisiones.md):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --colisiones-prueba=/ruta/carpeta \
##     [--lugares=centro,colonia] [--sin-fotos]
## En cada lugar (Centro = junto a la Catedral; colonia densa = cuadro 12,-7) choca
## a pie y en carro contra cada tipo de cosa sólida y dice si la ATRAVESÓ:
##  - mobiliario (Mob_<tipo> de los cuadros): banca, poste, árbol de banqueta,
##    bote, puesto, semáforo; árboles de parque (ArbolesOsm);
##  - edificios de OSM, de huellas ML (Google/Microsoft) y del relleno;
##  - monumento (el más cercano), carro estacionado;
##  - carro sin conductor (misma física que el tránsito) contra el jugador parado
##    y contra un peatón;
##  - peatones (MultiMesh) contra edificios: rutas, caminando, cayéndose hacia
##    una pared y empujados despacio por un carro contra una pared.
## Mide además ms de física por cuadro y cuerpos/formas, a pie y manejando rápido.
## Escribe <carpeta>/resultados.txt y resultados.json y una foto por choque.
## Criterio "atravesó": el centro del jugador entra a la huella del objeto (o al
## polígono del edificio más de 15 cm; el carro: su frente > 50 cm adentro, o
## el objeto dentro de su caja).

const LUGARES := {"centro": Vector2(44.91, -1.29), "colonia": Vector2(3125.0, -1625.0)}
## Medias huellas (x, z) VISIBLES de cada mobiliario en sus coordenadas (para juzgar).
const HUELLAS := {
	"banca": Vector2(1.3, 0.33), "bote": Vector2(0.28, 0.25), "arbol": Vector2(0.2, 0.2),
	"poste": Vector2(0.12, 0.12), "semaforo": Vector2(0.15, 0.15), "puesto": Vector2(1.1, 0.65),
	"arbol_parque": Vector2(0.2, 0.2),
}
const CAPSULA := 0.35

var carpeta := "/tmp/colisiones"
var lugares := PackedStringArray(["centro", "colonia"])
var fotos := true
var solo := PackedStringArray()   ## --solo=mobiliario,edificios,monumento,carros,peatones,medir
var depurar := false
var _movidas := 0       ## recentrados del origen (los resultados que lo cruzan no valen)
var _movidas_inicio := 0
var _tumbados_antes := 0
var mundo: Node
var ciudad: Ciudad
var jugador: Jugador
var peatones: Node
var resultados: Array = []
var mediciones: Array = []
var _pivote: Node3D
var _polis: Array = []   # [PackedVector2Array (escena), Rect2, categoría]
var _lugar := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--colisiones-prueba="):
			carpeta = a.trim_prefix("--colisiones-prueba=")
		elif a.begins_with("--lugares="):
			lugares = a.trim_prefix("--lugares=").split(",")
		elif a == "--sin-fotos":
			fotos = false
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a == "--depurar":
			depurar = true
	DirAccess.make_dir_recursive_absolute(carpeta)
	mundo = get_parent()
	ciudad = mundo.get_node("Ciudad")
	jugador = mundo.get_node("Jugador")
	peatones = mundo.get_node_or_null("Peatones")
	_pivote = jugador.get_node("PivoteCamara")
	ciudad.origen_movido.connect(_al_recentrar)
	_correr.call_deferred()


func _al_recentrar(d: Vector3) -> void:
	_movidas += 1
	print("colisiones: recentrado del origen d=%s" % d)
	for par in _polis:
		var pol: PackedVector2Array = par[0]
		for i in pol.size():
			pol[i] -= Vector2(d.x, d.z)
		par[0] = pol
		par[1] = Rect2((par[1] as Rect2).position - Vector2(d.x, d.z), (par[1] as Rect2).size)


func _toca(parte: String) -> bool:
	return solo.is_empty() or solo.has(parte)


# ---------------------------------------------------------------- utilidades

func _seg(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _fisicos(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _accion(nombre: String, si: bool) -> void:
	if si:
		Input.action_press(nombre)
	else:
		Input.action_release(nombre)


func _foto(nombre: String) -> void:
	if not fotos:
		return
	await RenderingServer.frame_post_draw
	var r := "%s/%s.png" % [carpeta, nombre]
	get_viewport().get_texture().get_image().save_png(r)


func _anotar(modo: String, tipo: String, atraveso: Variant, detalle: String) -> void:
	if _movidas != _movidas_inicio:
		atraveso = null
		detalle += " (se recentró el origen a media prueba: no cuenta)"
	_movidas_inicio = _movidas
	var fila := {"lugar": _lugar, "modo": modo, "tipo": tipo,
		"atraveso": atraveso, "detalle": detalle}
	resultados.append(fila)
	var txt := "SIN PRUEBA" if atraveso == null else ("ATRAVESÓ" if atraveso else "choca")
	print("colisiones: [%s] %s / %s: %s — %s" % [_lugar, modo, tipo, txt, detalle])


func _espacio() -> PhysicsDirectSpaceState3D:
	return mundo.get_world_3d().direct_space_state


func _rayo_libre(a: Vector3, b: Vector3, mascara := 0xFFFFFFFF) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, mascara)
	var ex: Array[RID] = [jugador.get_rid()]
	if jugador.carro:
		ex.append(jugador.carro.get_rid())
	q.exclude = ex
	return _espacio().intersect_ray(q).is_empty()


func _esperar_carga(max_s := 90.0) -> void:
	var limite := Time.get_ticks_msec() + int(max_s * 1000.0)
	await _fisicos(3)
	while Time.get_ticks_msec() < limite:
		if ciudad.cuadros_pendientes() == 0 and ciudad.cuadros_cargados() > 0 and _vecinos_cargados():
			break
		await _seg(0.2)
	await _seg(1.5)


## ¿Ya están en el árbol el cuadro del jugador y sus 8 vecinos? En la web los
## cuadros se BAJAN por HTTP antes de cargarse y mientras tanto no cuentan en
## cuadros_pendientes(): sin esto la prueba seguía sin piso ni paredes (pantalla
## negra en la colonia y carros que «atravesaban» edificios que no habían llegado).
func _vecinos_cargados() -> bool:
	var tam := ciudad.tamano_cuadro()
	var r := ciudad.a_real(jugador.global_position)
	var c := Vector2i(floori(r.x / tam), floori(r.z / tam))
	var actuales := ciudad.cuadros_actuales()
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var k := c + Vector2i(di, dj)
			if ciudad.existe_cuadro(k) and not actuales.has(k):
				return false
	return true


func _bajar_del_carro() -> void:
	if jugador.carro:
		var c := jugador.carro
		c.bajar()
		c.linear_velocity = Vector3.ZERO
		await _fisicos(2)


func _poner_jugador(p: Vector3, mirar: Vector3) -> void:
	_movidas_inicio = _movidas
	jugador.global_position = p
	jugador.velocity = Vector3.ZERO
	_pivote.rotation.y = atan2(-mirar.x, -mirar.z)
	await _fisicos(6)
	jugador.velocity = Vector3.ZERO


func _a_piso(p: Vector3) -> Vector3:
	return Vector3(p.x, ciudad.altura_escena(p) + 0.35, p.z)


# ---------------------------------------------------------------- lugares

func _ir_a(nombre: String) -> void:
	_lugar = nombre
	await _bajar_del_carro()
	var real: Vector2 = LUGARES[nombre]
	var p := ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	p.y = ciudad.altura_escena(p) + 2.0
	jugador.global_position = p
	ciudad.cargar_ya(p)
	await _esperar_carga()
	await _esperar_carga()
	# a la banqueta más cercana
	var mejor := Vector3.INF
	var yo := jugador.global_position
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for q in pts:
			var g := nodo.to_global(q)
			if Vector2(g.x - yo.x, g.z - yo.z).length() < Vector2(mejor.x - yo.x, mejor.z - yo.z).length():
				mejor = g
	if mejor != Vector3.INF:
		await _poner_jugador(_a_piso(mejor) + Vector3.UP * 0.3, Vector3.FORWARD)
	await _seg(2.0)
	_leer_edificios()


## Polígonos (en la escena) de los edificios de los cuadros cercanos, con su
## categoría: osm, ml (huellas Google/Microsoft) o relleno (generados).
func _leer_edificios() -> void:
	_polis.clear()
	var yo := ciudad.a_real(jugador.global_position)
	var tam := ciudad.tamano_cuadro()
	var c := Vector2i(floori(yo.x / tam), floori(yo.z / tam))
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var k := c + Vector2i(di, dj)
			var ruta := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y])
			if ruta.is_empty() or not FileAccess.file_exists(ruta):
				continue
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
			if not d is Dictionary:
				continue
			for e: Dictionary in d.get("edificios", []):
				if ExclusionMonumentos.excluido_edificio(e):
					continue
				var pol := PackedVector2Array()
				for q in e["p"]:
					pol.append(Vector2(float(q[0]) - ciudad.origen.x, float(q[1]) - ciudad.origen.z))
				if pol.size() < 3:
					continue
				var cat := "osm"
				if e.get("gen", false):
					cat = "relleno"
				elif str(e.get("ml", "")) in ["google", "ms"]:
					cat = "ml"
				var caja := Rect2(pol[0], Vector2.ZERO)
				for q in pol:
					caja = caja.expand(q)
				_polis.append([pol, caja, cat, e])


## Profundidad (m) del punto dentro de algún edificio (0 = afuera).
func _dentro(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var mejor := 0.0
	for par in _polis:
		var caja: Rect2 = par[1]
		if not caja.grow(0.1).has_point(q):
			continue
		var pol: PackedVector2Array = par[0]
		if not Geometry2D.is_point_in_polygon(q, pol):
			continue
		var d := INF
		for i in pol.size():
			d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pol[i], pol[(i + 1) % pol.size()])))
		mejor = maxf(mejor, d)
	return mejor


# ---------------------------------------------------------------- mobiliario

## Instancias globales de un tipo de mobiliario en los cuadros cargados.
func _instancias(tipo: String) -> Array[Transform3D]:
	var lista: Array[Transform3D] = []
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		if tipo == "arbol_parque":
			var osm := nodo.get_node_or_null("ArbolesOsm") as MultiMeshInstance3D
			if osm:
				for i in osm.multimesh.instance_count:
					lista.append(osm.global_transform * osm.multimesh.get_instance_transform(i))
		var mmi := nodo.get_node_or_null("Mob_" + ("arbol" if tipo == "arbol_parque" else tipo)) as MultiMeshInstance3D
		if mmi == null:
			continue
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var de_parque := mm.use_custom_data and mm.get_instance_custom_data(i).a > 0.5
			if (tipo == "arbol_parque") != de_parque:
				continue
			lista.append(mmi.global_transform * mm.get_instance_transform(i))
	for i in lista.size():
		lista[i].basis = lista[i].basis.orthonormalized()
	return lista


## Todos los puntos del mobiliario cercano (para no chocar con otro en el camino).
func _todos_props(centro: Vector3, radio: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for tipo: String in HUELLAS:
		for t in _instancias(tipo):
			if t.origin.distance_to(centro) < radio:
				pts.append(t.origin)
	return pts


## Dirección libre para llegar a `p` desde `largo` m (rayos sin paredes, sin
## otro mueble en el pasillo, piso parejo y fuera de edificios). Vector3.ZERO si no hay.
func _acceso(p: Vector3, largo: float, ancho: float, otros: PackedVector3Array) -> Vector3:
	for k in 16:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0)
		var s := p + d * largo
		if absf(ciudad.altura_escena(s) - ciudad.altura_escena(p)) > 0.8:
			continue
		var lado := d.cross(Vector3.UP)
		var ok := true
		for off: float in [-ancho * 0.5, 0.0, ancho * 0.5]:
			for alto: float in [0.6, 1.2]:
				var a := p + d * 0.9 + lado * off + Vector3.UP * alto
				a.y = ciudad.altura_escena(a) + alto
				var b := s + lado * off
				b.y = ciudad.altura_escena(b) + alto
				if not _rayo_libre(a, b):
					ok = false
		if not ok:
			continue
		for t in range(2, int(largo) + 1):
			if _dentro(p + d * float(t)) > 0.0:
				ok = false
		for o in otros:
			if o.distance_to(p) < 0.05:
				continue
			var rel := o - p
			var a_lo_largo := rel.dot(d)
			if a_lo_largo > -0.5 and a_lo_largo < largo + 1.0 and absf(rel.dot(lado)) < ancho * 0.5 + 0.9:
				ok = false
				break
		if ok:
			return d
	return Vector3.ZERO


## Choca a pie contra el objeto en `xf` de media huella `h` viniendo de `d`.
## Si el objeto se puede mover (un carro), `cuerpo` da su lugar en cada paso.
## "atraveso": null si ni llegó a tocarlo (algo lo desvió antes).
func _a_pie_contra(xf: Transform3D, h: Vector2, d: Vector3, largo: float, cuerpo: Node3D = null) -> Dictionary:
	var inicio := _a_piso(xf.origin + d * largo)
	await _poner_jugador(inicio, -d)
	_accion("mover_adelante", true)
	_accion("correr", true)
	var dentro := false
	var dmin := INF
	var t := 0.0
	var dur := largo / 5.0 + 1.5
	while t < dur:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if cuerpo:
			xf = cuerpo.global_transform
		var loc := xf.affine_inverse() * jugador.global_position
		dmin = minf(dmin, Vector2(loc.x, loc.z).length())
		if absf(loc.x) < h.x + 0.1 and absf(loc.z) < h.y + 0.1:
			dentro = true
	_accion("mover_adelante", false)
	_accion("correr", false)
	var loc_fin := xf.affine_inverse() * jugador.global_position
	var llego := dentro or dmin < h.length() + CAPSULA + 0.4
	return {"atraveso": dentro if llego else null, "dmin": dmin, "fin": Vector2(loc_fin.x, loc_fin.z)}


var _mio: Carro = null   ## el carro de las pruebas (siempre el mismo)
var _evitar: Carro = null  ## el carro parado de la prueba carro-carro (nunca subirse a él)

## Sube al jugador a su carro de pruebas (el estacionado más cercano la primera vez).
func _subir() -> Carro:
	if jugador.carro:
		return jugador.carro
	if is_instance_valid(_mio) and _mio != _evitar and _mio.conductor == null:
		_mio.subir(jugador)
		await _fisicos(2)
		return _mio
	var mejor: Carro = null
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c == _evitar or c.conductor != null or c.process_mode == Node.PROCESS_MODE_DISABLED or c.dos_ruedas:
			continue
		if mejor == null or c.global_position.distance_to(jugador.global_position) < mejor.global_position.distance_to(jugador.global_position):
			mejor = c
	if mejor == null:
		return null
	_mio = mejor
	mejor.subir(jugador)
	await _fisicos(2)
	return mejor


func _lanzar(c: Carro, pos: Vector3, d: Vector3, v: float) -> void:
	var t := Transform3D(Basis.looking_at(d, Vector3.UP), pos)
	PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	c.global_transform = t
	c.angular_velocity = Vector3.ZERO
	c.linear_velocity = d * v
	if "descompuesto" in c:
		c.descompuesto = false
	c.sleeping = false


## Choca en carro a `v` m/s contra el punto `blanco` viniendo de `d` (desde `largo`).
## `juez(c) -> float` dice cuánto atravesó en este paso (> 0 = atravesó).
func _en_carro_contra(blanco: Vector3, d: Vector3, largo: float, v: float, juez: Callable) -> Dictionary:
	var c := await _subir()
	if c == null:
		return {"error": "sin carro"}
	_movidas_inicio = _movidas
	var inicio := blanco + d * largo
	inicio.y = ciudad.altura_escena(inicio) + 0.6
	# que el carro no quede encimado en algo (guarnición, muro): la física lo
	# sacaría por abajo del piso y la prueba no valdría
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = (c.get_node("Colision") as CollisionShape3D).shape
	q.transform = Transform3D(Basis.looking_at(-d, Vector3.UP), inicio) * (c.get_node("Colision") as Node3D).transform
	q.exclude = [c.get_rid(), jugador.get_rid()]
	q.collision_mask = c.collision_mask
	if not _espacio().intersect_shape(q, 1).is_empty():
		return {"error": "encimado al ponerlo"}
	_lanzar(c, inicio, -d, v)
	_accion("mover_adelante", true)
	var peor := 0.0
	var vmax := 0.0
	var t := 0.0
	var dur := largo / v + 1.2
	while t < dur:
		await get_tree().physics_frame
		if not is_instance_valid(c):
			_accion("mover_adelante", false)
			return {"error": "el carro se liberó a media prueba (recentrado/streaming)"}
		t += get_physics_process_delta_time()
		peor = maxf(peor, float(juez.call(c)))
		vmax = maxf(vmax, c.linear_velocity.length())
		if depurar and Engine.get_physics_frames() % 10 == 0:
			print("  depurar carro: t=%.2f pos=%s sobre_piso=%.2f v=%s" % [t, c.global_position, c.global_position.y - ciudad.altura_escena(c.global_position), c.linear_velocity])
	_accion("mover_adelante", false)
	var resto := c.linear_velocity.length()
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO
	return {"peor": peor, "vmax_kmh": vmax * 3.6, "v_fin_kmh": resto * 3.6}


func _probar_mobiliario() -> void:
	var yo := jugador.global_position
	var otros := _todos_props(yo, 120.0)
	for tipo: String in HUELLAS:
		var lista := _instancias(tipo)
		lista.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.distance_to(yo) < b.origin.distance_to(yo))
		var h: Vector2 = HUELLAS[tipo]
		# a pie
		var hecho := false
		for xf: Transform3D in lista.slice(0, 25):
			if xf.origin.distance_to(yo) > 110.0:
				break
			var d := _acceso(xf.origin, 6.0, 0.8, otros)
			if d == Vector3.ZERO:
				continue
			var r: Dictionary = await _a_pie_contra(xf, h, d, 6.0)
			await _foto("%s_pie_%s" % [_lugar, tipo])
			_anotar("a pie", tipo, r.atraveso, "dist. mín. al centro %.2f m" % r.dmin)
			hecho = true
			break
		if not hecho:
			_anotar("a pie", tipo, null, "no hay %s con acceso libre cerca (%d cargados)" % [tipo, lista.size()])
		# en carro, a 50 km/h
		hecho = false
		for xf: Transform3D in lista.slice(0, 40):
			if xf.origin.distance_to(yo) > 140.0:
				break
			var d := _acceso(xf.origin, 16.0, 2.4, otros)
			if d == Vector3.ZERO:
				continue
			var punto := xf.origin
			var cerc := mundo.get_node_or_null("ColisionesCercanas")
			_tumbados_antes = int(cerc.tumbados) if cerc and "tumbados" in cerc else 0
			var cerca := [INF]  # distancia mínima del objeto a la caja del carro
			var r: Dictionary = await _en_carro_contra(punto, d, 16.0, 13.9, func(c: Carro) -> float:
				var loc := c.global_transform.affine_inverse() * punto
				var mx := c.mitad.x - absf(loc.x)
				var mz := c.mitad.z - absf(loc.z)
				cerca[0] = minf(cerca[0], Vector2(maxf(-mx, 0.0), maxf(-mz, 0.0)).length())
				return minf(mx, mz) if mx > 0.0 and mz > 0.0 else 0.0)
			if r.has("error"):
				continue
			await _foto("%s_carro_%s" % [_lugar, tipo])
			# > 0.3 m: el objeto quedó bien adentro del carro (no es el hundimiento
			# de un paso de física al chocar)
			var paso: Variant = r.peor > 0.3
			if r.peor <= 0.0 and float(cerca[0]) > h.length() + 0.6:
				paso = null  # el carro ni llegó (se desvió)
			var extra := ""
			if cerc and "tumbados" in cerc and int(cerc.tumbados) > _tumbados_antes and cerc.config.derribables.has(tipo):
				# derribable: el carro lo tumbó (salió volando), no lo atravesó
				paso = false
				extra = " — lo TUMBÓ (sale suelto)"
			_anotar("carro 50 km/h", tipo, paso, "dentro de la caja %.2f m; lo más cerca %.2f m; vel. al final %.0f km/h%s" % [r.peor, cerca[0], r.v_fin_kmh, extra])
			hecho = true
			await _bajar_del_carro()
			break
		if not hecho:
			_anotar("carro 50 km/h", tipo, null, "sin acceso libre de 16 m")
		yo = jugador.global_position


# ---------------------------------------------------------------- edificios

## Pared candidata de un edificio de categoría `cat`: [punto medio (escena), normal hacia afuera].
func _paredes(cat: String, largo_min: float) -> Array:
	var yo := jugador.global_position
	var lista: Array = []
	for par in _polis:
		if par[2] != cat:
			continue
		var e: Dictionary = par[3]
		if float(e.get("h", 0.0)) < 2.5:
			continue
		var pol: PackedVector2Array = par[0]
		var area := 0.0
		for i in pol.size():
			area += pol[i].x * pol[(i + 1) % pol.size()].y - pol[(i + 1) % pol.size()].x * pol[i].y
		var tapadas := {}
		for oc in e.get("oc", []):
			tapadas[int(oc[0])] = true
		for i in pol.size():
			if tapadas.has(i):
				continue
			var a := pol[i]
			var b := pol[(i + 1) % pol.size()]
			if a.distance_to(b) < largo_min:
				continue
			var m := (a + b) * 0.5
			var dir := (b - a).normalized()
			var n := Vector2(dir.y, -dir.x) if area > 0.0 else Vector2(-dir.y, dir.x)
			# afuera de verdad (no pegado a otro edificio)
			var fuera := Vector3(m.x + n.x * 0.6, 0.0, m.y + n.y * 0.6)
			if _dentro(fuera) > 0.0 or Geometry2D.is_point_in_polygon(Vector2(fuera.x, fuera.z), pol):
				continue
			var mm := Vector3(m.x, 0.0, m.y)
			lista.append([mm, Vector3(n.x, 0.0, n.y), mm.distance_to(Vector3(yo.x, 0.0, yo.z))])
	lista.sort_custom(func(x: Array, y: Array) -> bool: return x[2] < y[2])
	return lista


func _probar_edificios(otros: PackedVector3Array) -> void:
	for cat in ["osm", "ml", "relleno"]:
		var paredes := _paredes(cat, 5.0)
		var hecho := false
		for w in paredes.slice(0, 40):
			var p: Vector3 = w[0]
			p.y = ciudad.altura_escena(p)
			var d := _acceso(p, 7.0, 0.8, otros)
			if d == Vector3.ZERO or d.dot(w[1]) < 0.9:
				d = w[1]
				if not _acceso_dir(p, d, 7.0, 0.8, otros):
					continue
			var inicio := _a_piso(p + d * 7.0)
			await _poner_jugador(inicio, -d)
			_accion("mover_adelante", true)
			_accion("correr", true)
			var peor := 0.0
			var t := 0.0
			while t < 3.2:
				await get_tree().physics_frame
				t += get_physics_process_delta_time()
				peor = maxf(peor, _dentro(jugador.global_position))
			_accion("mover_adelante", false)
			_accion("correr", false)
			await _foto("%s_pie_edificio_%s" % [_lugar, cat])
			if depurar:
				_quien(jugador.global_position, p, w[1])
			_anotar("a pie", "edificio " + cat, peor > 0.15, "%.2f m adentro" % peor)
			hecho = true
			break
		if not hecho:
			_anotar("a pie", "edificio " + cat, null, "sin pared con acceso libre (%d candidatas)" % paredes.size())
		# en carro a 60 y a 150 km/h (CCD)
		paredes = _paredes(cat, 7.0)
		for v_kmh in [60.0, 150.0]:
			hecho = false
			var largo := 18.0 if v_kmh < 100.0 else 30.0
			for w in paredes.slice(0, 60):
				var p: Vector3 = w[0]
				p.y = ciudad.altura_escena(p)
				if not _acceso_dir(p, w[1], largo, 2.4, otros):
					continue
				var frente := func(c: Carro) -> float:
					var f := c.global_transform * Vector3(0, 0.5, -(c.mitad.z - 0.2))
					return maxf(_dentro(f) - 0.5, _dentro(c.global_position))
				var r: Dictionary = await _en_carro_contra(p, w[1], largo, v_kmh / 3.6, frente)
				if r.has("error"):
					continue
				await _foto("%s_carro%d_edificio_%s" % [_lugar, int(v_kmh), cat])
				_anotar("carro %d km/h" % int(v_kmh), "edificio " + cat, r.peor > 0.0,
					"frente %.2f m adentro (después del margen); vel. máx %.0f, al final %.0f km/h" % [r.peor, r.vmax_kmh, r.v_fin_kmh])
				hecho = true
				await _bajar_del_carro()
				break
			if not hecho:
				_anotar("carro %d km/h" % int(v_kmh), "edificio " + cat, null, "sin pared con %d m libres" % int(largo))


func _acceso_dir(p: Vector3, d: Vector3, largo: float, ancho: float, otros: PackedVector3Array) -> bool:
	var s := p + d * largo
	if absf(ciudad.altura_escena(s) - ciudad.altura_escena(p)) > 0.8:
		return false
	var lado := d.cross(Vector3.UP)
	for off: float in [-ancho * 0.5, 0.0, ancho * 0.5]:
		for alto: float in [0.6, 1.2]:
			var a := p + d * 0.5 + lado * off
			a.y = ciudad.altura_escena(a) + alto
			var b := s + lado * off
			b.y = ciudad.altura_escena(b) + alto
			if not _rayo_libre(a, b):
				return false
	for t in range(1, int(largo) + 1):
		if _dentro(p + d * float(t)) > 0.0:
			return false
	for o in otros:
		var rel := o - p
		var a_lo_largo := rel.dot(d)
		if a_lo_largo > -0.5 and a_lo_largo < largo + 1.0 and absf(rel.dot(lado)) < ancho * 0.5 + 0.9:
			return false
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Node3D
		if c == jugador.carro:
			continue
		var rel := c.global_position - p
		if rel.dot(d) > -2.0 and rel.dot(d) < largo + 2.0 and absf(rel.dot(lado)) < ancho * 0.5 + 1.5:
			return false
	return true


# ---------------------------------------------------------------- monumento

func _probar_monumento() -> void:
	var mons := mundo.get_node_or_null("Monumentos")
	if mons == null or mons.get_child_count() == 0:
		_anotar("a pie", "monumento", null, "no hay monumentos")
		return
	var yo := jugador.global_position
	var mejor: Node3D = null
	for h in mons.get_children():
		if h is Node3D and h.visible and _tiene_colision(h):
			if mejor == null or (h as Node3D).global_position.distance_to(yo) < mejor.global_position.distance_to(yo):
				mejor = h
	if mejor == null or mejor.global_position.distance_to(yo) > 400.0:
		_anotar("a pie", "monumento", null, "ninguno con colisión cerca")
		return
	var c := mejor.global_position
	for modo in ["a pie", "carro 60 km/h"]:
		var hecho := false
		for k in 24:
			var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 24.0)
			var lejos := c + d * 120.0
			lejos.y = ciudad.altura_escena(lejos) + 1.2
			var q := PhysicsRayQueryParameters3D.create(lejos, Vector3(c.x, lejos.y, c.z), 1)
			q.exclude = [jugador.get_rid()]
			var hit := _espacio().intersect_ray(q)
			if hit.is_empty() or not mejor.is_ancestor_of(hit.collider):
				continue
			var punto: Vector3 = hit.position
			var largo := 6.0 if modo == "a pie" else 18.0
			if not _acceso_dir(punto + d * 0.3, d, largo, 0.8 if modo == "a pie" else 2.4, PackedVector3Array()):
				continue
			if modo == "a pie":
				await _poner_jugador(_a_piso(punto + d * largo), -d)
				_accion("mover_adelante", true)
				_accion("correr", true)
				var peor := -INF
				var t := 0.0
				while t < 3.0:
					await get_tree().physics_frame
					t += get_physics_process_delta_time()
					peor = maxf(peor, (punto - jugador.global_position).dot(d))
				_accion("mover_adelante", false)
				_accion("correr", false)
				await _foto("%s_pie_monumento" % _lugar)
				_anotar(modo, "monumento " + mejor.name, peor > 0.6, "pasó %.2f m la orilla" % peor)
			else:
				var r: Dictionary = await _en_carro_contra(punto, d, largo, 60.0 / 3.6, func(cc: Carro) -> float:
					return (punto - (cc.global_transform * Vector3(0, 0, -cc.mitad.z))).dot(d) - 0.8)
				if r.has("error"):
					continue
				await _foto("%s_carro_monumento" % _lugar)
				_anotar(modo, "monumento " + mejor.name, r.peor > 0.0, "frente pasó %.2f m (después del margen)" % r.peor)
				await _bajar_del_carro()
			hecho = true
			break
		if not hecho:
			_anotar(modo, "monumento", null, "sin acceso libre a %s" % mejor.name)


func _tiene_colision(n: Node) -> bool:
	if n is CollisionObject3D:
		return true
	for h in n.get_children():
		if _tiene_colision(h):
			return true
	return false


# ---------------------------------------------------------------- carros

func _otro_carro(lejos_de: Vector3) -> Carro:
	var mejor: Carro = null
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c == jugador.carro or c == _mio or c.conductor != null or c.process_mode == Node.PROCESS_MODE_DISABLED or c.dos_ruedas:
			continue
		if mejor == null or c.global_position.distance_to(lejos_de) < mejor.global_position.distance_to(lejos_de):
			mejor = c
	return mejor


func _lugar_abierto(desde: Vector3, largo: float) -> Array:
	# punto P con una recta libre de `largo` m en la dirección d: [P, d]
	for k in 16:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0)
		if _acceso_dir(desde, d, largo, 3.0, PackedVector3Array()):
			return [desde, d]
	return []


func _probar_carros() -> void:
	await _bajar_del_carro()
	var yo := jugador.global_position
	var abierto := []
	# un lugar en la calle con 25 m libres
	for k: Vector2i in ciudad.cuadros_actuales():
		if not abierto.is_empty():
			break
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, mini(pts.size(), 200), 2):
			var g := nodo.to_global(pts[i])
			if g.distance_to(yo) > 120.0:
				continue
			abierto = _lugar_abierto(_a_piso(g) - Vector3.UP * 0.35, 25.0)
			if not abierto.is_empty():
				break
	if abierto.is_empty():
		_anotar("a pie", "carro estacionado", null, "sin lugar abierto")
		return
	var P: Vector3 = abierto[0]
	var d: Vector3 = abierto[1]
	await _subir()  # fija el carro de pruebas para no usarlo como "el otro"
	await _bajar_del_carro()
	await _poner_jugador(_a_piso(P + d * 7.0), -d)
	var otro := _otro_carro(P)
	if otro == null:
		_anotar("a pie", "carro estacionado", null, "sin carros")
		return
	# 1) a pie contra un carro parado (de lado)
	var lado := d.cross(Vector3.UP)
	var t_otro := Transform3D(Basis.looking_at(lado, Vector3.UP), P + Vector3.UP * 0.6)
	_lanzar(otro, t_otro.origin, lado, 0.0)
	otro.freno_mano = true
	await _seg(1.0)
	var xf := otro.global_transform
	var r: Dictionary = await _a_pie_contra(xf, Vector2(otro.mitad.x, otro.mitad.z), d, 7.0, otro)
	await _foto("%s_pie_carro" % _lugar)
	_anotar("a pie", "carro estacionado", r.atraveso, "dist. mín. al centro %.2f m" % r.dmin)
	# 2) en carro a 80 km/h contra el costado del parado. Antes, si el carro de
	# pruebas se había liberado (streaming), _subir() tomaba el más cercano: ¡el
	# parado! y la prueba chocaba al carro contra sí mismo («centros a 0.00 m»).
	_evitar = otro
	_lanzar(otro, t_otro.origin, lado, 0.0)
	await _seg(0.8)
	var centro := otro.global_position
	var dmin := [INF]
	var r2: Dictionary = await _en_carro_contra(centro, d, 24.0, 80.0 / 3.6, func(c: Carro) -> float:
		var dd := Vector2(c.global_position.x - otro.global_position.x, c.global_position.z - otro.global_position.z).length()
		dmin[0] = minf(dmin[0], dd)
		return 1.2 - dd)
	await _foto("%s_carro_carro" % _lugar)
	_evitar = null
	var llego: bool = not r2.has("error") and is_instance_valid(_mio) and _mio != otro and dmin[0] < otro.mitad.z + _mio.mitad.z + 0.5
	_anotar("carro 80 km/h", "carro estacionado", (float(r2.get("peor", 0.0)) > 0.0) if llego else null,
		"centros a %.2f m como mínimo (1.2 = se enciman)" % dmin[0])
	await _bajar_del_carro()
	# 3) carro sin conductor (física del tránsito) contra el jugador parado
	await _poner_jugador(_a_piso(P), d)
	var desde := P + d * 15.0
	desde.y = ciudad.altura_escena(desde) + 0.6
	_lanzar(otro, desde, -d, 40.0 / 3.6)
	otro.freno_mano = false
	var dentro := false
	var t := 0.0
	while t < 2.5:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var loc := otro.global_transform.affine_inverse() * jugador.global_position
		if absf(loc.x) < otro.mitad.x - 0.1 and absf(loc.z) < otro.mitad.z - 0.1:
			dentro = true
	await _foto("%s_transito_jugador" % _lugar)
	_anotar("carro 40 km/h sin conductor", "jugador parado", dentro, "jugador quedó en %s (local del carro)" % str(otro.global_transform.affine_inverse() * jugador.global_position))
	otro.linear_velocity = Vector3.ZERO
	# 4) contra un peatón parado
	if peatones and not peatones.personas.is_empty():
		await _poner_jugador(_a_piso(P - d * 8.0 + lado * 4.0), d)
		var p: Dictionary = peatones.personas[0]
		p.pos = _a_piso(P) - Vector3.UP * 0.35
		p.fin = p.pos
		p.inicio = p.pos
		p.erase("susto")
		p.erase("despues")
		p.caido = -1.0
		_lanzar(otro, desde, -d, 40.0 / 3.6)
		var tocado := false
		var dentro_p := 0
		t = 0.0
		while t < 2.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if not is_instance_valid(otro) or not peatones.personas.has(p):
				break
			if p.get("caido", -1.0) >= 0.0:
				tocado = true
			var loc := otro.global_transform.affine_inverse() * (p.pos as Vector3)
			if absf(loc.x) < otro.mitad.x - 0.1 and absf(loc.z) < otro.mitad.z - 0.1 and not tocado:
				dentro_p += 1
		_anotar("carro 40 km/h sin conductor", "peatón parado", dentro_p > 2,
			"lo tumbó: %s; cuadros con el peatón de pie dentro del carro: %d" % [tocado, dentro_p])
		otro.linear_velocity = Vector3.ZERO


# ---------------------------------------------------------------- peatones

func _probar_peatones() -> void:
	if peatones == null:
		_anotar("peatones", "edificios", null, "sin peatones")
		return
	await _bajar_del_carro()
	# a) rutas (tramos de banqueta) que pasan por adentro de un edificio
	var tramos := 0
	var tramos_dentro := 0
	var tramos_dentro_usados := 0
	for k in peatones.rutas:
		for tramo in peatones.rutas[k]:
			var a: Vector3 = tramo[0]
			var b: Vector3 = tramo[1]
			if a.distance_to(jugador.global_position) > 200.0:
				continue
			tramos += 1
			var n := maxi(2, int(a.distance_to(b)))
			var hay := false
			for i in n + 1:
				if _dentro(a.lerp(b, float(i) / n)) > 0.3:
					hay = true
					break
			if hay:
				tramos_dentro += 1
				if peatones._tramo_libre(a, b):
					tramos_dentro_usados += 1
	_anotar("peatones", "rutas dentro de edificios", tramos_dentro_usados > 0,
		"%d de %d tramos de banqueta pasan > 30 cm adentro de un edificio; %d de esos se usan (el rayo no ve pared)" % [tramos_dentro, tramos, tramos_dentro_usados])
	# b) caminando 12 s
	var vistos := {}
	var muestras := 0
	var t := 0.0
	while t < 12.0:
		await _seg(0.25)
		t += 0.25
		for p in peatones.personas:
			muestras += 1
			if _dentro(p.pos) > 0.3:
				if not p.has("_prueba_id"):
					p["_prueba_id"] = randi()
				vistos[p["_prueba_id"]] = true
	await _foto("%s_peatones" % _lugar)
	_anotar("peatones", "caminando 12 s", vistos.size() > 0, "%d peatones vistos > 30 cm dentro de un edificio (%d muestras)" % [vistos.size(), muestras])
	# c) y d): peatones puestos junto a paredes reales (a < 40 m del jugador)
	var muros: Array = []
	for cat in ["osm", "ml", "relleno"]:
		for w in _paredes(cat, 4.0).slice(0, 15):
			if (w[2] as float) < 40.0:
				var m: Vector3 = w[0]
				m.y = ciudad.altura_escena(m)
				if _acceso_dir(m + (w[1] as Vector3) * 0.3, w[1], 2.0, 0.6, PackedVector3Array()):
					muros.append(w)
	muros.sort_custom(func(x: Array, y: Array) -> bool: return x[2] < y[2])
	# c) tumbados a 12 m/s hacia la pared desde 1 m
	var caidas: Array = []
	for w in muros.slice(0, 4):
		var p := _peaton_libre(caidas)
		if p.is_empty():
			break
		_poner_peaton(p, (w[0] as Vector3) + (w[1] as Vector3) * 1.0, w[1])
		peatones._caer(p, -(w[1] as Vector3) * 12.0)
		caidas.append(p)
	await _seg(4.5)
	var adentro := 0
	for p in caidas:
		if _dentro(p.pos) > 0.3:
			adentro += 1
	await _foto("%s_peatones_tumbados" % _lugar)
	_anotar("peatones", "tumbados hacia una pared", (adentro > 0) if not caidas.is_empty() else null,
		"%d tumbados a 12 m/s hacia la pared desde 1 m; %d quedaron adentro del edificio" % [caidas.size(), adentro])
	# d) empujados despacio por un carro (parado, encimado) contra la pared
	var otro := _otro_carro(jugador.global_position)
	var empujados: Array = []
	var metidos := 0
	if otro:
		otro.freeze = true
		for w in muros.slice(4, 8):
			var p := _peaton_libre(caidas + empujados)
			if p.is_empty():
				break
			var n: Vector3 = w[1]
			var pos := (w[0] as Vector3) + n * 0.4
			_poner_peaton(p, pos, n)
			var hacia := -n
			# el carro encimado 0.6 m sobre él: lo saca por el lado de la pared ~1 m
			var centro: Vector3 = p.pos - hacia * (otro.mitad.x - 0.6)
			centro.y = ciudad.altura_escena(centro) + 0.6
			var xf := Transform3D(Basis.looking_at(hacia.cross(Vector3.UP), Vector3.UP), centro)
			PhysicsServer3D.body_set_state(otro.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
			otro.global_transform = xf
			empujados.append(p)
			await _seg(0.8)
			if _dentro(p.pos) > 0.2:
				metidos += 1
			otro.global_position += Vector3.UP * 40.0
			await _fisicos(2)
		otro.global_position -= Vector3.UP * 40.0
		otro.freeze = false
	_anotar("peatones", "empujados por carro lento contra pared", (metidos > 0) if not empujados.is_empty() else null,
		"%d empujados desde 0.4 m de la pared; %d terminaron adentro del edificio" % [empujados.size(), metidos])


func _peaton_libre(usados: Array) -> Dictionary:
	for p in peatones.personas:
		if p.get("caido", -1.0) < 0.0 and not p.has("control") and not p.has("efimero") and not usados.has(p):
			return p
	return {}


## Pone al peatón `p` en `pos` caminando a lo largo de la pared de normal `n`.
func _poner_peaton(p: Dictionary, pos: Vector3, n: Vector3) -> void:
	pos.y = ciudad.altura_escena(pos) + peatones.ALTO_BANQUETA
	p.pos = pos
	p.inicio = pos
	p.fin = pos + n.cross(Vector3.UP) * 5.0
	p.erase("despues")
	p.erase("susto")
	p.erase("esquiva")
	p.caido = -1.0


## Pared más cercana a p (a menos de `max_d`): [punto, dirección hacia la pared, distancia].
func _pared_cerca(p: Vector3, max_d: float) -> Array:
	var q := Vector2(p.x, p.z)
	var mejor: Array = []
	var md := max_d
	for par in _polis:
		var caja: Rect2 = par[1]
		if not caja.grow(max_d).has_point(q):
			continue
		var pol: PackedVector2Array = par[0]
		if Geometry2D.is_point_in_polygon(q, pol):
			return []
		for i in pol.size():
			var c := Geometry2D.get_closest_point_to_segment(q, pol[i], pol[(i + 1) % pol.size()])
			var dd := q.distance_to(c)
			if dd < md and dd > 0.05:
				md = dd
				var dir := (c - q).normalized()
				mejor = [Vector3(c.x, p.y, c.y), Vector3(dir.x, 0, dir.y), dd]
	return mejor


# ---------------------------------------------------------------- medición

## Cuerpos y formas de colisión estáticos en la ciudad (y los cercanos nuevos).
func _contar_formas() -> Dictionary:
	var r := {"cuerpos": 0, "formas": 0, "caras_concavas": 0}
	for raiz in [ciudad, mundo.get_node_or_null("Monumentos")]:
		if raiz:
			_contar(raiz, r)
	var cerc := mundo.get_node_or_null("ColisionesCercanas")
	if cerc and cerc.has_method("estadisticas"):
		var e: Dictionary = cerc.estadisticas()
		r["cercanos"] = e.get("cuerpos", 0)
		r["cuerpos"] += int(e.get("cuerpos", 0))
		r["formas"] += int(e.get("cuerpos", 0))
	return r


func _contar(n: Node, r: Dictionary) -> void:
	if n is CollisionObject3D:
		r["cuerpos"] += 1
	if n is CollisionShape3D:
		r["formas"] += 1
		var s := (n as CollisionShape3D).shape
		if s is ConcavePolygonShape3D:
			r["caras_concavas"] += (s as ConcavePolygonShape3D).get_faces().size() / 3
	for h in n.get_children():
		_contar(h, r)


func _medir(modo: String, segundos: float) -> void:
	var suma := 0.0
	var maximo := 0.0
	var n := 0
	var pares := 0
	var activos := 0
	var t := 0.0
	var cerc := mundo.get_node_or_null("ColisionesCercanas")
	var cerc_us := 0.0
	while t < segundos:
		await get_tree().process_frame
		t += get_process_delta_time()
		var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		suma += ms
		maximo = maxf(maximo, ms)
		n += 1
		pares = maxi(pares, PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS))
		activos = maxi(activos, PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS))
		if cerc and "costo_us" in cerc:
			cerc_us = maxf(cerc_us, cerc.costo_us)
	var f := _contar_formas()
	var fila := {"lugar": _lugar, "modo": modo, "fisica_ms_prom": suma / maxi(n, 1), "fisica_ms_max": maximo,
		"pares_max": pares, "activos_max": activos, "fps": Engine.get_frames_per_second(),
		"cuerpos_estaticos": f["cuerpos"], "formas": f["formas"], "caras_concavas": f["caras_concavas"],
		"cercanos": f.get("cercanos", 0), "cercanos_us_max": cerc_us}
	mediciones.append(fila)
	print("colisiones: medición %s" % str(fila))


func _medir_manejando() -> void:
	await _bajar_del_carro()
	var c := await _subir()
	if c == null:
		return
	# recta larga libre
	var yo := jugador.global_position
	var mejor: Array = []
	for k: Vector2i in ciudad.cuadros_actuales():
		if not mejor.is_empty():
			break
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, mini(pts.size(), 300), 2):
			var g := nodo.to_global(pts[i])
			if g.distance_to(yo) > 150.0:
				continue
			for kk in 8:
				var d := Vector3.FORWARD.rotated(Vector3.UP, kk * TAU / 8.0)
				var s := _a_piso(g) + Vector3.UP * 0.4 + d * 3.0
				var lado := d.cross(Vector3.UP)
				if _rayo_libre(s + lado * 1.5, s + lado * 1.5 + d * 120.0) and _rayo_libre(s - lado * 1.5, s - lado * 1.5 + d * 120.0):
					mejor = [s, d]
					break
			if not mejor.is_empty():
				break
	if mejor.is_empty():
		print("colisiones: sin recta libre para medir manejando")
		return
	_lanzar(c, mejor[0] + Vector3.UP * 0.3, mejor[1], 25.0)
	_accion("mover_adelante", true)
	await _medir("manejando ~90 km/h", 4.0)
	_accion("mover_adelante", false)
	await _foto("%s_manejando" % _lugar)
	c.linear_velocity = Vector3.ZERO
	await _bajar_del_carro()


# ---------------------------------------------------------------- principal

func _correr() -> void:
	await _seg(2.0)
	print("colisiones: motor de física = %s" % ProjectSettings.get_setting("physics/3d/physics_engine"))
	for nombre in lugares:
		if not LUGARES.has(nombre):
			continue
		await _ir_a(nombre)
		if _toca("medir"):
			await _medir("a pie", 3.0)
		await _foto("%s_inicio" % nombre)
		var otros := _todos_props(jugador.global_position, 150.0)
		if _toca("mobiliario"):
			await _probar_mobiliario()
		if _toca("edificios"):
			await _probar_edificios(otros)
		if _toca("monumento"):
			await _probar_monumento()
		if _toca("carros"):
			await _probar_carros()
		if _toca("peatones"):
			await _probar_peatones()
		if _toca("medir"):
			await _ir_a(nombre)
			await _medir_manejando()
	_guardar()
	get_tree().quit()


func _guardar() -> void:
	var txt := "Prueba de colisiones (%s)\n\n" % Time.get_datetime_string_from_system()
	var atraviesa := 0
	var chocan := 0
	var sin := 0
	for r in resultados:
		var estado := "SIN PRUEBA" if r.atraveso == null else ("ATRAVESÓ" if r.atraveso else "choca")
		if r.atraveso == null:
			sin += 1
		elif r.atraveso:
			atraviesa += 1
		else:
			chocan += 1
		txt += "[%s] %-28s %-32s %-10s %s\n" % [r.lugar, r.modo, r.tipo, estado, r.detalle]
	txt += "\nTotal: %d chocan, %d atraviesan, %d sin prueba\n\nFísica:\n" % [chocan, atraviesa, sin]
	for m in mediciones:
		txt += "%s\n" % str(m)
	var f := FileAccess.open(carpeta + "/resultados.txt", FileAccess.WRITE)
	f.store_string(txt)
	f.close()
	var j := FileAccess.open(carpeta + "/resultados.json", FileAccess.WRITE)
	j.store_string(JSON.stringify({"resultados": resultados, "fisica": mediciones}, "\t"))
	j.close()
	print("colisiones: %d chocan, %d atraviesan, %d sin prueba → %s/resultados.txt" % [chocan, atraviesa, sin, carpeta])


func _quien(pos: Vector3, pared: Vector3, n: Vector3) -> void:
	print("  depurar: jugador %s real %s; pared %s n %s" % [pos, ciudad.a_real(pos), pared, n])
	var q := Vector2(pos.x, pos.z)
	for par in _polis:
		var pol: PackedVector2Array = par[0]
		if Geometry2D.is_point_in_polygon(q, pol):
			var e: Dictionary = par[3]
			print("  depurar: dentro de %s cat=%s h=%s lote=%s oc=%s ml=%s p=%s" % [e.get("id"), par[2], e.get("h"), e.get("lote"), e.get("oc"), e.get("ml"), e.get("p")])
