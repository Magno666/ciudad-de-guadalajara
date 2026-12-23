class_name TrenCarga
extends Node3D
## TREN DE CARGA circulando por las vías del ferrocarril de OSM
## (mapa/transporte/tren_carga.json ← extraer_tren_carga.py; docs/transporte.md
## § Tren de carga). Empresa y colores INVENTADOS (ConfigTrenCarga): nada de la
## real, que es privada.
##
## Horario fijo (todos los clientes ven lo mismo): por recorrido UN tren va de
## una punta a la otra de las vías dibujadas, espera fuera de la vista y regresa
## (vía sencilla: nunca se cruzan dos de frente). Locomotoras + furgones,
## góndolas, tolvas y tanques en bloques; la composición cambia en cada viaje.
##
## Barato: todos los carros del mismo tipo van en UNA MultiMesh (5 draw calls
## para todos los trenes, con color por instancia); solo los carros cerca del
## jugador llevan cuerpo cinemático (AnimatableBody3D, capa 1): empujan carros y,
## a pie, te atropellan. Grupo `obstaculos_transito`: el tránsito (transito.gd)
## frena ante los carros del tren y ante la «pluma» de cada cruce a nivel
## mientras pasa el tren.
## Coordenadas REALES; cuelga de un nodo con position = -Ciudad.origen.

enum { LOCO, FURGON, GONDOLA, TOLVA, TANQUE }
const TIPOS := 5
## caja de colisión por tipo (ancho, alto sobre el riel)
const CAJA := [Vector2(3.1, 4.7), Vector2(3.1, 4.9), Vector2(3.1, 3.4), Vector2(3.2, 4.5), Vector2(3.0, 4.3)]

var transporte: TransporteVisible
var config: ConfigTrenCarga
var reloj := 0.0
## [{curva, cruces: [[s, Vector2 pos, Vector2 dir]], ciclo, t_viaje, largo_max}]
var recorridos: Array = []
var _raiz: Node3D
var _mmi: Array[MultiMeshInstance3D] = []
var _cuerpos: Array[AnimatableBody3D] = []
var _letreros: Array[Label3D] = []
var _composicion := {}          ## "rec|viaje" -> [[tipo, color], ...]
var _golpe := 0.0
var _max_carros := 0
## lo del tránsito, en coordenadas de ESCENA: [pos, adelante, media anchura, medio largo]
var _obst: Array = []
## Para pruebas: [{recorrido, sentido, frente: Vector2, carros, dist, velocidad}]
var visibles: Array = []


## Vías de OSM que usa algún recorrido (ahí no se estacionan carros del patio).
static func vias_ocupadas(ruta: String) -> Dictionary:
	var out := {}
	var d: Variant = _leer(ruta)
	if d is Dictionary:
		for r: Dictionary in d.get("recorridos", []):
			for o in r.get("vias", []):
				out[str(o)] = true
	return out


static func _leer(ruta: String) -> Variant:
	if not FileAccess.file_exists(ruta):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(ruta))


func _ready() -> void:
	if transporte == null or config == null:
		return
	if PerfilCelular.activo():
		config = config.duplicate() as ConfigTrenCarga
		config.radio_visible = config.cel_radio_visible
		config.max_carros = mini(config.max_carros, config.cel_max_carros)
		config.min_carros = mini(config.min_carros, config.max_carros)
		config.sombras = config.cel_sombras
	_max_carros = config.locomotoras + config.max_carros
	_cargar()
	add_to_group("obstaculos_transito")
	_raiz = Node3D.new()
	_raiz.name = "EnCoordenadasReales"
	add_child(_raiz)
	_raiz.position = -transporte.ciudad.origen
	transporte.ciudad.origen_movido.connect(func(_d: Vector3) -> void: _raiz.position = -transporte.ciudad.origen)
	var mallas := [_armar_locomotora(), _armar_furgon(), _armar_gondola(), _armar_tolva(), _armar_tanque()]
	for t in TIPOS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mallas[t]
		mm.instance_count = maxi(1, recorridos.size()) * _max_carros
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = ["Locomotoras", "Furgones", "Gondolas", "Tolvas", "Tanques"][t]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if config.sombras else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_raiz.add_child(mmi)
		_mmi.append(mmi)
	for lado: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "%s  %s %d" % [config.nombre_empresa, config.siglas, config.numero_base]
		l.font_size = 64
		l.pixel_size = 0.006
		l.modulate = config.color_franja
		l.outline_size = 0
		l.double_sided = false
		l.visibility_range_end = config.radio_letrero
		l.visible = false
		_raiz.add_child(l)
		l.set_meta("lado", lado)
		_letreros.append(l)
	print("TrenCarga: %d recorridos %s" % [recorridos.size(), str(recorridos.map(func(r: Dictionary) -> String: return "%.1f km, %d cruces" % [(r["curva"] as CurvaTransporte).largo / 1000.0, (r["cruces"] as Array).size()]))])


func _exit_tree() -> void:
	_cuerpos.clear()


func _cargar() -> void:
	var d: Variant = _leer(config.datos)
	if not d is Dictionary:
		push_warning("TrenCarga: no está %s (corre mapa/transporte/extraer_tren_carga.py)" % config.datos)
		return
	var radio := transporte.config.radio_ferrocarril - config.margen_radio
	var largo_max := config.locomotoras * config.largo_locomotora + config.max_carros * config.largo_carro \
		+ (config.locomotoras + config.max_carros) * config.hueco
	for r: Dictionary in d.get("recorridos", []):
		var raw: Array = r.get("p", [])
		var i0 := -1
		var i1 := -1
		for i in raw.size():
			if Vector2(float(raw[i][0]), float(raw[i][1])).length() < radio:
				if i0 < 0:
					i0 = i
				i1 = i
		if i0 < 0 or i1 - i0 < 2:
			continue
		var c := CurvaTransporte.desde(str(r.get("id", "")), raw.slice(i0, i1 + 1), [])
		var cruces := []
		for cr: Dictionary in r.get("cruces", []):
			var p := Vector2(float(cr["pos"][0]), float(cr["pos"][1]))
			var pr := c.proyectar(p)
			if pr.y < 15.0 and pr.x > 1.0 and pr.x < c.largo - 1.0:
				cruces.append([pr.x, c.punto(pr.x), c.direccion(pr.x)])
		var t_viaje := (c.largo + largo_max) / config.velocidad
		recorridos.append({"id": r.get("id", ""), "curva": c, "cruces": cruces, "t_viaje": t_viaje,
			"ciclo": 2.0 * (t_viaje + config.espera_punta), "largo_max": largo_max})


## Estado del tren de un recorrido en el tiempo t: [sentido (0 = no hay), u de la punta, viaje].
func estado(rec: Dictionary, t: float) -> Array:
	var ciclo: float = rec["ciclo"]
	var tt := t + config.fase * ciclo
	var tau := fposmod(tt, ciclo)
	var vuelta := floori(tt / ciclo) * 2
	var tv: float = rec["t_viaje"]
	if tau < tv:
		return [1, tau * config.velocidad, vuelta]
	tau -= tv + config.espera_punta
	if tau >= 0.0 and tau < tv:
		return [-1, tau * config.velocidad, vuelta + 1]
	return [0, 0.0, vuelta]


## Pruebas: mueve el reloj para que la punta del tren del recorrido `i` esté en
## s (distancia sobre la curva) yendo en `sentido`.
func poner_punta(i: int, s: float, sentido: int) -> void:
	var rec: Dictionary = recorridos[i]
	var c: CurvaTransporte = rec["curva"]
	var u := s if sentido > 0 else c.largo - s
	var tau := u / config.velocidad + (0.0 if sentido > 0 else float(rec["t_viaje"]) + config.espera_punta)
	reloj = tau - config.fase * float(rec["ciclo"])


## Carros del viaje: [[tipo, color], ...] (locomotoras primero). Bloques del
## mismo tipo, como los trenes unitarios reales; siempre los mismos por viaje.
func composicion(ir: int, viaje: int) -> Array:
	var clave := "%d|%d" % [ir, viaje]
	if _composicion.has(clave):
		return _composicion[clave]
	if _composicion.size() > 16:
		_composicion.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(clave)
	var out := []
	for i in config.locomotoras:
		out.append([LOCO, Color.WHITE])
	var n := rng.randi_range(config.min_carros, config.max_carros)
	while out.size() < config.locomotoras + n:
		var tipo := rng.randi_range(FURGON, TANQUE)
		var paleta: PackedColorArray = [config.colores_furgon, config.colores_furgon, config.colores_gondola, config.colores_tolva, config.colores_tanque][tipo]
		var base := paleta[rng.randi() % paleta.size()]
		for k in rng.randi_range(2, 7):
			if out.size() >= config.locomotoras + n:
				break
			var col := base if rng.randf() < 0.7 else paleta[rng.randi() % paleta.size()]
			out.append([tipo, col.darkened(rng.randf_range(0.0, 0.12))])
	_composicion[clave] = out
	return out


func _physics_process(delta: float) -> void:
	reloj += delta
	_golpe = maxf(0.0, _golpe - delta)
	if recorridos.is_empty() or transporte.jugador == null or not is_instance_valid(transporte.jugador):
		return
	var ciudad := transporte.ciudad
	var jr := ciudad.a_real(transporte.jugador.global_position)
	var j2 := Vector2(jr.x, jr.z)
	var cuenta: Array[int] = [0, 0, 0, 0, 0]
	var n_cuerpo := 0
	var letrero_en := Transform3D()
	var hay_letrero := false
	visibles.clear()
	_obst.clear()
	for ir in recorridos.size():
		var rec: Dictionary = recorridos[ir]
		var c: CurvaTransporte = rec["curva"]
		var est := estado(rec, reloj)
		var sentido: int = est[0]
		if sentido == 0:
			continue
		var u: float = est[1]
		var comp := composicion(ir, est[2])
		var largo_tren := 0.0
		for car: Array in comp:
			largo_tren += (config.largo_locomotora if car[0] == LOCO else config.largo_carro) + config.hueco
		# plumas: la punta a menos de aviso_cruce y la cola sin librar el cruce
		for cr: Array in rec["cruces"]:
			var uc: float = cr[0] if sentido > 0 else c.largo - float(cr[0])
			if uc < u + config.aviso_cruce and uc > u - largo_tren - config.despeje_cruce:
				var p: Vector2 = cr[1]
				var dd: Vector2 = cr[2]
				var y := Relieve.altura(p.x, p.y)
				_obst.append([ciudad.a_escena(Vector3(p.x, y, p.y)), Vector3(dd.x, 0, dd.y), config.media_ancho_pluma, config.medio_largo_pluma])
		var punta := c.punto(u if sentido > 0 else c.largo - u)
		if punta.distance_to(j2) > config.radio_visible + largo_tren:
			continue
		var atras := 0.0
		var dibujados := 0
		for k in comp.size():
			var tipo: int = comp[k][0]
			var largo := config.largo_locomotora if tipo == LOCO else config.largo_carro
			var uc := u - atras - largo * 0.5
			atras += largo + config.hueco
			if uc - largo * 0.5 < 0.0 or uc + largo * 0.5 > c.largo:
				continue   # fuera de las vías dibujadas
			var centro := c.punto(uc if sentido > 0 else c.largo - uc)
			var dist := centro.distance_to(j2)
			if dist > config.radio_visible or not Relieve.lista(centro.x, centro.y, 0.8):
				continue
			var xf := _transform(c, sentido, uc, largo)
			var mm := _mmi[tipo].multimesh
			if cuenta[tipo] >= mm.instance_count:
				continue
			mm.set_instance_transform(cuenta[tipo], xf)
			mm.set_instance_color(cuenta[tipo], comp[k][1])
			cuenta[tipo] += 1
			dibujados += 1
			if k == 0 and dist < config.radio_letrero:
				letrero_en = xf
				hay_letrero = true
			var esc := Transform3D(xf.basis, xf.origin - ciudad.origen)
			_obst.append([esc.origin, -xf.basis.z, CAJA[tipo].x * 0.5, largo * 0.5])
			if dist < config.radio_colision:
				var cuerpo := _cuerpo(n_cuerpo, tipo, largo)
				n_cuerpo += 1
				cuerpo.global_transform = esc
				if config.velocidad > config.velocidad_min_dano:
					_atropellar(cuerpo, largo, config.velocidad)
		if dibujados > 0:
			visibles.append({"recorrido": rec["id"], "sentido": sentido, "frente": punta, "carros": dibujados,
				"dist": punta.distance_to(j2), "velocidad": config.velocidad, "largo": largo_tren})
	for t in TIPOS:
		_mmi[t].multimesh.visible_instance_count = cuenta[t]
		_mmi[t].visible = cuenta[t] > 0
	for i in range(n_cuerpo, _cuerpos.size()):
		if _cuerpos[i].collision_layer != 0:
			_cuerpos[i].collision_layer = 0
	for l in _letreros:
		l.visible = hay_letrero
		if hay_letrero:
			var lado: float = l.get_meta("lado")
			var b := letrero_en.basis
			# en el costado del cofre, mirando hacia afuera
			l.transform = Transform3D(Basis(b.z * -lado, b.y, b.x * lado), letrero_en.origin + b.x * lado * 1.28 + b.y * 2.95 + b.z * 2.0)


## Cuerpo cinemático i del pool, con la caja del tipo.
func _cuerpo(i: int, tipo: int, largo: float) -> AnimatableBody3D:
	while _cuerpos.size() <= i:
		var cuerpo := AnimatableBody3D.new()
		cuerpo.sync_to_physics = false
		cuerpo.collision_mask = 0
		var forma := CollisionShape3D.new()
		forma.shape = BoxShape3D.new()
		cuerpo.add_child(forma)
		add_child(cuerpo)
		_cuerpos.append(cuerpo)
	var cu := _cuerpos[i]
	cu.collision_layer = 1
	var forma: CollisionShape3D = cu.get_child(0)
	var caja: BoxShape3D = forma.shape
	var tam := Vector3(CAJA[tipo].x, CAJA[tipo].y - 0.5, largo - 0.3)
	if caja.size != tam:
		caja.size = tam
		forma.position = Vector3(0, 0.5 + tam.y * 0.5, 0)
	return cu


## Transform REAL de un carro centrado en uc: los dos trucks sobre el riel.
func _transform(c: CurvaTransporte, sentido: int, uc: float, largo: float) -> Transform3D:
	var puntos: Array[Vector3] = []
	for k: float in [-0.36, 0.36]:
		var u := clampf(uc + k * largo, 0.0, c.largo)
		var p := c.punto(u if sentido > 0 else c.largo - u)
		puntos.append(Vector3(p.x, Relieve.altura(p.x, p.y) + config.alto_riel, p.y))
	var adelante := puntos[1] - puntos[0]
	if adelante.length_squared() < 0.0001:
		adelante = Vector3.FORWARD
	return Transform3D(Basis.looking_at(adelante.normalized(), Vector3.UP), (puntos[0] + puntos[1]) * 0.5)


func _atropellar(cuerpo: AnimatableBody3D, largo: float, vel: float) -> void:
	if _golpe > 0.0:
		return
	var j := transporte.jugador
	if not j.visible or not j.is_inside_tree():
		return
	var local := cuerpo.global_transform.affine_inverse() * j.global_position
	if absf(local.x) > 1.6 + 0.7 or absf(local.z) > largo * 0.5 + 0.8 or local.y < -0.8 or local.y > 4.6:
		return
	_golpe = 1.5
	var salud := ComponenteSalud.de(j)
	if salud:
		salud.danar(config.dano_atropello, cuerpo.global_position, self)
	var adelante := -cuerpo.global_basis.z
	var lado := cuerpo.global_basis.x * signf(local.x if absf(local.x) > 0.01 else 1.0)
	if "velocity" in j:
		j.set("velocity", adelante * vel * 0.6 + lado * config.empuje_atropello + Vector3.UP * 4.0)


## Para el tránsito (transito.gd, grupo `obstaculos_transito`): carros del tren
## y plumas bajadas, como obstáculos que no se rebasan ni se ignoran de frente.
func obstaculos_transito(lista: Array) -> void:
	for o: Array in _obst:
		lista.append([o[0], o[1], o[2], o[3], 3, null, false])


# ------------------------------------------------------------------ modelos
# Todos con el frente hacia -Z, el riel en y = 0 y el blanco en lo que se pinta
# con el color de la instancia (MultiMesh.use_colors × color por vértice).

const NEGRO := Color(0.09, 0.09, 0.09)
const ACERO := Color(0.32, 0.31, 0.3)


func _trucks(m: MallaTransporte, largo: float, ejes_por_truck: int) -> void:
	var b := Basis.IDENTITY
	var rueda := PackedVector2Array()
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		rueda.append(Vector2(cos(a), sin(a)) * 0.46)
	for zt: float in [-largo * 0.36, largo * 0.36]:
		var sep := 1.8 if ejes_por_truck == 2 else 1.6
		m.caja(Vector3(0, 0.62, zt), b, Vector3(2.5, 0.55, sep * (ejes_por_truck - 1) + 1.2), NEGRO)
		for e in ejes_por_truck:
			var ze := zt + (e - (ejes_por_truck - 1) * 0.5) * sep
			for x: float in [-1.0, 1.0]:
				var mr := [[Vector3(x * 0.62, 0.46, ze), Vector3(0, 0, 1), Vector3.UP], [Vector3(x * 0.78, 0.46, ze), Vector3(0, 0, 1), Vector3.UP]]
				m.extruir(mr, rueda, ACERO.darkened(0.3), true)
				m.tapa(mr[1] if x > 0 else mr[0], rueda, ACERO)


## Bastidor, enganches y escalerillas comunes a los carros de carga.
func _bastidor(m: MallaTransporte, L: float, alto: float) -> void:
	var b := Basis.IDENTITY
	m.caja(Vector3(0, 1.08, 0), b, Vector3(2.9, 0.32, L), NEGRO.lightened(0.04))
	for s: float in [-1.0, 1.0]:
		m.caja(Vector3(0, 0.95, s * (L * 0.5 + 0.35)), b, Vector3(0.35, 0.3, 0.7), NEGRO)   # enganche
		for x: float in [-1.0, 1.0]:
			m.caja(Vector3(x * 1.42, 1.25 + alto * 0.5, s * (L * 0.5 - 0.15)), b, Vector3(0.06, alto, 0.06), ACERO)   # escalerilla


func _armar_locomotora() -> ArrayMesh:
	var m := MallaTransporte.new()
	var b := Basis.IDENTITY
	var L := config.largo_locomotora
	var cuerpo := config.color_locomotora
	var franja := config.color_franja
	var vidrio := Color(0.08, 0.1, 0.12)
	_trucks(m, L * 0.9, 3)
	m.caja(Vector3(0, 1.3, 0), b, Vector3(3.1, 0.4, L - 0.2), config.color_chasis)
	m.caja(Vector3(0, 1.53, 0), b, Vector3(3.15, 0.07, L - 0.4), ACERO)          # pasillo
	m.caja(Vector3(0, 0.8, 0), b, Vector3(2.5, 0.9, 6.0), config.color_chasis)   # tanque de diésel
	for s: float in [-1.0, 1.0]:
		m.caja(Vector3(0, 0.95, s * (L * 0.5 - 0.05)), b, Vector3(3.0, 0.75, 0.25), franja)   # quitapiedras
		m.caja(Vector3(0, 0.95, s * (L * 0.5 + 0.3)), b, Vector3(0.35, 0.3, 0.6), NEGRO)
	var zc0 := -L * 0.5 + 1.3        # cabina
	var zc1 := -L * 0.5 + 4.7
	var zn0 := -L * 0.5 + 0.35       # nariz
	# cofre largo
	m.caja(Vector3(0, 2.95, (zc1 + L * 0.5 - 0.6) * 0.5), b, Vector3(2.45, 2.8, L * 0.5 - 0.6 - zc1), cuerpo, false)
	m.caja(Vector3(0, 4.38, (zc1 + L * 0.5 - 0.6) * 0.5), b, Vector3(2.3, 0.06, L * 0.5 - 0.6 - zc1), config.color_techo)
	# cabina y nariz
	m.caja(Vector3(0, 3.1, (zc0 + zc1) * 0.5), b, Vector3(3.0, 3.1, zc1 - zc0), cuerpo, false)
	m.caja(Vector3(0, 4.7, (zc0 + zc1) * 0.5), b, Vector3(3.05, 0.12, zc1 - zc0 + 0.1), config.color_techo)
	m.caja(Vector3(0, 2.35, (zn0 + zc0) * 0.5), b, Vector3(2.5, 1.6, zc0 - zn0), cuerpo, false)
	# franja crema todo a lo largo y en V en la nariz
	m.caja(Vector3(0, 2.45, (zc1 + L * 0.5 - 0.6) * 0.5), b, Vector3(2.47, 0.32, L * 0.5 - 0.6 - zc1 + 0.02), franja)
	m.caja(Vector3(0, 2.45, (zc0 + zc1) * 0.5), b, Vector3(3.02, 0.32, zc1 - zc0 + 0.02), franja)
	m.caja(Vector3(0, 2.45, (zn0 + zc0) * 0.5), b, Vector3(2.52, 0.32, zc0 - zn0 + 0.02), franja)
	for x: float in [-1.0, 1.0]:
		var bv := Basis(Vector3.BACK, deg_to_rad(28.0) * x)
		m.caja(Vector3(x * 0.55, 2.55, zn0 - 0.02), bv, Vector3(1.2, 0.22, 0.04), franja)
	# parabrisas, ventanas de la cabina y faros
	for x: float in [-1.0, 1.0]:
		m.caja(Vector3(x * 0.72, 3.95, zc0 - 0.02), b, Vector3(1.2, 0.75, 0.05), vidrio)
		m.caja(Vector3(x * 1.51, 3.85, (zc0 + zc1) * 0.5 - 0.3), b, Vector3(0.04, 0.8, 1.6), vidrio)
		m.caja(Vector3(x * 0.55, 1.75, -L * 0.5 + 0.2), b, Vector3(0.22, 0.22, 0.05), Color(1, 0.98, 0.85))
		m.caja(Vector3(x * 0.55, 1.75, L * 0.5 - 0.15), b, Vector3(0.22, 0.22, 0.05), Color(0.8, 0.12, 0.08))
	m.caja(Vector3(0, 3.35, zn0 - 0.03), b, Vector3(0.5, 0.22, 0.05), Color(1, 0.98, 0.85))
	m.caja(Vector3(0, 4.85, zc0 + 0.6), b, Vector3(1.2, 0.18, 0.5), NEGRO)          # tablero del número
	# rejillas del radiador, ventiladores y escape
	for x: float in [-1.0, 1.0]:
		m.caja(Vector3(x * 1.23, 3.6, L * 0.5 - 2.9), b, Vector3(0.04, 1.1, 3.8), NEGRO.lightened(0.1))
		for zz: float in [-L * 0.5 + 6.5, -L * 0.5 + 9.5, -L * 0.5 + 12.5]:
			m.caja(Vector3(x * 1.23, 2.95, zz), b, Vector3(0.03, 1.9, 1.1), cuerpo.darkened(0.25))   # puertas del cofre
	for zz: float in [L * 0.5 - 4.2, L * 0.5 - 2.0]:
		m.caja(Vector3(0, 4.48, zz), b, Vector3(1.5, 0.14, 1.5), NEGRO)
	m.caja(Vector3(0, 4.6, zc1 + 3.5), b, Vector3(0.45, 0.35, 0.9), NEGRO)
	# barandales del pasillo
	for x: float in [-1.0, 1.0]:
		m.caja(Vector3(x * 1.5, 2.45, (zc1 + L * 0.5) * 0.5), b, Vector3(0.05, 0.05, L * 0.5 - zc1 - 0.4), franja.darkened(0.1))
		for zz in [zc1 + 0.4, (zc1 + L * 0.5) * 0.5, L * 0.5 - 0.5]:
			m.caja(Vector3(x * 1.5, 2.0, zz), b, Vector3(0.05, 0.9, 0.05), franja.darkened(0.1))
	return m.a_malla()


func _armar_furgon() -> ArrayMesh:
	var m := MallaTransporte.new()
	var b := Basis.IDENTITY
	var L := config.largo_carro - 0.6
	_trucks(m, L, 2)
	_bastidor(m, L, 2.4)
	var cuerpo := Color(0.95, 0.95, 0.95)
	m.caja(Vector3(0, 3.05, 0), b, Vector3(3.0, 3.6, L), cuerpo, false)
	m.caja(Vector3(0, 4.9, 0), b, Vector3(2.9, 0.12, L - 0.2), cuerpo.darkened(0.15))
	var z := -L * 0.5 + 0.6
	while z < L * 0.5 - 0.4:
		if absf(z) > 2.0:
			for x: float in [-1.0, 1.0]:
				m.caja(Vector3(x * 1.52, 3.05, z), b, Vector3(0.05, 3.5, 0.1), cuerpo.darkened(0.18))   # costillas
		z += 1.2
	for x: float in [-1.0, 1.0]:
		m.caja(Vector3(x * 1.53, 2.95, 0), b, Vector3(0.06, 3.0, 3.4), cuerpo.darkened(0.3))   # puerta corrediza
		m.caja(Vector3(x * 1.56, 2.95, 0.3), b, Vector3(0.04, 2.9, 0.06), NEGRO)
		m.caja(Vector3(x * 1.55, 4.55, 0), b, Vector3(0.05, 0.1, 4.6), NEGRO)                  # riel de la puerta
	return m.a_malla()


func _armar_gondola() -> ArrayMesh:
	var m := MallaTransporte.new()
	var b := Basis.IDENTITY
	var L := config.largo_carro - 0.6
	_trucks(m, L, 2)
	_bastidor(m, L, 1.5)
	var cuerpo := Color(0.95, 0.95, 0.95)
	m.caja(Vector3(0, 1.35, 0), b, Vector3(3.0, 0.2, L), cuerpo.darkened(0.3))
	for x: float in [-1.0, 1.0]:
		m.caja(Vector3(x * 1.45, 2.35, 0), b, Vector3(0.12, 2.0, L), cuerpo, false)
		var z := -L * 0.5 + 0.8
		while z < L * 0.5 - 0.5:
			m.caja(Vector3(x * 1.53, 2.35, z), b, Vector3(0.06, 2.0, 0.14), cuerpo.darkened(0.2))
			z += 1.5
		m.caja(Vector3(0, 2.35, x * (L * 0.5 - 0.06)), b, Vector3(3.0, 2.0, 0.12), cuerpo)
	# carga (chatarra/grava): montón irregular un poco abajo del borde
	var carga := Color(0.32, 0.3, 0.28)
	for k in 5:
		var zz := -L * 0.4 + k * L * 0.2
		m.caja(Vector3(0, 2.6 + 0.15 * float(k % 2), zz), Basis(Vector3.UP, 0.08 * (k - 2)), Vector3(2.6, 0.8, L * 0.21), carga)
	return m.a_malla()


func _armar_tolva() -> ArrayMesh:
	var m := MallaTransporte.new()
	var b := Basis.IDENTITY
	var L := config.largo_carro - 0.6
	_trucks(m, L, 2)
	_bastidor(m, L, 2.6)
	var cuerpo := Color(0.95, 0.95, 0.95)
	var sec := PackedVector2Array([Vector2(-1.58, 1.9), Vector2(1.58, 1.9), Vector2(1.6, 3.9), Vector2(1.3, 4.4), Vector2(-1.3, 4.4), Vector2(-1.6, 3.9)])
	var mar := [[Vector3(0, 0, -L * 0.5 + 0.5), Vector3.RIGHT, Vector3.UP], [Vector3(0, 0, L * 0.5 - 0.5), Vector3.RIGHT, Vector3.UP]]
	m.extruir(mar, sec, cuerpo, true)
	m.tapa(mar[0], sec, cuerpo.darkened(0.1))
	m.tapa(mar[1], sec, cuerpo.darkened(0.1))
	# tolvas (embudos) abajo y escotillas arriba
	for zz: float in [-L * 0.28, 0.0, L * 0.28]:
		m.caja(Vector3(0, 1.55, zz), Basis(Vector3.RIGHT, 0.0), Vector3(2.4, 0.75, 3.2), cuerpo.darkened(0.15))
		m.caja(Vector3(0, 1.0, zz), b, Vector3(1.0, 0.5, 1.2), NEGRO.lightened(0.15))
		m.caja(Vector3(0, 4.47, zz), b, Vector3(0.7, 0.1, 2.6), cuerpo.darkened(0.25))
	var z := -L * 0.5 + 1.0
	while z < L * 0.5 - 0.8:
		for x: float in [-1.0, 1.0]:
			m.caja(Vector3(x * 1.6, 2.9, z), b, Vector3(0.05, 2.0, 0.1), cuerpo.darkened(0.15))
		z += 1.4
	return m.a_malla()


func _armar_tanque() -> ArrayMesh:
	var m := MallaTransporte.new()
	var b := Basis.IDENTITY
	var L := config.largo_carro - 0.6
	_trucks(m, L, 2)
	_bastidor(m, L, 1.2)
	var cuerpo := Color(0.95, 0.95, 0.95)
	var sec := PackedVector2Array()
	for k in 12:
		var a := TAU * (k + 0.5) / 12.0
		sec.append(Vector2(cos(a) * 1.45, 2.75 + sin(a) * 1.45))
	var mar := [[Vector3(0, 0, -L * 0.5 + 0.7), Vector3.RIGHT, Vector3.UP], [Vector3(0, 0, L * 0.5 - 0.7), Vector3.RIGHT, Vector3.UP]]
	m.extruir(mar, sec, cuerpo, true)
	m.tapa(mar[0], sec, cuerpo.darkened(0.08))
	m.tapa(mar[1], sec, cuerpo.darkened(0.08))
	m.caja(Vector3(0, 4.3, 0), b, Vector3(1.0, 0.35, 1.0), cuerpo.darkened(0.2))     # domo
	m.caja(Vector3(0, 4.55, 0), b, Vector3(2.0, 0.05, 1.8), ACERO)                    # plataforma
	for x: float in [-1.0, 1.0]:
		m.caja(Vector3(x * 1.46, 2.75, 0), b, Vector3(0.04, 0.35, L - 1.6), cuerpo.darkened(0.3))   # franja
	return m.a_malla()
