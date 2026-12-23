extends Node
## Prueba de física de objetos (reporte del 2026-12-20):
##   --fisica-objetos-prueba=/carpeta [--solo=monumentos,carros,relleno,barrido] [--sin-fotos]
## - monumentos: en cada monumento cargado compara el piso DIBUJADO (malla del
##   monumento + desnivel del shader) con el piso FÍSICO (rayo). En la Rotonda: jugador parado en la esquina sureste
##   (Hidalgo y Liceo: ahí se hundía) y caminando contra la reja del jardín.
## - carros: carro a 80 km/h contra el costado de OTRO carro parado.
## - relleno: paredes de edificios de relleno: ¿el rayo las ve? y carro a 60 y
##   150 km/h contra las que sí (Centro y colonia).
## - barrido: muebles de MultiMesh a la altura del jugador (bancas, botes,
##   árboles, postes, detalles de casas…) con y sin colisión, por tipo.
## Escribe resultados.txt y termina con «PRUEBA FIN» + quit.

const LUGARES := {
	"centro": Vector2(44.91, -1.29),
	"rotonda": Vector2(26.0, -70.5),
	"morelos": Vector2(651.8, -360.0),
	"revolucion": Vector2(-917.6, 264.2),
	"colonia": Vector2(3125.0, -1625.0),
}
const ROTONDA := "rotonda"

var carpeta := "/tmp/fisica_objetos"
var fotos := true
var solo := PackedStringArray()
var mundo: Node
var ciudad: Ciudad
var jugador: Jugador
var monumentos: Monumentos
var _pivote: Node3D
var lineas: PackedStringArray = []
var _movidas := 0
var _mio: Carro = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fisica-objetos-prueba="):
			carpeta = a.trim_prefix("--fisica-objetos-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a == "--sin-fotos":
			fotos = false
	DirAccess.make_dir_recursive_absolute(carpeta)
	mundo = get_parent()
	ciudad = mundo.get_node("Ciudad")
	jugador = mundo.get_node("Jugador")
	monumentos = mundo.get_node_or_null("Monumentos") as Monumentos
	_pivote = jugador.get_node("PivoteCamara")
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _movidas += 1)
	_correr.call_deferred()


func _toca(parte: String) -> bool:
	return solo.is_empty() or solo.has(parte)


func _anotar(txt: String) -> void:
	print("fisica-objetos: " + txt)
	lineas.append(txt)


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
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [carpeta, nombre])


func _espacio() -> PhysicsDirectSpaceState3D:
	return mundo.get_world_3d().direct_space_state


func _rayo(a: Vector3, b: Vector3, mascara: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mascara)
	var ex: Array[RID] = [jugador.get_rid()]
	if jugador.carro:
		ex.append(jugador.carro.get_rid())
	q.exclude = ex
	return _espacio().intersect_ray(q)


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
	jugador.global_position = p
	jugador.velocity = Vector3.ZERO
	_pivote.rotation.y = atan2(-mirar.x, -mirar.z)
	await _fisicos(6)
	jugador.velocity = Vector3.ZERO


func _a_piso(p: Vector3) -> Vector3:
	return Vector3(p.x, ciudad.altura_escena(p) + 0.35, p.z)


func _ir_a(nombre: String) -> void:
	await _bajar_del_carro()
	var real: Vector2 = LUGARES[nombre]
	var p := ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	p.y = ciudad.altura_escena(p) + 1.5
	jugador.global_position = p
	jugador.velocity = Vector3.ZERO
	ciudad.cargar_ya(p)
	await _esperar_carga()
	if monumentos:
		monumentos.cargar_ya()
	await _esperar_carga()
	p = ciudad.a_escena(Vector3(real.x, 0.0, real.y))
	await _poner_jugador(_a_piso(p) + Vector3.UP * 0.2, Vector3.FORWARD)
	# monumentos asentados y su desnivel puesto
	var limite := Time.get_ticks_msec() + 20000
	while monumentos and Time.get_ticks_msec() < limite:
		if monumentos.asentados() and monumentos._pendientes.is_empty() and monumentos._sin_desnivel.is_empty() and _monumento_cerca():
			break
		await _seg(0.3)
	await _seg(2.0)


# ---------------------------------------------------------------- monumentos

## ¿Ya está cargado (escena completa) todo monumento a < 300 m?
func _monumento_cerca() -> bool:
	var yo := ciudad.a_real(jugador.global_position)
	for m: Dictionary in monumentos._mons:
		if monumentos._distancia(yo, m) < 300.0 and not monumentos._cargados.has(m["id"]):
			return false
	return true

## Piso dibujado vs. piso físico (rayo) en una rejilla sobre cada monumento.
func _probar_monumentos() -> void:
	if monumentos == null:
		_anotar("monumentos: no hay nodo Monumentos")
		return
	var yo := jugador.global_position
	var ids: Array = monumentos._cargados.keys()
	ids.sort()
	for id: String in ids:
		var nodo: Node3D = monumentos._cargados[id]
		if nodo.global_position.distance_to(yo) > 450.0:
			continue
		var det := nodo.get_node_or_null("Detalle") as MeshInstance3D
		if det == null or det.mesh == null:
			continue
		var tm := det.mesh.generate_triangle_mesh()
		var caja := det.mesh.get_aabb()
		var g := det.global_transform
		var mascara := jugador.collision_mask
		var n := 0
		var hundido := 0     # piso físico > 0.2 m abajo del dibujado (el jugador se ve hundido)
		var enterrado := 0   # piso físico > 0.2 m arriba del dibujado (el dibujo queda tapado)
		var sin_piso := 0
		var peor_h := 0.0
		var peor_h_en := Vector3.ZERO
		var peor_e := 0.0
		var paso := clampf(maxf(caja.size.x, caja.size.z) / 45.0, 1.5, 4.0)
		var x := caja.position.x + paso * 0.5
		while x < caja.end.x:
			var z := caja.position.z + paso * 0.5
			while z < caja.end.z:
				var hit: Dictionary = tm.intersect_ray(Vector3(x, 2.5, z), Vector3.DOWN)
				if not hit.is_empty() and (hit.position as Vector3).y > -2.0 and (hit.position as Vector3).y < 0.6 \
						and (hit.normal as Vector3).y > 0.9:
					var p_vis: Vector3 = g * (hit.position as Vector3)
					p_vis.y += DesnivelMonumento.desplazamiento(nodo, g * (hit.position as Vector3), ciudad)
					var r := _rayo(p_vis + Vector3.UP * 1.6, p_vis + Vector3.DOWN * 3.0, mascara)
					n += 1
					if r.is_empty():
						sin_piso += 1
					else:
						var d: float = (r.position as Vector3).y - p_vis.y
						if d < -0.2:
							hundido += 1
							if -d > peor_h:
								peor_h = -d
								peor_h_en = ciudad.a_real(p_vis)
						elif d > 0.2:
							enterrado += 1
							peor_e = maxf(peor_e, d)
				z += paso
			x += paso
		var aj := "con desnivel" if nodo.has_meta("desnivel_base") else "SIN desnivel"
		_anotar("monumento %s (%s): %d puntos de piso; hundido > 0.2 m: %d (peor %.2f m en real %s); enterrado > 0.2 m: %d (peor %.2f m); sin piso físico: %d" % [
			id, aj, n, hundido, peor_h, str(peor_h_en.snapped(Vector3.ONE * 0.1)), enterrado, peor_e, sin_piso])


## Jugador en la esquina sureste de la Rotonda y contra la reja del jardín.
func _probar_rotonda() -> void:
	if monumentos == null or not monumentos._cargados.has(ROTONDA):
		_anotar("rotonda: no está cargada")
		return
	var nodo: Node3D = monumentos._cargados[ROTONDA]
	var det := nodo.get_node("Detalle") as MeshInstance3D
	var tm := det.mesh.generate_triangle_mesh()
	# 1) parado en el andador perimetral de la esquina sureste (local +36, +30)
	for esquina: Vector2 in [Vector2(36.0, 30.0), Vector2(-33.5, -29.0)]:
		var loc := Vector3(esquina.x, 0.0, esquina.y)
		var p := nodo.global_transform * loc
		p.y = ciudad.altura_escena(p) + 1.0
		await _poner_jugador(p, (nodo.global_position - p).normalized())
		await _seg(1.5)
		var hit: Dictionary = tm.intersect_ray(Vector3(loc.x, 2.0, loc.z), Vector3.DOWN)
		var vis := INF
		if not hit.is_empty():
			var pv: Vector3 = det.global_transform * (hit.position as Vector3)
			vis = pv.y + DesnivelMonumento.desplazamiento(nodo, pv, ciudad)
		var piso_fis := _rayo(Vector3(p.x, maxf(vis, p.y) + 2.0, p.z), Vector3(p.x, p.y - 4.0, p.z), jugador.collision_mask)
		var fis: float = (piso_fis.position as Vector3).y if not piso_fis.is_empty() else NAN
		_anotar("rotonda esquina %s: piso dibujado %.2f, piso físico %.2f → el jugador se ve hundido %.2f m" % [
			esquina, vis, fis, vis - fis])
		await _foto("rotonda_esquina_%d_%d" % [int(esquina.x), int(esquina.y)])
	# 2) caminar desde el andador perimetral hacia el jardín: la reja va 0.15 m
	# adentro de la orilla del jardín (z = 28.35 al sur, x = 34.35 al oriente)
	var inv := nodo.global_transform.affine_inverse()
	var intentos := [[Vector3(9.0, 0, 31.0), Vector3.FORWARD, 28.35], [Vector3(15.0, 0, 31.0), Vector3.FORWARD, 28.35],
		[Vector3(27.0, 0, 31.0), Vector3.FORWARD, 28.35], [Vector3(37.0, 0, 12.0), Vector3.LEFT, 34.35],
		[Vector3(37.0, 0, 20.0), Vector3.LEFT, 34.35]]
	var n := 0
	for it: Array in intentos:
		var ini: Vector3 = nodo.global_transform * (it[0] as Vector3)
		ini.y = ciudad.altura_escena(ini) + 1.2
		var dir: Vector3 = (nodo.global_transform.basis * (it[1] as Vector3)).normalized()
		await _poner_jugador(ini, dir)
		await _seg(0.4)
		_accion("mover_adelante", true)
		var t := 0.0
		var paso := -INF
		while t < 2.5:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			var l := inv * jugador.global_position
			var avance: float = (float(it[2]) - l.z) if (it[1] as Vector3).z != 0.0 else (float(it[2]) - l.x)
			paso = maxf(paso, avance)
		_accion("mover_adelante", false)
		await _foto("rotonda_reja_%d" % n)
		n += 1
		_anotar("rotonda reja desde local %s: el jugador pasó %.2f m la línea de la reja → %s" % [
			it[0], paso, "la cruzó" if paso > 0.4 else "lo detuvo"])


# ---------------------------------------------------------------- carros

func _subir(evitar: Carro = null) -> Carro:
	if jugador.carro:
		return jugador.carro
	if is_instance_valid(_mio) and _mio != evitar and _mio.conductor == null:
		_mio.subir(jugador)
		await _fisicos(2)
		return _mio
	var mejor: Carro = null
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c == evitar or c.conductor != null or c.process_mode == Node.PROCESS_MODE_DISABLED or c.dos_ruedas:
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


func _libre(a: Vector3, b: Vector3, ancho: float) -> bool:
	var d := (b - a).normalized()
	var lado := d.cross(Vector3.UP)
	for off: float in [-ancho * 0.5, 0.0, ancho * 0.5]:
		for alto: float in [0.6, 1.3]:
			var p := a + lado * off
			var q := b + lado * off
			p.y = ciudad.altura_escena(p) + alto
			q.y = ciudad.altura_escena(q) + alto
			if not _rayo(p, q, 0xFFFFFFFF).is_empty():
				return false
	return absf(ciudad.altura_escena(a) - ciudad.altura_escena(b)) < 0.8


func _probar_carros() -> void:
	await _bajar_del_carro()
	var yo := jugador.global_position
	# lugar: punto de calle con 30 m libres en alguna dirección (y 6 m a los lados)
	var P := Vector3.INF
	var d := Vector3.ZERO
	for k: Vector2i in ciudad.cuadros_actuales():
		var nodo: Node3D = ciudad.cuadros_actuales()[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, mini(pts.size(), 400), 3):
			var g := nodo.to_global(pts[i])
			if g.distance_to(yo) > 150.0:
				continue
			for j in 16:
				var dd := Vector3.FORWARD.rotated(Vector3.UP, j * TAU / 16.0)
				if _libre(g, g + dd * 30.0, 6.0):
					P = g
					d = dd
					break
			if P != Vector3.INF:
				break
		if P != Vector3.INF:
			break
	if P == Vector3.INF:
		_anotar("carros: sin lugar abierto")
		return
	var mio := await _subir()
	await _bajar_del_carro()
	var otro: Carro = null
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c == mio or c.conductor != null or c.process_mode == Node.PROCESS_MODE_DISABLED or c.dos_ruedas:
			continue
		if otro == null or c.global_position.distance_to(P) < otro.global_position.distance_to(P):
			otro = c
	if otro == null or mio == null:
		_anotar("carros: faltan carros")
		return
	var lado := d.cross(Vector3.UP)
	var blanco := P + d * 4.0
	blanco.y = ciudad.altura_escena(blanco) + 0.6
	for v_kmh: float in [80.0, 150.0]:
		_lanzar(otro, blanco, lado, 0.0)
		otro.freno_mano = true
		await _seg(1.0)
		var c := await _subir(otro)
		if c == null or c == otro:
			_anotar("carros: no pude subir a un carro distinto del parado")
			return
		var inicio := blanco + d * 26.0
		inicio.y = ciudad.altura_escena(inicio) + 0.6
		_lanzar(c, inicio, -d, v_kmh / 3.6)
		_accion("mover_adelante", true)
		var dmin := INF
		var cruzo := -INF
		var t := 0.0
		while t < 26.0 / (v_kmh / 3.6) + 1.2:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if not is_instance_valid(otro) or not is_instance_valid(c):
				break
			var rel := c.global_position - otro.global_position
			dmin = minf(dmin, Vector2(rel.x, rel.z).length())
			# cuánto pasó el frente de mi carro del centro del parado (> 0 = lo atravesó)
			var frente := c.global_transform * Vector3(0, 0, -c.mitad.z)
			cruzo = maxf(cruzo, (otro.global_position - frente).dot(d))
		_accion("mover_adelante", false)
		await _foto("carro_%d_vs_parado" % int(v_kmh))
		var sep := otro.mitad.x + c.mitad.z
		var veredicto := "ATRAVESÓ" if cruzo > 0.3 else ("choca" if dmin < sep + 1.0 else "SIN PRUEBA (no llegó)")
		_anotar("carro %d km/h vs carro parado (%s ≠ %s): centros a %.2f m como mínimo (se tocan a ~%.2f); el frente pasó %.2f m el centro del parado → %s" % [
			int(v_kmh), c.name, otro.name, dmin, sep, cruzo, veredicto])
		c.linear_velocity = Vector3.ZERO
		await _bajar_del_carro()


# ---------------------------------------------------------------- relleno

func _paredes_relleno() -> Array:
	var lista: Array = []
	var yo := ciudad.a_real(jugador.global_position)
	var tam := ciudad.tamano_cuadro()
	var c := Vector2i(floori(yo.x / tam), floori(yo.z / tam))
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var k := c + Vector2i(di, dj)
			var ruta := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y])
			if ruta.is_empty() or not FileAccess.file_exists(ruta):
				continue
			var dat: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
			if not dat is Dictionary:
				continue
			for e: Dictionary in dat.get("edificios", []):
				if not e.get("gen", false) or float(e.get("h", 0.0)) < 2.5 or ExclusionMonumentos.excluido_edificio(e):
					continue
				var pol := PackedVector2Array()
				for q in e["p"]:
					pol.append(Vector2(float(q[0]), float(q[1])))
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
					if a.distance_to(b) < 6.0:
						continue
					var dir := (b - a).normalized()
					var nn := Vector2(dir.y, -dir.x) if area > 0.0 else Vector2(-dir.y, dir.x)
					var m := (a + b) * 0.5
					if Geometry2D.is_point_in_polygon(m + nn * 0.5, pol):
						nn = -nn
					lista.append({"m": m, "n": nn, "k": k, "dist": m.distance_to(Vector2(yo.x, yo.z)), "pol": pol})
	lista.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.dist < y.dist)
	return lista


func _probar_relleno(lugar: String) -> void:
	await _bajar_del_carro()
	var paredes := _paredes_relleno()
	var vistas := 0
	var ciegas := 0
	var ciegas_cargadas := 0
	var ej: Array = []
	var buenas: Array = []
	for w: Dictionary in paredes.slice(0, 120):
		var m: Vector2 = w.m
		var nn: Vector2 = w.n
		var fuera := ciudad.a_escena(Vector3(m.x + nn.x * 1.5, 0.0, m.y + nn.y * 1.5))
		var dentro := ciudad.a_escena(Vector3(m.x - nn.x * 1.0, 0.0, m.y - nn.y * 1.0))
		var y := ciudad.altura_escena(fuera) + 1.0
		fuera.y = y
		dentro.y = y
		var r := _rayo(fuera, dentro, 1)
		if r.is_empty():
			# ¿algo más enfrente (otro edificio pegado)? entonces no cuenta
			ciegas += 1
			var cargado := ciudad.cuadros_actuales().has(w.k)
			if cargado:
				ciegas_cargadas += 1
				if ej.size() < 5:
					ej.append("%s cuadro %s" % [str(m.snapped(Vector2.ONE * 0.1)), str(w.k)])
		else:
			vistas += 1
			buenas.append(w)
	_anotar("relleno [%s]: %d paredes de relleno; el rayo ve %d; NO ve %d (%d con su cuadro cargado: %s)" % [
		lugar, mini(paredes.size(), 120), vistas, ciegas, ciegas_cargadas, str(ej)])
	# carro a 60 y 150 km/h contra paredes que el rayo sí ve
	for v_kmh: float in [60.0, 150.0]:
		# el carro sale ya a esa velocidad (_lanzar): basta un tramo corto libre
		var largo := 10.0 if v_kmh < 100.0 else 14.0
		var hecho := false
		for w: Dictionary in buenas:
			var m: Vector2 = w.m
			var nn: Vector2 = w.n
			var p := ciudad.a_escena(Vector3(m.x, 0.0, m.y))
			var d := Vector3(nn.x, 0.0, nn.y)
			if not _libre(p + d * 0.6, p + d * largo, 2.4):
				continue
			var c := await _subir()
			if c == null:
				break
			var mov := _movidas
			var inicio := p + d * largo
			inicio.y = ciudad.altura_escena(inicio) + 0.6
			_lanzar(c, inicio, -d, v_kmh / 3.6)
			_accion("mover_adelante", true)
			var peor := -INF
			var t := 0.0
			var pol: PackedVector2Array = w.pol
			while t < largo / (v_kmh / 3.6) + 1.2:
				await get_tree().physics_frame
				t += get_physics_process_delta_time()
				if not is_instance_valid(c):
					break
				var f := ciudad.a_real(c.global_transform * Vector3(0, 0.5, -(c.mitad.z - 0.2)))
				# cuánto pasó el frente la línea de la pared (> 0 = adentro)
				peor = maxf(peor, (Vector2(m.x, m.y) - Vector2(f.x, f.z)).dot(nn))
			_accion("mover_adelante", false)
			var vfin := c.linear_velocity.length() * 3.6
			c.linear_velocity = Vector3.ZERO
			await _foto("%s_relleno_%d" % [lugar, int(v_kmh)])
			if mov != _movidas:
				_anotar("relleno [%s] carro %d km/h: se recentró el origen a media prueba (no cuenta)" % [lugar, int(v_kmh)])
			else:
				_anotar("relleno [%s] carro %d km/h contra pared en real %s: el frente pasó %.2f m la pared; vel. al final %.0f km/h → %s" % [
					lugar, int(v_kmh), str(m.snapped(Vector2.ONE * 0.1)), peor, vfin, "ATRAVESÓ" if peor > 0.5 else "choca"])
			await _bajar_del_carro()
			hecho = true
			break
		if not hecho:
			_anotar("relleno [%s] carro %d km/h: sin pared con %d m libres" % [lugar, int(v_kmh), int(largo)])


# ---------------------------------------------------------------- barrido

## Muebles de MultiMesh a la altura del jugador: ¿tienen colisión?
func _barrido(lugar: String) -> void:
	var yo := jugador.global_position
	var tipos := {}  # nombre -> [total, con colisión, ejemplo sin]
	var mascara := jugador.collision_mask | (1 << (ColisionesCercanas.capa_mobiliario() - 1))
	var forma := SphereShape3D.new()
	forma.radius = 0.3  # más ancho que un tronco: las formas cóncavas son huecas (una esfera adentro no toca nada)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = forma
	q.collision_mask = mascara
	q.exclude = [jugador.get_rid()]
	var pila: Array[Node] = [mundo]
	while not pila.is_empty():
		var n: Node = pila.pop_back()
		for h in n.get_children():
			pila.append(h)
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null or not mmi.is_visible_in_tree():
			continue
		if mmi.get_parent().name == "Peatones":
			continue  # piezas de los peatones (no son muebles)
		var mm := mmi.multimesh
		var ab := mm.mesh.get_aabb()
		var nombre := "%s/%s" % [mmi.get_parent().name, mmi.name]
		if mmi.get_parent().get_parent() == ciudad or str(mmi.get_parent().name).begins_with("c_"):
			nombre = "cuadro/%s" % mmi.name
		var g := mmi.global_transform
		var cuenta := 0
		for i in mm.instance_count:
			if cuenta > 300:
				break
			var xf: Transform3D = g * mm.get_instance_transform(i)
			if xf.basis.get_scale().length() < 0.01:
				continue
			var caja := xf * ab
			var c := caja.get_center()
			if Vector2(c.x - yo.x, c.z - yo.z).length() > 45.0:
				continue
			var piso := ciudad.altura_escena(c)
			# a la altura del jugador: empieza cerca del piso y sube más de 40 cm
			if caja.position.y > piso + 1.0 or caja.end.y < piso + 0.4 or caja.size.x * caja.size.z > 60.0:
				continue
			cuenta += 1
			var hay := false
			for alto: float in [0.35, 0.9, 1.5]:
				var y := piso + alto
				if y < caja.position.y or y > caja.end.y:
					continue
				for off: Vector3 in [Vector3(xf.origin.x - c.x, 0, xf.origin.z - c.z), Vector3.ZERO, Vector3(caja.size.x * 0.25, 0, 0), Vector3(0, 0, caja.size.z * 0.25),
						Vector3(-caja.size.x * 0.25, 0, 0), Vector3(0, 0, -caja.size.z * 0.25)]:
					# (el primero: el origen de la instancia, donde va el tronco de un árbol)
					q.transform = Transform3D(Basis.IDENTITY, Vector3(c.x, y, c.z) + off)
					if not _espacio().intersect_shape(q, 1).is_empty():
						hay = true
						break
				if hay:
					break
			if not tipos.has(nombre):
				tipos[nombre] = [0, 0, null, Vector3(caja.size)]
			tipos[nombre][0] += 1
			if hay:
				tipos[nombre][1] += 1
			elif tipos[nombre][2] == null:
				tipos[nombre][2] = ciudad.a_real(c).snapped(Vector3.ONE * 0.1)
	_troncos_invisibles(lugar)
	var nombres: Array = tipos.keys()
	nombres.sort()
	for nom: String in nombres:
		var t: Array = tipos[nom]
		_anotar("barrido [%s] %s: %d a la altura del jugador, %d con colisión, %d SIN%s (caja %s)" % [
			lugar, nom, t[0], t[1], t[0] - t[1], (" (p. ej. real %s)" % str(t[2])) if t[2] != null else "", str((t[3] as Vector3).snapped(Vector3.ONE * 0.1))])


## Cuerpos de árbol de ColisionesCercanas sin árbol dibujado encima (troncos invisibles).
func _troncos_invisibles(lugar: String) -> void:
	var cc := mundo.get_node_or_null("ColisionesCercanas")
	if cc == null:
		return
	var visibles := PackedVector3Array()
	var pila: Array[Node] = [mundo]
	while not pila.is_empty():
		var n: Node = pila.pop_back()
		for h in n.get_children():
			pila.append(h)
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or not mmi.is_visible_in_tree():
			continue
		if not (mmi.name == "Mob_arbol" or mmi.name == "ArbolesOsm"):
			continue
		for i in mmi.multimesh.instance_count:
			var xf: Transform3D = mmi.global_transform * mmi.multimesh.get_instance_transform(i)
			if absf(xf.basis.determinant()) > 1e-6:
				visibles.append(xf.origin)
	var total := 0
	var sin := 0
	var ej: Array = []
	for clave: Vector4i in cc._vivos:
		if cc._tipos[clave.z] != "arbol":
			continue
		total += 1
		var o: Vector3 = (cc._xf[clave] as Transform3D).origin
		var hay := false
		for v in visibles:
			if absf(v.x - o.x) < 0.6 and absf(v.z - o.z) < 0.6:
				hay = true
				break
		if not hay:
			sin += 1
			if ej.size() < 5:
				ej.append(ciudad.a_real(o).snapped(Vector3.ONE * 0.1))
	_anotar("barrido [%s] troncos de árbol con colisión (ColisionesCercanas): %d; SIN árbol dibujado (invisibles): %d %s" % [lugar, total, sin, str(ej)])


# ---------------------------------------------------------------- principal

func _correr() -> void:
	await _seg(2.0)
	if _toca("monumentos"):
		await _ir_a("rotonda")
		await _probar_rotonda()
		await _probar_monumentos()
	if _toca("carros") or _toca("relleno") or _toca("barrido"):
		await _ir_a("centro")
		await _foto("centro_inicio")
		if _toca("carros"):
			await _probar_carros()
		if _toca("relleno"):
			await _probar_relleno("centro")
		if _toca("barrido"):
			await _ir_a("centro")
			await _barrido("centro")
	if _toca("barrido"):
		await _ir_a("rotonda")
		await _barrido("rotonda")
		for l in ["morelos", "revolucion"]:
			await _ir_a(l)
			await _foto("%s_inicio" % l)
			await _barrido(l)
	if _toca("relleno") or _toca("barrido"):
		await _ir_a("colonia")
		await _foto("colonia_inicio")
		if _toca("relleno"):
			await _probar_relleno("colonia")
		if _toca("barrido"):
			await _ir_a("colonia")
			await _barrido("colonia")
	var f := FileAccess.open(carpeta + "/resultados.txt", FileAccess.WRITE)
	f.store_string("\n".join(lineas) + "\n")
	f.close()
	print("PRUEBA FIN")
	await _seg(3.0)
	get_tree().quit()
