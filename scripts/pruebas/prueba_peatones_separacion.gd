extends Node
## Prueba: ¿los peatones se traspasan? (entre sí, con el jugador, con un carro
## parado y con el mobiliario: bancas, postes, botes, árboles, puestos). La
## agrega mundo.gd con:
##   godot res://escenas/Mundo.tscn -- --peatones-sep-prueba=/carpeta \
##       [--mover_jugador_r=-90,175] [--fase_s=14] [--celular]
## Escenarios (en una banqueta larga cerca del jugador, tramo T de Peatones.rutas):
##   libre     — sin forzar nada (fondo y costo).
##   cruce     — 3 y 3 peatones de frente por la misma banqueta.
##   jugador   — el jugador parado a media banqueta y luego caminando contra 4.
##   carro     — un carro parado (estacionado SOBRE la banqueta) y 4 que pasan.
##   mobiliario— 2 por cada mueble cercano a la banqueta, en línea contra él.
## Mide por cuadro (todos los peatones, no solo los forzados):
##   pares de pie a < 0.5 m (promedio simultáneo y contactos nuevos por s),
##   peatones a < 0.5 m del jugador, dentro de la caja del carro (< 0.1 m),
##   dentro de un mueble (centro a < 0.1 m de su contorno), parados > 3 s,
##   caídas, µs de Peatones._process (costo_us) y ms por cuadro.
## Si Peatones trae `config.separacion`, corre todo dos veces: «sin» (apagada)
## y «con»; si no (código de antes), una sola: «antes».
## Fotos: una por escenario y la primera de cada tipo de traspaso.
## Escribe resultados.json / resultados.txt; al final «PRUEBA FIN» y quit.

const FORMAS := {  ## tipo -> Vector3(media largo, media ancho, radio) (docs/colisiones.md)
	"poste": Vector3(0, 0, 0.15), "semaforo": Vector3(0, 0, 0.15), "bote": Vector3(0, 0, 0.3),
	"arbol": Vector3(0, 0, 0.22), "banca": Vector3(1.3, 0.31, 0), "puesto": Vector3(1.15, 0.7, 0)}
const PREFERIDOS := ["banca", "puesto", "bote", "arbol", "poste", "semaforo"]
const CERCA_PAR := 0.5
const CERCA_JUG := 0.5
const DENTRO := 0.1
const PARADO_S := 3.0

var _dir := ""
var _fase_s := 14.0
var _mover := Vector2(-90, 175)
var _ciudad: Ciudad
var _peat: Node
var _jug: Node3D
var _cam: Camera3D
var _base := Vector3.ZERO      ## donde se queda el jugador cuando no juega
var _t: Array = []             ## tramo T: [a, b, cuadro]
var _mob: Array = []           ## [centro, u, v, forma(Vector3), tipo]
var _mob_celdas := {}
var _res := {}
var _modo := ""
var _fotos := {}
var _carro: Carro
var _carro_xf := Transform3D.IDENTITY  ## ya asentado sobre la banqueta (congelado)
var _carro_listo := false
var _capa_carro := 1
var _lineas: PackedStringArray = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--peatones-sep-prueba="):
			_dir = a.trim_prefix("--peatones-sep-prueba=")
		elif a.begins_with("--fase_s="):
			_fase_s = float(a.trim_prefix("--fase_s="))
		elif a.begins_with("--mover_jugador_r="):
			var m := a.trim_prefix("--mover_jugador_r=").split_floats(",")
			_mover = Vector2(m[0], m[1])
	DirAccess.make_dir_recursive_absolute(_dir)
	var raiz := get_tree().current_scene
	_ciudad = raiz.get_node("Ciudad")
	_peat = raiz.get_node("Peatones")
	_jug = raiz.get_node("Jugador")
	process_mode = Node.PROCESS_MODE_ALWAYS  # el latido sale aunque Ciudad pause
	_correr.call_deferred()


var _latido := 0.0
var _cuadros_latido := 0
var _paso := "cargando"
var _rayos0 := 0
var _refrescos0 := 0

## Cada 3 s: ¿sigue vivo el ciclo? (si se congela, el último latido dice dónde).
func _process(delta: float) -> void:
	_latido += delta
	_cuadros_latido += 1
	if _latido >= 3.0:
		var sep: Variant = _peat.get("separacion")
		var extra := "-"
		if sep:
			extra = "%d (carga %d us) rayos/s=%.1f refrescos/s=%.1f" % [sep.muebles, sep.costo_carga_us,
				(sep.rayos - _rayos0) / _latido, (sep.refrescos - _refrescos0) / _latido]
			_rayos0 = sep.rayos
			_refrescos0 = sep.refrescos
		print("SEP latido: %s pausa=%s cuadros=%d personas=%d costo_us=%.0f sep_us=%.0f muebles=%s pendientes=%d" % [
			_paso, get_tree().paused, _cuadros_latido, _peat.personas.size(), _peat.costo_us,
			float(_peat.get("costo_sep_us") if _peat.get("costo_sep_us") != null else 0.0),
			extra, _ciudad.cuadros_pendientes()])
		_latido = 0.0
		_cuadros_latido = 0


func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _esperar_carga() -> void:
	var listo := 0
	var desde := Time.get_ticks_msec()
	while listo < 3 and Time.get_ticks_msec() - desde < 120000:
		await _esperar(0.25)
		listo = listo + 1 if _ciudad.cuadros_pendientes() == 0 and Time.get_ticks_msec() - desde > 1500 else 0


func _decir(s: String) -> void:
	print("SEP ", s)
	_lineas.append(s)


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var ruta := _dir.path_join(nombre + ".png")
	get_viewport().get_texture().get_image().save_png(ruta)
	print("SEP foto: ", ruta)


func _mirar(centro: Vector3, lado: Vector3, lejos: float, alto: float) -> void:
	_cam.global_position = centro + lado * lejos + Vector3.UP * alto
	_cam.look_at(centro + Vector3.UP * 0.9)


func _correr() -> void:
	await _esperar_carga()
	_jug.global_position += Vector3(_mover.x, 0.0, _mover.y)
	_jug.global_position.y = _ciudad.altura_escena(_jug.global_position) + 1.0
	await _esperar_carga()
	var t0 := Time.get_ticks_msec()
	while _peat.personas.size() < _peat.config.cantidad and Time.get_ticks_msec() - t0 < 20000:
		await _esperar(0.5)
	await _esperar(2.0)  # que BanquetasDentro limpie las rutas
	_base = _jug.global_position
	_cam = Camera3D.new()
	_cam.near = 0.1
	_cam.far = 1500.0
	get_tree().current_scene.add_child(_cam)
	_cam.current = true
	_t = _elegir_tramo()
	if _t.is_empty():
		_decir("sin tramo de banqueta largo cerca: no se puede probar")
		_terminar()
		return
	_decir("cantidad=%d tramo T %.1f m (a %.1f m del jugador)" % [_peat.config.cantidad,
		(_t[0] as Vector3).distance_to(_t[1]), _dist_linea(_base, _t[0], _t[1])])
	_armar_mob()
	var tiene: bool = "separacion" in _peat.config and _peat.config.get("separacion") != null
	var modos := ["sin", "con"] if tiene else ["antes"]
	for m in modos:
		_modo = m
		if tiene:
			_peat.config.separacion.activa = m == "con"
		_res[m] = {}
		await _fase("libre", _fase_s * 0.7, Callable())
		await _fase("cruce", _fase_s, _poner_cruce)
		await _fase("jugador", _fase_s * 1.4, _poner_jugador)
		await _fase("carro", _fase_s, _poner_carro)
		await _fase("mobiliario", _fase_s, _poner_mob)
	_escribir()
	_terminar()


func _terminar() -> void:
	print("PRUEBA FIN")
	get_tree().quit()


# ------------------------------------------------------------- escenarios

## La banqueta más larga cerca del jugador (sin pasar por paredes) y a ≥ 4 m de
## él, para que el jugador no estorbe en los escenarios donde no juega.
func _elegir_tramo() -> Array:
	var mejor: Array = []
	var puntos := -INF
	for clave in _peat.rutas:
		for tramo in _peat.rutas[clave]:
			var a: Vector3 = tramo[0]
			var b: Vector3 = tramo[1]
			var largo := a.distance_to(b)
			if largo < 9.0:
				continue
			var d := _dist_linea(_base, a, b)
			if d > 60.0 or d < 3.0 or not _peat._tramo_libre(a, b):
				continue
			var s := minf(largo, 40.0) - d * 0.6
			if s > puntos:
				puntos = s
				mejor = [a, b, clave]
	return mejor


func _dist_linea(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := (b - a).slide(Vector3.UP)
	var t := clampf((p - a).slide(Vector3.UP).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return Vector2(p.x - (a + ab * t).x, p.z - (a + ab * t).z).length()


## Peatones libres (ni tumbados ni del combate) ordenados por cercanía a `c`.
func _libres(c: Vector3, n: int) -> Array:
	var lista: Array = []
	for p: Dictionary in _peat.personas:
		if p.get("caido", -1.0) >= 0.0 or p.has("control") or p.has("efimero"):
			continue
		lista.append(p)
	lista.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return (x.pos as Vector3).distance_squared_to(c) < (y.pos as Vector3).distance_squared_to(c))
	return lista.slice(0, n)


func _forzar(p: Dictionary, desde: Vector3, hacia: Vector3) -> void:
	for k in ["despues", "susto", "susto_dir", "esquiva", "giro_huida", "rumbo", "espera", "lat"]:
		p.erase(k)
	p.pos = desde
	p.inicio = desde
	p.fin = hacia
	p.cuadro = _t[2]
	p.prueba_parado = 0.0


func _ejes() -> Array:
	var a: Vector3 = _t[0]
	var b: Vector3 = _t[1]
	var u := (b - a).slide(Vector3.UP).normalized()
	return [a, b, u, (a + b) * 0.5, a.distance_to(b)]


func _poner_cruce() -> Vector3:
	var e := _ejes()
	var u: Vector3 = e[2]
	var m: Vector3 = e[3]
	var medio: float = e[4] * 0.5
	var ps := _libres(m, 6)
	for k in ps.size():
		var s := minf(medio - 0.5, 3.0 + float(k / 2) * 1.6)
		if k % 2 == 0:
			_forzar(ps[k], m - u * s, e[1])
		else:
			_forzar(ps[k], m + u * s, e[0])
	return m


func _poner_jugador() -> Vector3:
	var e := _ejes()
	var u: Vector3 = e[2]
	var m: Vector3 = e[3]
	var medio: float = e[4] * 0.5
	_jug.global_position = Vector3(m.x, _ciudad.altura_escena(m) + 1.0, m.z)
	var ps := _libres(m, 4)
	for k in ps.size():
		var s := minf(medio - 0.5, 3.0 + float(k / 2) * 2.0)
		if k % 2 == 0:
			_forzar(ps[k], m - u * s, e[1])
		else:
			_forzar(ps[k], m + u * s, e[0])
	return m


## A media fase el jugador camina por la banqueta (ida y vuelta), contra 4 más.
func _mover_jugador(fase: float, dt: float) -> void:
	var e := _ejes()
	var u: Vector3 = e[2]
	var m: Vector3 = e[3]
	var medio: float = e[4] * 0.5
	if fase < 0.4:
		_jug.global_position = Vector3(m.x, _jug.global_position.y, m.z)
		return
	var ida := minf(medio - 1.0, 6.0)
	# vaivén a 1.4 m/s entre m - u*ida y m + u*ida
	var periodo := 4.0 * ida / 1.4
	var t := fmod((fase - 0.4) * _fase_s * 1.4, periodo) / periodo
	var s := ida * sin(t * TAU)
	var p := m + u * s
	_jug.global_position = Vector3(p.x, _jug.global_position.y, p.z)
	if _jug is CharacterBody3D:  # sin velocidad de lado (la gravedad sí)
		var cb := _jug as CharacterBody3D
		cb.velocity = Vector3(0.0, cb.velocity.y, 0.0)
	if not _res[_modo].get("_otros", false):
		_res[_modo]["_otros"] = true
		var ps := _libres(m, 4)
		for k in ps.size():
			var lado := 1.0 if k % 2 == 0 else -1.0
			_forzar(ps[k], m + u * lado * minf(medio - 0.5, 4.0 + float(k / 2) * 1.5), m - u * lado * medio)


func _poner_carro() -> Vector3:
	var e := _ejes()
	var u: Vector3 = e[2]
	var m: Vector3 = e[3]
	var medio: float = e[4] * 0.5
	_jug.global_position = _base
	if _carro == null:
		_carro = _buscar_carro(m)
		if _carro == null:
			_decir("sin carro para estacionar: escenario carro sin probar")
			return m
	if not _carro_listo:
		# una sola vez: se asienta con física y se congela; después solo se
		# esconde/pone congelado (descongelar y teletransportar un VehicleBody3D
		# lo dejó en NaN en la web)
		_carro.global_transform = Transform3D(Basis.looking_at(u, Vector3.UP), m + Vector3.UP * 1.2)
		_carro.linear_velocity = Vector3.ZERO
		_carro.angular_velocity = Vector3.ZERO
		await _esperar(1.5)
		_carro.freeze = true
		_carro.linear_velocity = Vector3.ZERO
		_carro_xf = _carro.global_transform
		_capa_carro = _carro.collision_layer
		_carro_listo = true
	_carro.visible = true
	_carro.collision_layer = _capa_carro
	_decir("%s carro: mitad %s, velocidad %.2f m/s, congelado %s" % [_modo, str(_carro.mitad),
		_carro.linear_velocity.length(), _carro.freeze])
	var ps := _libres(m, 4)
	for k in ps.size():
		var s := minf(medio - 0.5, _carro.mitad.z + 2.5 + float(k / 2) * 1.8)
		if k % 2 == 0:
			_forzar(ps[k], m - u * s, e[1])
		else:
			_forzar(ps[k], m + u * s, e[0])
	return m


## Fuera de su escenario el carro (congelado, sin moverlo: teletransportarlo le
## dejaba velocidad y los peatones lo tomaban por uno que pasa) se esconde y
## sin capa de colisión: los peatones solo ven carros visibles.
func _quitar_carro() -> void:
	if _carro and is_instance_valid(_carro) and _carro_listo:
		_carro.visible = false
		_carro.collision_layer = 0


func _buscar_carro(cerca: Vector3) -> Carro:
	var mejor: Carro = null
	var d := INF
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c.conductor != null or not c.visible:
			continue
		var x := c.global_position.distance_to(cerca)
		if c.get_parent().name == "Estacionados":
			x -= 1000.0
		if c.mitad.z < 3.0:
			x -= 2000.0  # un carro (que quepa en la banqueta elegida) antes que un camión
		if x < d:
			d = x
			mejor = c
	return mejor


func _poner_mob() -> Vector3:
	_jug.global_position = _base
	var elegidos := _muebles_en_banqueta()
	if elegidos.is_empty():
		_decir("sin muebles junto a una banqueta: escenario mobiliario sin probar")
		return _ejes()[3]
	var ps := _libres(elegidos[0][0], elegidos.size() * 2)
	var k := 0
	for el in elegidos:
		var c: Vector3 = el[0]
		var u: Vector3 = el[1]
		for lado in [1.0, -1.0]:
			if k >= ps.size():
				break
			var desde: Vector3 = c - u * lado * (4.0 if lado > 0.0 else 6.5)
			_forzar(ps[k], desde, c + u * lado * 6.0)
			ps[k].cuadro = el[2]
			k += 1
	_decir("%s mobiliario: %s" % [_modo, ", ".join(elegidos.map(func(x: Array) -> String: return x[3]))])
	return elegidos[0][0]


## Hasta 2 muebles (de tipos distintos, los de PREFERIDOS primero) a < 1.2 m de
## la línea de una banqueta y lejos de sus puntas: [centro, dir del tramo, cuadro, tipo].
func _muebles_en_banqueta() -> Array:
	var cand: Array = []
	for o: Array in _mob:
		var c: Vector3 = o[0]
		if Vector2(c.x - _base.x, c.z - _base.z).length() > 35.0:
			continue
		for clave in _peat.rutas:
			for tramo in _peat.rutas[clave]:
				var a: Vector3 = tramo[0]
				var b: Vector3 = tramo[1]
				var ab := (b - a).slide(Vector3.UP)
				var largo := ab.length()
				if largo < 10.0:
					continue
				var u := ab / largo
				var t := (c - a).slide(Vector3.UP).dot(u)
				if t < 4.0 or t > largo - 4.0:
					continue
				if _dist_linea(c, a, b) < 1.2:
					cand.append([c, u, clave, o[4]])
	var res: Array = []
	for tipo in PREFERIDOS:
		for x: Array in cand:
			if x[3] == tipo:
				res.append(x)
				break
		if res.size() >= 2:
			break
	return res


# ------------------------------------------------------------- mobiliario

func _armar_mob() -> void:
	_mob.clear()
	_mob_celdas.clear()
	var cuadros: Dictionary = _ciudad.cuadros_actuales()
	var leidos := {}  # tipo -> [instancias, con escala 0 (no se pudieron leer o escondidas)]
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		if not is_instance_valid(nodo):
			continue
		for nombre: String in FORMAS.keys() + ["ArbolesOsm"]:
			var tipo := "arbol" if nombre == "ArbolesOsm" else nombre
			var mmi := nodo.get_node_or_null(("Mob_" + tipo) if nombre != "ArbolesOsm" else nombre) as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var mm := mmi.multimesh
			if not leidos.has(tipo):
				leidos[tipo] = [0, 0]
			leidos[tipo][0] += mm.instance_count
			for i in mm.instance_count:
				var xf := mmi.global_transform * mm.get_instance_transform(i)
				if xf.basis.get_scale().x < 0.01:
					leidos[tipo][1] += 1
					continue  # escondido (bote tumbado) o ilegible
				if Vector2(xf.origin.x - _base.x, xf.origin.z - _base.z).length() > 70.0:
					continue
				var u := xf.basis.x.slide(Vector3.UP).normalized()
				_mob.append([xf.origin, u, u.cross(Vector3.UP), FORMAS[tipo], tipo])
				var celda := Vector2i(floori(xf.origin.x / 2.0), floori(xf.origin.z / 2.0))
				if not _mob_celdas.has(celda):
					_mob_celdas[celda] = []
				_mob_celdas[celda].append(_mob.size() - 1)
	var cuenta := {}
	for o in _mob:
		cuenta[o[4]] = cuenta.get(o[4], 0) + 1
	_decir("mobiliario a < 70 m: %s; en los cuadros [instancias, en cero]: %s" % [str(cuenta), str(leidos)])


## Distancia del punto al contorno del mueble (≤ 0 = adentro).
func _dist_mueble(p: Vector3, o: Array) -> float:
	var rel := (p - (o[0] as Vector3)).slide(Vector3.UP)
	var f: Vector3 = o[3]
	var lx := rel.dot(o[1])
	var lz := rel.dot(o[2])
	var qx := clampf(lx, -f.x, f.x)
	var qz := clampf(lz, -f.y, f.y)
	return Vector2(lx - qx, lz - qz).length() - f.z


func _mueble_en(p: Vector3) -> Array:
	var c := Vector2i(floori(p.x / 2.0), floori(p.z / 2.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var lista: Array = _mob_celdas.get(c + Vector2i(dx, dz), [])
			for i: int in lista:
				if _dist_mueble(p, _mob[i]) < DENTRO:
					return _mob[i]
	return []


# ------------------------------------------------------------- medición

func _fase(nombre: String, dur: float, preparar: Callable) -> void:
	_paso = _modo + " " + nombre
	_res[_modo].erase("_otros")
	var centro: Vector3 = _ejes()[3]
	if preparar.is_valid():
		centro = await preparar.call()
	else:
		_jug.global_position = _base
	var lado := (_base - centro).slide(Vector3.UP)
	lado = lado.normalized() if lado.length() > 0.5 else Vector3.BACK
	_mirar(centro, lado, 7.0, 4.5)
	for p: Dictionary in _peat.personas:
		p.prueba_parado = 0.0
	var m := {"t": 0.0, "pares_s": 0.0, "pares_ev": 0, "pares_max": 0, "jug_s": 0.0, "carro_s": 0.0,
		"mob_s": 0.0, "parados": 0, "caidas": 0, "costo_us": 0.0, "ms": 0.0, "cuadros": 0, "mob_tipos": {}}
	var caidas0: int = _peat.caidas
	var antes := {}
	var parados := {}
	var foto_mitad := false
	var t0 := Time.get_ticks_usec()
	while m.t < dur:
		await get_tree().process_frame
		var ahora := Time.get_ticks_usec()
		var dt := (ahora - t0) / 1e6
		t0 = ahora
		m.t += dt
		m.cuadros += 1
		m.ms += dt * 1000.0
		m.costo_us += _peat.costo_us
		if nombre == "jugador":
			_mover_jugador(m.t / dur, dt)
		var ps: Array = _peat.personas
		var de_pie: Array = []
		var idx := PackedInt32Array()
		for i in ps.size():
			if ps[i].get("caido", -1.0) < 0.0:
				de_pie.append(ps[i])
				idx.append(i)
		# pares (clave por índice: los forzados no se quitan durante la fase)
		var ahora_pares := {}
		var donde := Vector3.ZERO
		for i in de_pie.size():
			var a: Vector3 = de_pie[i].pos
			for j in range(i + 1, de_pie.size()):
				var b: Vector3 = de_pie[j].pos
				if Vector2(a.x - b.x, a.z - b.z).length() < CERCA_PAR:
					ahora_pares[Vector2i(idx[i], idx[j])] = true
					donde = a
		for k in ahora_pares:
			if not antes.has(k):
				m.pares_ev += 1
		antes = ahora_pares
		m.pares_s += ahora_pares.size() * dt
		m.pares_max = maxi(m.pares_max, ahora_pares.size())
		if not ahora_pares.is_empty():
			await _foto_traspaso("pares", donde)
		# jugador (a pie)
		var yo := _jug.global_position
		var j_n := 0
		for p: Dictionary in de_pie:
			if Vector2((p.pos as Vector3).x - yo.x, (p.pos as Vector3).z - yo.z).length() < CERCA_JUG:
				j_n += 1
		m.jug_s += j_n * dt
		if j_n > 0:
			await _foto_traspaso("jugador", yo)
		# carro parado
		if nombre == "carro" and _carro and _carro_listo and _carro.visible:
			var c_n := 0
			for p: Dictionary in ps:
				if _carro.distancia_a(p.pos) < DENTRO:
					c_n += 1
			m.carro_s += c_n * dt
			if c_n > 0:
				await _foto_traspaso("carro", _carro.global_position)
		# mobiliario
		var m_n := 0
		for p: Dictionary in de_pie:
			var o := _mueble_en(p.pos)
			if not o.is_empty():
				m_n += 1
				m.mob_tipos[o[4]] = m.mob_tipos.get(o[4], 0) + 1
				await _foto_traspaso("mueble_" + str(o[4]), o[0])
		m.mob_s += m_n * dt
		# parados (queriendo caminar y sin avanzar)
		for i in de_pie.size():
			var p: Dictionary = de_pie[i]
			if p.has("control") or p.has("susto"):
				continue
			if float(p.get("vel", 0.0)) < 0.1:
				p.prueba_parado = float(p.get("prueba_parado", 0.0)) + dt
				if p.prueba_parado > PARADO_S:
					parados[idx[i]] = true
			else:
				p.prueba_parado = 0.0
		if not foto_mitad and m.t > dur * 0.5:
			foto_mitad = true
			_mirar(centro, lado, 7.0, 4.5)
			await _foto("%s_%s" % [_modo, nombre])
	m.caidas = _peat.caidas - caidas0
	m.parados = parados.size()
	var n := maxf(m.cuadros, 1)
	var r := {"seg": snappedf(m.t, 0.1), "pares_prom": snappedf(m.pares_s / m.t, 0.001),
		"pares_nuevos_s": snappedf(m.pares_ev / m.t, 0.001), "pares_max": m.pares_max,
		"jugador_peaton_s": snappedf(m.jug_s, 0.01), "carro_peaton_s": snappedf(m.carro_s, 0.01),
		"mueble_peaton_s": snappedf(m.mob_s, 0.01), "mueble_tipos": m.mob_tipos,
		"parados_3s": m.parados, "caidas": m.caidas,
		"costo_us": snappedf(m.costo_us / n, 1.0), "ms_cuadro": snappedf(m.ms / n, 0.01),
		"personas": ps_size()}
	_res[_modo][nombre] = r
	_decir("%s %-10s %s" % [_modo, nombre, JSON.stringify(r)])
	if nombre == "carro":
		_quitar_carro()


func ps_size() -> int:
	return _peat.personas.size()


## Primera foto de cada tipo de traspaso por modo (de cerca).
func _foto_traspaso(tipo: String, donde: Vector3) -> void:
	var k := _modo + "_" + tipo
	if _fotos.has(k):
		return
	_fotos[k] = true
	var guarda := _cam.global_transform
	var lado := (_base - donde).slide(Vector3.UP)
	lado = lado.normalized() if lado.length() > 0.5 else Vector3.BACK
	_mirar(donde, lado, 3.2, 2.2)
	await _foto("traspaso_%s" % k)
	_cam.global_transform = guarda


func _escribir() -> void:
	var f := FileAccess.open(_dir.path_join("resultados.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_res, "  "))
	f.close()
	var tabla: PackedStringArray = ["modo fase: pares_prom pares_nuevos/s jugador·s carro·s mueble·s parados caídas costo_us ms"]
	for modo in _res:
		for fase in _res[modo]:
			if str(fase).begins_with("_"):
				continue
			var r: Dictionary = _res[modo][fase]
			tabla.append("%s %s: %.3f %.2f %.2f %.2f %.2f %d %d %d %.1f" % [modo, fase, r.pares_prom,
				r.pares_nuevos_s, r.jugador_peaton_s, r.carro_peaton_s, r.mueble_peaton_s, r.parados_3s,
				r.caidas, r.costo_us, r.ms_cuadro])
	for l in tabla:
		_decir(l)
	var g := FileAccess.open(_dir.path_join("resultados.txt"), FileAccess.WRITE)
	g.store_string("\n".join(_lineas) + "\n")
	g.close()
