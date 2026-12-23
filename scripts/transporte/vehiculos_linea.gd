class_name VehiculosLinea
extends Node3D
## Trenes del Tren Ligero y camiones articulados del Macrobús CIRCULANDO por
## sus vías/carriles visibles (docs/transporte.md). Sin física pesada: cada
## vehículo sigue su curva con un horario fijo (sale de la terminal cada
## `intervalo`, acelera, va a su velocidad, frena y se para en cada estación),
## así todos los clientes ven lo mismo y no cuesta nada lo que no se ve.
## Solo se dibujan los más cercanos (config.max_trenes / max_camiones, a menos
## de config.radio_vehiculos y fuera del túnel), con un cuerpo cinemático
## (AnimatableBody3D, capa 1) por carro: empujan carros y al jugador; a pie,
## si te agarra en movimiento, te atropella (ComponenteSalud).
## Coordenadas REALES; cuelga de un nodo con position = -Ciudad.origen.

var transporte: TransporteVisible
var config: ConfigTransporte
var reloj := 0.0                  ## s de juego (los horarios salen de aquí)
var activos := {}                 ## clave "servicio|n" -> visual (Dictionary)
var _servicios: Array = []        ## [{curva, sentido, tabla, ciclo, n, tipo, color, fase}]
var _raiz: Node3D
var _libres_tren: Array = []      ## visuales sin usar (Dictionary; los nodos viven hasta _exit_tree)
var _libres_camion: Array = []
var _malla_raya := {}             ## color -> BoxMesh con material
var _malla_camion: Array = []     ## [ArrayMesh frente, ArrayMesh trasero]
var _golpe := 0.0
var _tick := 0.0
## Para pruebas: últimos visibles [{tipo, linea, pos real, velocidad}]
var visibles: Array = []


func _ready() -> void:
	if transporte == null:
		return
	config = transporte.config
	_raiz = Node3D.new()
	_raiz.name = "EnCoordenadasReales"
	add_child(_raiz)
	_raiz.position = -transporte.ciudad.origen
	transporte.ciudad.origen_movido.connect(func(_d: Vector3) -> void: _raiz.position = -transporte.ciudad.origen)
	var fase := 0.0
	for lid: String in transporte.ejes:
		var c: CurvaTransporte = transporte.ejes[lid]
		if not _tiene_superficie(c):
			continue
		for sentido: int in [1, -1]:
			_servicios.append(_servicio(c, sentido, "tren", lid, transporte.colores.get(lid, Color.GRAY), fase))
			fase += 37.0
	for mid: String in transporte.carriles:
		var lista: Array = transporte.carriles[mid]
		for c: CurvaTransporte in lista:
			_servicios.append(_servicio(c, 1, "camion", mid, config.color_macro, fase))
			fase += 23.0
	_malla_camion = [_armar_camion(12.0, true), _armar_camion(6.0, false)]


func _exit_tree() -> void:
	activos.clear()
	_libres_tren.clear()
	_libres_camion.clear()


static func _tiene_superficie(c: CurvaTransporte) -> bool:
	for h in c.h:
		if h > -3.0:
			return true
	return false


## Tabla del recorrido de un sentido: tramos [t_ini, u_ini, largo, t_mov] con
## paradas intermedias; u = distancia recorrida desde la terminal.
func _servicio(c: CurvaTransporte, sentido: int, tipo: String, linea: String, color: Color, fase: float) -> Dictionary:
	var es_tren := tipo == "tren"
	var v := config.velocidad_tren if es_tren else config.velocidad_camion
	var a := config.aceleracion_tren if es_tren else config.aceleracion_camion
	var espera := config.parada_tren if es_tren else config.parada_camion
	var paradas: Array[float] = []
	for p in c.paradas:
		var u: float = float(p[1]) if sentido > 0 else c.largo - float(p[1])
		if u > 30.0 and u < c.largo - 30.0:
			paradas.append(u)
	paradas.sort()
	paradas.append(c.largo - 5.0)
	var tabla := []
	var t := 0.0
	var u0 := 5.0
	for u1 in paradas:
		var L := u1 - u0
		if L < 1.0:
			continue
		var tm := _tiempo_tramo(L, v, a)
		tabla.append([t, u0, L, tm])
		t += tm + espera
		u0 = u1
	var ciclo := t + 60.0
	var intervalo := config.intervalo_tren if es_tren else config.intervalo_camion
	return {"curva": c, "sentido": sentido, "tabla": tabla, "ciclo": ciclo, "v": v, "a": a, "tipo": tipo,
		"linea": linea, "color": color, "fase": fase, "intervalo": intervalo,
		"n": maxi(1, ceili(ciclo / intervalo)), "fin": u0}


static func _tiempo_tramo(L: float, v: float, a: float) -> float:
	if L >= v * v / a:
		return 2.0 * v / a + (L - v * v / a) / v
	return 2.0 * sqrt(L / a)


static func _avance(tau: float, L: float, tm: float, v: float, a: float) -> float:
	if L >= v * v / a:
		var ta := v / a
		if tau < ta:
			return 0.5 * a * tau * tau
		if tau < tm - ta:
			return 0.5 * v * ta + v * (tau - ta)
		var r := tm - tau
		return L - 0.5 * a * r * r
	var th := tm * 0.5
	if tau < th:
		return 0.5 * a * tau * tau
	var r2 := tm - tau
	return L - 0.5 * a * r2 * r2


## u (distancia recorrida) del vehículo en el tiempo tau del ciclo.
static func posicion(sv: Dictionary, tau: float) -> float:
	var tabla: Array = sv["tabla"]
	if tabla.is_empty():
		return 0.0
	var u := float(tabla[0][1])
	for tr: Array in tabla:
		var t0: float = tr[0]
		if tau < t0:
			return u
		var tm: float = tr[3]
		if tau < t0 + tm:
			return float(tr[1]) + _avance(tau - t0, tr[2], tm, sv["v"], sv["a"])
		u = float(tr[1]) + float(tr[2])
	return u


func _physics_process(delta: float) -> void:
	reloj += delta
	_golpe = maxf(0.0, _golpe - delta)
	if transporte == null or transporte.jugador == null or not is_instance_valid(transporte.jugador):
		return
	var jr := transporte.ciudad.a_real(transporte.jugador.global_position)
	var j2 := Vector2(jr.x, jr.z)
	var radio := config.radio_vehiculos
	# candidatos: (distancia, clave, servicio, u)
	var trenes := []
	var camiones := []
	for i in _servicios.size():
		var sv: Dictionary = _servicios[i]
		var c: CurvaTransporte = sv["curva"]
		var es_tren: bool = sv["tipo"] == "tren"
		for n in int(sv["n"]):
			var tau := fposmod(reloj + float(sv["fase"]) - n * float(sv["intervalo"]), float(sv["n"]) * float(sv["intervalo"]))
			if tau > float(sv["ciclo"]):
				continue  # esperando en la terminal (fuera de servicio)
			var u := posicion(sv, tau)
			var s := u if int(sv["sentido"]) > 0 else c.largo - u
			var p := c.punto(s)
			var d := p.distance_to(j2)
			if d > radio:
				continue
			if not Relieve.lista(p.x, p.y, 1.0):
				continue  # web: sin relieve todavía quedaría flotando o enterrado
			if es_tren and c.alto(s) < -3.0 and c.alto(clampf(s - float(sv["sentido"]) * config.largo_carro_tren * config.carros_por_tren, 0.0, c.largo)) < -3.0:
				continue
			(trenes if es_tren else camiones).append([d, "%d|%d" % [i, n], sv, u])
	trenes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	camiones.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var quedan := {}
	visibles.clear()
	for lista: Array in [trenes.slice(0, config.max_trenes), camiones.slice(0, config.max_camiones)]:
		for cand: Array in lista:
			quedan[cand[1]] = true
			var vis: Dictionary = activos.get(cand[1], {})
			if vis.is_empty():
				vis = _tomar(cand[2])
				if vis.is_empty():
					continue
				activos[cand[1]] = vis
			_colocar(vis, cand[2], cand[3], delta, j2)
	for clave: String in activos.keys():
		if not quedan.has(clave):
			_soltar(activos[clave])
			activos.erase(clave)


func _tomar(sv: Dictionary) -> Dictionary:
	var es_tren: bool = sv["tipo"] == "tren"
	var libres: Array = _libres_tren if es_tren else _libres_camion
	var vis: Dictionary = libres.pop_back() if not libres.is_empty() else _nuevo(es_tren)
	if vis.is_empty():
		return vis
	for car: Dictionary in vis["carros"]:
		var cuerpo: AnimatableBody3D = car["cuerpo"]
		cuerpo.visible = true
		cuerpo.collision_layer = 1
		if es_tren:
			var raya: MeshInstance3D = car["raya"]
			raya.mesh = _raya(sv["color"])
	vis["u_prev"] = -1.0
	vis["tipo"] = sv["tipo"]
	return vis


func _soltar(vis: Dictionary) -> void:
	for car: Dictionary in vis["carros"]:
		var cuerpo: AnimatableBody3D = car["cuerpo"]
		if is_instance_valid(cuerpo):
			cuerpo.visible = false
			cuerpo.collision_layer = 0
	if vis.get("tipo", "") == "tren":
		_libres_tren.append(vis)
	else:
		_libres_camion.append(vis)


func _nuevo(es_tren: bool) -> Dictionary:
	var carros := []
	var cuantos := config.carros_por_tren if es_tren else 2
	for i in cuantos:
		var cuerpo := AnimatableBody3D.new()
		cuerpo.sync_to_physics = false
		cuerpo.collision_layer = 1
		cuerpo.collision_mask = 0
		var forma := CollisionShape3D.new()
		var caja := BoxShape3D.new()
		var largo := config.largo_carro_tren if es_tren else (12.0 if i == 0 else 6.0)
		caja.size = Vector3(2.65, 3.1, largo - 0.2)
		forma.shape = caja
		forma.position = Vector3(0, 1.75, 0)
		cuerpo.add_child(forma)
		var car := {"cuerpo": cuerpo, "largo": largo}
		if es_tren:
			if config.escena_carro_tren:
				cuerpo.add_child(config.escena_carro_tren.instantiate())
			var raya := MeshInstance3D.new()
			raya.position = Vector3(0, 1.05, 0)
			raya.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			raya.visibility_range_end = 300.0
			cuerpo.add_child(raya)
			car["raya"] = raya
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = _malla_camion[0 if i == 0 else 1]
			cuerpo.add_child(mi)
		_raiz.add_child(cuerpo)
		carros.append(car)
	return {"carros": carros, "u_prev": -1.0, "velocidad": 0.0}


func _raya(color: Color) -> BoxMesh:
	var clave := color.to_html()
	if not _malla_raya.has(clave):
		var caja := BoxMesh.new()
		caja.size = Vector3(2.64, 0.28, config.largo_carro_tren - 0.4)
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.6
		caja.material = m
		_malla_raya[clave] = caja
	return _malla_raya[clave]


func _colocar(vis: Dictionary, sv: Dictionary, u: float, delta: float, j2: Vector2) -> void:
	var c: CurvaTransporte = sv["curva"]
	var sentido := int(sv["sentido"])
	var es_tren: bool = sv["tipo"] == "tren"
	var vel := 0.0
	if float(vis["u_prev"]) >= 0.0 and delta > 0.0:
		vel = clampf((u - float(vis["u_prev"])) / delta, 0.0, 40.0)
	vis["u_prev"] = u
	vis["velocidad"] = vel
	var lateral := config.entre_vias * 0.5 if es_tren else 0.0
	var atras := 0.0
	var visible_alguno := false
	for car: Dictionary in vis["carros"]:
		var largo: float = car["largo"]
		var uc := u - atras - largo * 0.5
		atras += largo + (0.4 if es_tren else 0.6)
		var xf := _transform(c, sentido, uc, largo, lateral, es_tren)
		var cuerpo: AnimatableBody3D = car["cuerpo"]
		var bajo := es_tren and c.alto(uc if sentido > 0 else c.largo - uc) < -3.5
		cuerpo.visible = not bajo
		cuerpo.collision_layer = 0 if bajo else 1
		cuerpo.global_transform = Transform3D(xf.basis, xf.origin - transporte.ciudad.origen)
		visible_alguno = visible_alguno or not bajo
		if not bajo and vel > config.velocidad_min_dano:
			_atropellar(cuerpo, largo, vel)
	if visible_alguno:
		var p := c.punto(u if sentido > 0 else c.largo - u)
		visibles.append({"tipo": sv["tipo"], "linea": sv["linea"], "pos": p, "velocidad": vel, "dist": p.distance_to(j2)})


## Transform REAL de un carro centrado en u (distancia recorrida), con la
## altura del relieve (+ la de la vía) en sus dos extremos.
func _transform(c: CurvaTransporte, sentido: int, uc: float, largo: float, lateral: float, es_tren: bool) -> Transform3D:
	var puntos: Array[Vector3] = []
	for k: float in [-0.4, 0.4]:
		var u := clampf(uc + k * largo, 0.0, c.largo)
		var s := u if sentido > 0 else c.largo - u
		var p := c.punto(s)
		var dir := c.direccion(s) * float(sentido)
		var r := CurvaTransporte.derecha(dir)
		var q := p + r * lateral
		var y := Relieve.altura(p.x, p.y) + (config.sobre_calle + config.alto_riel + c.alto(s) if es_tren else 0.12)
		puntos.append(Vector3(q.x, y, q.y))
	var adelante := puntos[1] - puntos[0]
	if adelante.length_squared() < 0.0001:
		adelante = Vector3.FORWARD
	var b := Basis.looking_at(adelante.normalized(), Vector3.UP)
	return Transform3D(b, (puntos[0] + puntos[1]) * 0.5)


func _atropellar(cuerpo: AnimatableBody3D, largo: float, vel: float) -> void:
	if _golpe > 0.0:
		return
	var j := transporte.jugador
	if not j.visible or not j.is_inside_tree():
		return
	var local := cuerpo.global_transform.affine_inverse() * j.global_position
	if absf(local.x) > 1.3 + 0.8 or absf(local.z) > largo * 0.5 + 1.0 or local.y < -0.8 or local.y > 3.6:
		return
	_golpe = 1.5
	var salud := ComponenteSalud.de(j)
	if salud:
		salud.danar(config.dano_atropello * clampf(vel / 10.0, 0.4, 1.5), cuerpo.global_position, self)
	var adelante := -cuerpo.global_basis.z
	var lado := cuerpo.global_basis.x * signf(local.x if absf(local.x) > 0.01 else 1.0)
	if "velocity" in j:
		j.set("velocity", (adelante * vel * 0.6 + lado * config.empuje_atropello + Vector3.UP * 4.0))


## Camión articulado genérico (sin logos ni marcas): carrocería blanca de
## hombros redondeados, faldón y franja del color genérico del Macrobús,
## ventanillas corridas con postes, puertas de los dos lados (las estaciones
## centrales quedan a la izquierda), llantas, aire acondicionado en el techo y
## fuelle de la articulación al frente del trasero. Frente (parabrisas,
## letrero de ruta ámbar sin texto, faros) o trasero (calaveras, rejilla).
func _armar_camion(largo: float, frente: bool) -> ArrayMesh:
	var m := MallaTransporte.new()
	var blanco := Color(0.94, 0.94, 0.92)
	var negro := Color(0.07, 0.07, 0.08)
	var vidrio := Color(0.10, 0.13, 0.16)
	var b := Basis.IDENTITY
	var L := largo - 0.1
	var seccion := PackedVector2Array([Vector2(-1.27, 0.38), Vector2(1.27, 0.38), Vector2(1.29, 2.55), Vector2(1.18, 2.98),
		Vector2(0.92, 3.14), Vector2(-0.92, 3.14), Vector2(-1.18, 2.98), Vector2(-1.29, 2.55)])
	var marcos := [[Vector3(0, 0, -L * 0.5), Vector3.RIGHT, Vector3.UP], [Vector3(0, 0, L * 0.5), Vector3.RIGHT, Vector3.UP]]
	m.extruir(marcos, seccion, blanco, true)
	m.tapa(marcos[0], seccion, blanco)
	m.tapa(marcos[1], seccion, blanco)
	# faldón y franjas del color de la línea
	m.caja(Vector3(0, 0.62, 0), b, Vector3(2.62, 0.5, L - 0.05), config.color_macro)
	m.caja(Vector3(0, 0.95, 0), b, Vector3(2.62, 0.08, L - 0.05), config.color_macro.lightened(0.25))
	m.caja(Vector3(0, 2.62, 0), b, Vector3(2.61, 0.1, L - 0.3), config.color_macro)
	# ventanillas corridas con postes
	m.caja(Vector3(0, 1.85, 0), b, Vector3(2.6, 1.15, L - 0.7), vidrio)
	var z := -L * 0.5 + 0.6
	while z < L * 0.5 - 0.5:
		m.caja(Vector3(0, 1.85, z), b, Vector3(2.62, 1.17, 0.12), blanco)
		z += 1.45
	# puertas (los dos lados): hojas de vidrio oscuro con marco
	var puertas: Array = [-L * 0.5 + 1.4, 0.4] if frente else [0.6]
	for pz in puertas:
		for x: float in [-1.0, 1.0]:
			m.caja(Vector3(x * 1.3, 1.45, pz), b, Vector3(0.04, 2.1, 1.25), vidrio.lightened(0.05))
			m.caja(Vector3(x * 1.31, 1.45, pz), b, Vector3(0.03, 2.1, 0.05), negro)
			m.caja(Vector3(x * 1.31, 2.52, pz), b, Vector3(0.03, 0.06, 1.3), negro)
	# techo: aire acondicionado
	m.caja(Vector3(0, 3.3, -L * 0.15 if frente else 0.0), b, Vector3(1.7, 0.3, minf(3.2, L * 0.4)), Color(0.82, 0.83, 0.84), false)
	# llantas (octágono) con rin
	var rueda := PackedVector2Array()
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		rueda.append(Vector2(cos(a), sin(a)) * 0.5)
	var ejes := [-L * 0.5 + 2.6, L * 0.5 - 3.2] if frente else [L * 0.5 - 1.8]
	for ez in ejes:
		for x: float in [-1.0, 1.0]:
			var mr := [[Vector3(x * 0.95, 0.5, ez), Vector3(0, 0, 1), Vector3.UP], [Vector3(x * 1.3, 0.5, ez), Vector3(0, 0, 1), Vector3.UP]]
			m.extruir(mr, rueda, negro, true)
			m.tapa(mr[1], rueda, negro.lightened(0.05))
			m.caja(Vector3(x * 1.31, 0.5, ez), b, Vector3(0.03, 0.42, 0.42), Color(0.55, 0.56, 0.58))
		m.caja(Vector3(0, 0.75, ez), b, Vector3(2.66, 0.4, 1.3), negro.lightened(0.1))  # salpicadera
	if frente:
		var zf := -L * 0.5 - 0.01
		m.caja(Vector3(0, 1.95, zf), b, Vector3(2.35, 1.45, 0.05), vidrio)
		m.caja(Vector3(0, 2.86, zf), b, Vector3(1.9, 0.26, 0.06), negro)
		m.caja(Vector3(0, 2.86, zf - 0.01), b, Vector3(1.6, 0.16, 0.04), Color(1.0, 0.62, 0.12))
		m.caja(Vector3(0, 0.55, zf - 0.05), b, Vector3(2.55, 0.32, 0.12), negro.lightened(0.08))
		for x: float in [-1.0, 1.0]:
			m.caja(Vector3(x * 0.95, 0.95, zf - 0.02), b, Vector3(0.36, 0.16, 0.05), Color(1, 1, 0.88))
			m.caja(Vector3(x * 1.05, 0.8, zf - 0.02), b, Vector3(0.2, 0.08, 0.05), Color(1.0, 0.6, 0.1))
			# espejos
			m.viga(Vector3(x * 1.28, 2.6, zf + 0.3), Vector3(x * 1.55, 2.5, zf - 0.15), 0.05, 0.05, negro)
			m.caja(Vector3(x * 1.58, 2.25, zf - 0.17), b, Vector3(0.1, 0.45, 0.2), negro)
	else:
		var zt := L * 0.5 + 0.01
		m.caja(Vector3(0, 2.1, zt), b, Vector3(2.0, 0.9, 0.05), vidrio)
		m.caja(Vector3(0, 0.9, zt), b, Vector3(1.8, 0.5, 0.05), Color(0.25, 0.25, 0.27))
		for x: float in [-1.0, 1.0]:
			m.caja(Vector3(x * 1.08, 1.1, zt), b, Vector3(0.22, 0.5, 0.05), Color(0.75, 0.08, 0.06))
		m.caja(Vector3(0, 0.5, zt + 0.04), b, Vector3(2.55, 0.28, 0.1), negro.lightened(0.08))
		# fuelle de la articulación (hacia el frente del trasero)
		for k in 6:
			m.caja(Vector3(0, 1.75, -L * 0.5 - 0.1 - k * 0.12), b, Vector3(2.35 if k % 2 == 0 else 2.25, 2.55, 0.1), negro.lightened(0.04 * (k % 2)))
	return m.a_malla()
