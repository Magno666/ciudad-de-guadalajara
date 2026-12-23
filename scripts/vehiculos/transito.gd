class_name Transito
extends Node3D
## Tránsito con IA: carros que circulan solos por las calles cerca del jugador.
##
## - Red de calles: RedCalles, armada con mapa/intermedio/c_I_J.json de los
##   cuadros que carga Ciudad (coordenadas reales; el recentrado no la toca).
## - Cada carro sigue una ruta (puntos reales sobre su carril derecho) que se
##   alarga sola: en cada cruce elige una salida al azar (no la de regreso y,
##   si se puede, no una calle cerrada). Las vueltas son curvas de Bézier.
## - Cerca del jugador (< radio_fisica) el carro es un VehicleBody3D completo
##   manejado con sus mandos (acelerador, volante, freno_mano: "pure pursuit"
##   hacia un punto adelante en la ruta). Más lejos va "en riel": sin física
##   (process apagado = fuera del espacio físico), se coloca sobre la ruta.
## - Frena según la ruta (curvas), los carros/peatones/jugador que tenga
##   enfrente y si el jugador lo choca (se queda parado unos segundos).
## - Pool: `cantidad` carros; aparecen lejos o fuera de la vista y se reciclan
##   al alejarse. Si el jugador se sube a uno, deja de ser del tránsito.
## Parámetros: ConfigTransito (escenas/vehiculos/config_transito.tres).

const ESCENA_CARRO := preload("res://escenas/vehiculos/Carro.tscn")
const LEJOS := Vector3(0, -5000, 0)  # (la Barranca baja ~560 m: bien abajo de todo)

@export var config: ConfigTransito

class IA:
	var carro: Carro
	var ruta := PackedVector2Array()   ## puntos reales del carril
	var vel := PackedFloat32Array()    ## m/s máximos al pasar por cada punto
	var i := 0                         ## tramo actual (ruta[i] -> ruta[i+1])
	var t := 0.0                       ## m recorridos dentro del tramo
	var arista := -1                   ## última arista agregada a la ruta
	var nodo_fin := Vector2i.ZERO      ## nodo al que llega la ruta
	var sin_salida := false
	var crucero := 1.0                 ## multiplica la velocidad de la calle
	var fisica := false
	var v := 0.0                       ## m/s (en riel; en física se mide)
	var golpe := 0.0                   ## s que le quedan parado tras un choque
	var atorado := 0.0                 ## s parado por un obstáculo
	var impaciente := 0.0              ## s ignorando a otros carros de tránsito
	var adelante := Vector3.FORWARD    ## hacia dónde va (horizontal, escena)
	var bloqueado := false             ## la ruta pide avanzar pero algo estorba
	var estorbo := ""                  ## qué lo frenó (depuración)
	var rebase := 0.0                  ## m a la izquierda de su carril (librando un estacionado)
	var rebase_obj := 0.0
	var reversa := 0.0                 ## s que le quedan en reversa (se atoró contra algo)
	var volante_reversa := 0.0
	var reversas := 0                  ## reversas seguidas sin lograr avanzar
	var fase := 0                      ## reparte los cálculos caros entre cuadros
	var v_obj := 0.0                   ## última velocidad objetivo calculada
	var u_ini := -1                    ## tramo de la ruta con vuelta en U (se hace en riel)
	var u_fin := -1
	var dy := 0.0                      ## m sobre/bajo el terreno (puente, deprimido); ver RedCalles.desnivel_en

var red: RedCalles
var golpes := 0                        ## choques del jugador contra el tránsito (prueba)
var robados := 0
var costo_us := 0.0                    ## µs promedio de este script por cuadro de física

var _activos: Array[IA] = []
var _libres: Array[IA] = []
var _ia_de := {}                       ## Carro -> IA
var _creados := 0
var _abandonados: Array[Carro] = []
var _faltan := {}                      ## cuadros sin JSON (reintentar)
var _reloj := 0.0
var _arranque := 0.0
var _azar := RandomNumberGenerator.new()
var _tam_cuadro := 250.0
var _cuadro := 0
@onready var _ciudad: Ciudad = get_parent().get_node("Ciudad")
@onready var _jugador: Node3D = get_parent().get_node("Jugador")
@onready var _peatones: Node = get_parent().get_node_or_null("Peatones")


func _ready() -> void:
	_azar.randomize()
	red = RedCalles.new(config.tipos_permitidos, config.ancho_minimo)
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	_tam_cuadro = float(cfg.get("tamano_cuadro_m", 250.0))
	_ciudad.cuadro_cargado.connect(func(k: Vector2i, _n: Node3D): _cargar(k))
	_ciudad.cuadro_descargado.connect(_descargar)
	for k in _ciudad.cuadros_actuales():
		_cargar(k)


func _cargar(k: Vector2i) -> void:
	if not red.agregar_cuadro(k):
		_faltan[k] = true


func _descargar(k: Vector2i) -> void:
	red.quitar_cuadro(k)
	_faltan.erase(k)


# ---------------------------------------------------------------- ciclo

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_cuadro += 1
	_arranque += delta
	_reloj += delta
	if _reloj >= config.intervalo_aparicion:
		_reloj = 0.0
		_mantener()
	var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
	var obst := _obstaculos()
	var yo := _jugador.global_position
	for k in range(_activos.size() - 1, -1, -1):
		var ia := _activos[k]
		var d := Vector2(ia.carro.global_position.x - yo.x, ia.carro.global_position.z - yo.z).length()
		var en_u := ia.i >= ia.u_ini and ia.i < ia.u_fin
		if ia.fisica and (d > config.radio_fisica + config.histeresis_fisica or en_u):
			_a_riel(ia, org)
		elif not ia.fisica and d < config.radio_fisica and not en_u:
			_a_fisica(ia)
		ia.golpe = maxf(ia.golpe - delta, 0.0)
		ia.impaciente = maxf(ia.impaciente - delta, 0.0)
		if ia.fisica:
			_manejar(ia, delta, obst, org)
		else:
			_riel(ia, delta, obst, org)
		_revisar_atoron(ia, delta, d)
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


## Cada `intervalo_aparicion`: recicla lejanos, pone los que falten, limpia.
func _mantener() -> void:
	for k in _faltan.keys():
		if red.agregar_cuadro(k):
			_faltan.erase(k)
	var yo := _jugador.global_position
	for k in range(_activos.size() - 1, -1, -1):
		var ia := _activos[k]
		var d := ia.carro.global_position.distance_to(yo)
		if d > config.radio_desaparicion * 1.3 or (d > config.radio_desaparicion and not _a_la_vista(ia.carro.global_position)):
			_liberar(ia)
	# Por índice: erase()/has()/find() de un objeto YA LIBERADO en un Array
	# tipado lee memoria liberada en las builds release (container_type_validate.h
	# solo lo revisa en debug) y truena el WASM ("function signature mismatch").
	for i in range(_abandonados.size() - 1, -1, -1):
		var c: Variant = _abandonados[i]
		if not is_instance_valid(c):
			_abandonados.remove_at(i)
		elif (c as Carro).conductor == null and (c as Carro).global_position.distance_to(yo) > config.radio_abandonados:
			_abandonados.remove_at(i)
			(c as Carro).queue_free()
	for _n in config.aparecen_por_vez:
		if _activos.size() >= config.cantidad or red.cantidad_aristas() == 0:
			break
		_aparecer()


# ---------------------------------------------------------------- pool

func _nuevo() -> IA:
	var ia := IA.new()
	var c: Carro = ESCENA_CARRO.instantiate()
	if not config.modelos.is_empty():
		c.modelo = config.modelos[_azar.randi() % config.modelos.size()]
	c.name = "Transito%d" % _creados
	add_child(c)
	c.contact_monitor = true
	c.max_contacts_reported = 2
	c.body_entered.connect(_al_chocar.bind(c))
	c.conductor_subio.connect(_al_subir.bind(c))
	ia.carro = c
	ia.fase = _creados
	_ia_de[c] = ia
	_creados += 1
	return ia


func _liberar(ia: IA) -> void:
	_activos.erase(ia)
	var c := ia.carro
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c.visible = false
	c.remove_from_group("vehiculos")
	c.global_position = LEJOS
	_libres.append(ia)


func _aparecer() -> void:
	var yo := _jugador.global_position
	var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
	var r_min := config.radio_aparicion_inicio if _arranque < 4.0 else config.radio_aparicion_min
	for _intento in 16:
		var id := red.arista_al_azar(_azar)
		if id < 0:
			return
		var e: Dictionary = red.aristas[id]
		if e.has("y"):
			continue  # no aparecen sobre un puente ni en un deprimido (llegan por la rampa)
		var al_reves := _azar.randf() < 0.5
		var desde: Vector2i = e.b if al_reves else e.a
		var a := red.pos(desde)
		var b := red.pos(red.otra_punta(id, desde))
		var dir := (b - a).normalized()
		var p := a.lerp(b, _azar.randf_range(0.25, 0.75)) + Vector2(-dir.y, dir.x) * _carril(float(e.w))
		var p3 := _pose_riel(Vector3(dir.x, 0, dir.y), p, org).origin
		var d := Vector2(p3.x - yo.x, p3.z - yo.z).length()
		if d < r_min or d > config.radio_aparicion_max:
			continue
		if d < config.distancia_oculta and _a_la_vista(p3):
			continue
		if not _lugar_libre(p3):
			continue
		var ia: IA = _libres.pop_back() if not _libres.is_empty() else _nuevo()
		ia.crucero = 1.0 + _azar.randf_range(-config.variacion_velocidad, config.variacion_velocidad)
		_iniciar_ruta(ia, id, desde, p)
		var c := ia.carro
		c.add_to_group("vehiculos")
		c.visible = true
		c.acelerador = 0.0
		c.volante = 0.0
		c.freno_mano = false
		c.pintura = Color(0, 0, 0, 0)
		c._pintar()
		ia.golpe = 0.0
		ia.atorado = 0.0
		ia.impaciente = 0.0
		ia.adelante = Vector3(dir.x, 0, dir.y)
		ia.v = ia.vel[1] * 0.7
		ia.v_obj = ia.v
		ia.dy = 0.0
		c.global_transform = _pose_riel(ia.adelante, p, org)
		_activos.append(ia)
		ia.fisica = false
		if d < config.radio_fisica:
			_a_fisica(ia)
		else:
			c.process_mode = Node.PROCESS_MODE_DISABLED
		return


func _lugar_libre(p: Vector3) -> bool:
	var s2 := config.separacion_aparicion * config.separacion_aparicion
	for v in get_tree().get_nodes_in_group("vehiculos"):
		if (v as Node3D).global_position.distance_squared_to(p) < s2:
			return false
	return _jugador.global_position.distance_squared_to(p) > s2


func _a_la_vista(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3.UP)


## Quita la física (y el proceso) al carro y lo deja sobre la ruta.
func _a_riel(ia: IA, org: Vector2) -> void:
	if not ia.fisica:
		return
	ia.fisica = false
	var pos := ia.carro.global_position
	_proyectar(ia, Vector2(pos.x, pos.z) + org, true)
	# altura sobre el terreno con la que va (puente / deprimido: la sigue en riel)
	ia.dy = pos.y + _ciudad.origen.y - Relieve.altura(pos.x + org.x, pos.z + org.y) - config.altura_riel
	ia.v = maxf(ia.carro.velocidad_kmh / 3.6, 0.0)
	ia.carro.process_mode = Node.PROCESS_MODE_DISABLED


func _a_fisica(ia: IA) -> void:
	if ia.fisica:
		return
	ia.fisica = true
	var c := ia.carro
	c.process_mode = Node.PROCESS_MODE_INHERIT
	c.linear_velocity = ia.adelante * ia.v
	c.angular_velocity = Vector3.ZERO
	c.sleeping = false


# ---------------------------------------------------------------- rutas

func _carril(ancho: float) -> float:
	return clampf(ancho * config.carril_fraccion, config.carril_min, config.carril_max)


func _vel_tipo(tipo: String) -> float:
	return float(config.velocidad_por_tipo.get(tipo, config.velocidad_default)) / 3.6


## m antes del nodo donde termina el carril recto (empieza la vuelta).
func _recorte(k: Vector2i, largo: float) -> float:
	var r := config.recorte_curva
	if red.grado(k) >= 3:
		r = red.media_anchura(k) + config.margen_cruce
	return minf(r, largo * 0.45)


## Ruta nueva sobre la arista `id` saliendo de `desde`, empezando en `p` (real).
func _iniciar_ruta(ia: IA, id: int, desde: Vector2i, p: Vector2) -> void:
	var e: Dictionary = red.aristas[id]
	var fin := red.otra_punta(id, desde)
	var a := red.pos(desde)
	var b := red.pos(fin)
	var dir := (b - a).normalized()
	var lado := Vector2(-dir.y, dir.x) * _carril(float(e.w))
	var hasta := b - dir * _recorte(fin, float(e.largo)) + lado
	# que el inicio no quede después del final del carril
	var s := clampf((p - a - lado).dot(dir), 0.0, maxf((hasta - lado - a).dot(dir) - 0.5, 0.0))
	ia.ruta = PackedVector2Array([a + dir * s + lado, hasta])
	var v := _vel_tipo(e.t) * ia.crucero
	ia.vel = PackedFloat32Array([v, v])
	ia.i = 0
	ia.t = 0.0
	ia.arista = id
	ia.nodo_fin = fin
	ia.sin_salida = false
	ia.u_ini = -1
	ia.u_fin = -1
	while _restante(ia) < config.horizonte_ruta and _extender(ia):
		pass


## Agrega la siguiente arista (salida al azar del nodo final). false si no hay.
func _extender(ia: IA) -> bool:
	var n := ia.nodo_fin
	if ia.sin_salida:
		return false
	var opciones: Array[int] = []
	var buenas: Array[int] = []
	if red.nodos.has(n):
		for id: int in red.nodos[n].ar:
			if id == ia.arista:
				continue
			opciones.append(id)
			if red.grado(red.otra_punta(id, n)) >= 2:
				buenas.append(id)
	if opciones.is_empty():
		if red.aristas.has(ia.arista) and red.nodos.has(n):
			_vuelta_en_u(ia, n)
			return true
		ia.sin_salida = true
		ia.vel[ia.vel.size() - 1] = 0.0
		return false
	var lista := buenas if not buenas.is_empty() else opciones
	_agregar_arista(ia, lista[_azar.randi() % lista.size()], n)
	return true


## Calle cerrada: media vuelta cerrada al final y de regreso por la misma
## calle. El carro no cabe con física (radio de giro ~4.5 m), así que esa
## parte de la ruta (u_ini..u_fin) la hace en riel aunque esté cerca.
func _vuelta_en_u(ia: IA, n: Vector2i) -> void:
	var ult := ia.ruta.size() - 1
	var e_in := ia.ruta[ult]
	var d := (e_in - ia.ruta[ult - 1]).normalized()
	var der := Vector2(-d.y, d.x)
	var off := _carril(float(red.aristas[ia.arista].w))
	var q := e_in - der * off   # centro de la media vuelta, sobre el eje de la calle
	var v_u := config.velocidad_vuelta / 3.6 * 0.5
	ia.vel[ult] = minf(ia.vel[ult], v_u)
	ia.u_ini = ult
	for k in range(1, 6):
		var a := PI * k / 6.0
		ia.ruta.append(q + der * off * cos(a) + d * off * 1.2 * sin(a))
		ia.vel.append(v_u)
	_agregar_arista(ia, ia.arista, n, true)
	ia.u_fin = ia.u_ini + 6


func _agregar_arista(ia: IA, id: int, n: Vector2i, sin_curva := false) -> void:
	var e: Dictionary = red.aristas[id]
	var m := red.otra_punta(id, n)
	var pn := red.pos(n)
	var pm := red.pos(m)
	var d_out := (pm - pn).normalized()
	var lado := Vector2(-d_out.y, d_out.x) * _carril(float(e.w))
	var largo := float(e.largo)
	var ini := pn + d_out * _recorte(n, largo) + lado
	var fin := pm - d_out * _recorte(m, largo) + lado
	var v_e := _vel_tipo(e.t) * ia.crucero
	var ult := ia.ruta.size() - 1
	var e_in := ia.ruta[ult]
	var d_in := (e_in - ia.ruta[ult - 1]).normalized()
	var ang := absf(d_in.angle_to(d_out))
	if ang > deg_to_rad(12.0) and not sin_curva:
		# control de la Bézier: donde se cruzan los dos carriles
		var c := (e_in + ini) * 0.5
		var den := d_in.cross(d_out)
		if absf(den) > 0.05:
			var s := (ini - e_in).cross(d_out) / den
			if s > 0.0 and s < e_in.distance_to(ini) * 2.0:
				c = e_in + d_in * s
		var v_c := lerpf(minf(ia.vel[ult], v_e), config.velocidad_vuelta / 3.6 * ia.crucero, clampf(ang / (PI * 0.5), 0.0, 1.0))
		if ang > PI * 0.5:
			v_c = config.velocidad_vuelta / 3.6 * 0.8
		for f: float in [0.25, 0.5, 0.75]:
			var q := e_in.lerp(c, f).lerp(c.lerp(ini, f), f)
			ia.ruta.append(q)
			ia.vel.append(v_c)
	ia.ruta.append(ini)
	ia.vel.append(v_e)
	ia.ruta.append(fin)
	ia.vel.append(v_e)
	ia.arista = id
	ia.nodo_fin = m


## m de ruta que le quedan por delante.
func _restante(ia: IA) -> float:
	var r := -ia.t
	for j in range(ia.i, ia.ruta.size() - 1):
		r += ia.ruta[j].distance_to(ia.ruta[j + 1])
	return r


## Punto de la ruta `dist` m adelante de donde va.
func _punto_adelante(ia: IA, dist: float) -> Vector2:
	var resto := dist + ia.t
	for j in range(ia.i, ia.ruta.size() - 1):
		var l := ia.ruta[j].distance_to(ia.ruta[j + 1])
		if resto <= l and l > 0.001:
			return ia.ruta[j].lerp(ia.ruta[j + 1], resto / l)
		resto -= l
	return ia.ruta[ia.ruta.size() - 1]


## Actualiza i/t con la proyección de `p` sobre la ruta; devuelve el desvío (m).
## `buscar`: busca el tramo más cercano en toda la ruta (no solo hacia adelante).
func _proyectar(ia: IA, p: Vector2, buscar := false) -> float:
	if buscar:
		var mejor := INF
		for j in ia.ruta.size() - 1:
			var dd := Geometry2D.get_closest_point_to_segment(p, ia.ruta[j], ia.ruta[j + 1]).distance_to(p)
			if dd < mejor:
				mejor = dd
				ia.i = j
	while ia.i < ia.ruta.size() - 2:
		var a := ia.ruta[ia.i]
		var ab := ia.ruta[ia.i + 1] - a
		var l := ab.length()
		if l < 0.001 or (p - a).dot(ab) / l >= l:
			ia.i += 1
		else:
			break
	var a2 := ia.ruta[ia.i]
	var ab2 := ia.ruta[ia.i + 1] - a2
	var l2 := ab2.length()
	ia.t = clampf((p - a2).dot(ab2) / l2, 0.0, l2) if l2 > 0.001 else 0.0
	_recortar(ia)
	return Geometry2D.get_closest_point_to_segment(p, ia.ruta[ia.i], ia.ruta[ia.i + 1]).distance_to(p)


## Tira los puntos que ya quedaron atrás.
func _recortar(ia: IA) -> void:
	if ia.i < 8:
		return
	ia.ruta = ia.ruta.slice(ia.i)
	ia.vel = ia.vel.slice(ia.i)
	ia.u_ini -= ia.i
	ia.u_fin -= ia.i
	ia.i = 0


## Se salió mucho del carril (lo chocaron): ruta nueva desde la calle más cercana.
func _replanear(ia: IA, p: Vector2) -> void:
	var r := red.arista_cercana(p, _tam_cuadro)
	if r[0] < 0:
		return
	var id: int = r[0]
	var e: Dictionary = red.aristas[id]
	# el sentido que más se parezca a hacia dónde apunta el carro
	var ab := red.pos(e.b) - red.pos(e.a)
	var fwd := Vector2(-ia.carro.global_basis.z.x, -ia.carro.global_basis.z.z)
	var desde: Vector2i = e.a if ab.dot(fwd) >= 0.0 else e.b
	_iniciar_ruta(ia, id, desde, p)


# ---------------------------------------------------------------- manejar

## Con física: mandos del carro hacia un punto adelante de la ruta.
func _manejar(ia: IA, delta: float, obst: Array, org: Vector2) -> void:
	var c := ia.carro
	var pos := c.global_position
	var p := Vector2(pos.x, pos.z) + org
	if _proyectar(ia, p) > config.desvio_max and ia.golpe <= 0.0:
		_replanear(ia, p)
	if _toca(ia, 4):
		while _restante(ia) < config.horizonte_ruta and _extender(ia):
			pass
	var v := c.velocidad_kmh / 3.6
	ia.v = v
	if ia.reversa > 0.0:
		ia.reversa -= delta
		c.acelerador = -0.6
		c.volante = ia.volante_reversa
		c.freno_mano = false
		return
	var mira := config.mirada_base + config.mirada_por_velocidad * absf(v)
	var obj := _punto_adelante(ia, mira)
	ia.rebase = move_toward(ia.rebase, ia.rebase_obj, config.rapidez_rebase * delta)
	if absf(ia.rebase) > 0.01:
		var tan := (obj - _punto_adelante(ia, mira - 1.0)).normalized()
		obj += Vector2(tan.y, -tan.x) * ia.rebase   # izquierda de la ruta
	var obj3 := Vector3(obj.x - org.x, pos.y, obj.y - org.y)
	var local := c.global_transform.affine_inverse() * obj3
	var alfa := atan2(local.x, -local.z)
	var curva := 2.0 * sin(alfa) / maxf(Vector2(local.x, local.z).length(), 1.0)
	var rueda := atan(c._entre_ejes * curva)
	var cc := c.config
	var tope := deg_to_rad(cc.giro_max_bajo)
	if absf(v) > 1.0:
		tope = clampf(atan(c._entre_ejes * cc.aceleracion_lateral_max / (v * v)), deg_to_rad(cc.giro_min), tope)
	c.volante = clampf(rueda / tope, -1.0, 1.0)
	var hacia := (obj3 - pos).slide(Vector3.UP)
	ia.adelante = hacia.normalized() if hacia.length_squared() > 0.01 else (-c.global_basis.z).slide(Vector3.UP).normalized()
	if _toca(ia, config.cada_cuadros_fisica):
		ia.v_obj = _vel_objetivo(ia, obst, pos)
	var v_obj := ia.v_obj
	if ia.golpe > 0.0:
		v_obj = 0.0
	if v_obj < 0.3 and v < 1.0:
		c.acelerador = 0.0
		c.freno_mano = true
	else:
		c.freno_mano = false
		var acel := clampf(config.ganancia_acelerador * (v_obj - v), -1.0, 1.0)
		if v < 0.5 and acel < 0.0:
			acel = 0.0   # no meter reversa
		c.acelerador = acel
	ia.v = v


## ¿Le toca a este carro el cálculo que se hace cada `cada` cuadros?
func _toca(ia: IA, cada: int) -> bool:
	return cada <= 1 or (_cuadro + ia.fase) % cada == 0


## Sin física: avanza sobre la ruta como en riel.
func _riel(ia: IA, delta: float, obst: Array, org: Vector2) -> void:
	if _toca(ia, 4):
		while _restante(ia) < config.horizonte_ruta and _extender(ia):
			pass
	var c := ia.carro
	if _toca(ia, config.cada_cuadros_riel):
		ia.v_obj = _vel_objetivo(ia, obst, c.global_position)
	var v_obj := ia.v_obj
	if ia.golpe > 0.0:
		v_obj = 0.0   # (Caos: frenó por una explosión o balacera)
	var a := config.aceleracion_riel if v_obj > ia.v else config.desaceleracion * 1.5
	ia.v = move_toward(ia.v, v_obj, a * delta)
	ia.t += ia.v * delta
	while true:
		var l := ia.ruta[ia.i].distance_to(ia.ruta[ia.i + 1])
		if ia.t < l:
			break
		if ia.i >= ia.ruta.size() - 2:
			ia.t = l
			ia.v = 0.0
			break
		ia.t -= l
		ia.i += 1
	_recortar(ia)
	var a2 := ia.ruta[ia.i]
	var b2 := ia.ruta[ia.i + 1]
	var l2 := a2.distance_to(b2)
	var p := a2.lerp(b2, ia.t / l2) if l2 > 0.001 else a2
	var mira := _punto_adelante(ia, 3.0) - p
	if mira.length_squared() > 0.01:
		ia.adelante = Vector3(mira.x, 0, mira.y).normalized()
	ia.rebase = move_toward(ia.rebase, ia.rebase_obj, config.rapidez_rebase * delta)
	p += Vector2(ia.adelante.z, -ia.adelante.x) * ia.rebase
	# puente / deprimido: sigue la altura de la arista a desnivel en la que va
	var dn := red.desnivel_en(p, Vector2(ia.adelante.x, ia.adelante.z), ia.dy, _tam_cuadro)
	var id_dn: int = dn[0]
	if id_dn >= 0:
		ia.dy = dn[1]
	elif absf(ia.dy) < 1.5:
		ia.dy = 0.0
	c.global_transform = _pose_riel(ia.adelante, p, org, id_dn)


## Pose de un carro "en riel" en la posición real p: a altura_riel sobre el
## terreno (relieve, docs/relieve.md) y cabeceando con la pendiente de la calle
## (alturas bajo los ejes, ±1.4 m; sin relieve queda plano como antes).
## `id_dn`: arista a desnivel en la que va (suma su dy: puente, rampa, deprimido).
func _pose_riel(adelante: Vector3, p: Vector2, org: Vector2, id_dn := -1) -> Transform3D:
	var f := Vector2(adelante.x, adelante.z) * 1.4
	var h_ad := Relieve.altura(p.x + f.x, p.y + f.y)
	var h_at := Relieve.altura(p.x - f.x, p.y - f.y)
	if id_dn >= 0:
		h_ad += red.dy_arista(id_dn, p + f)
		h_at += red.dy_arista(id_dn, p - f)
	var frente := Vector3(adelante.x, (h_ad - h_at) / 2.8, adelante.z)
	var y := (h_ad + h_at) * 0.5 - _ciudad.origen.y + config.altura_riel
	return Transform3D(Basis.looking_at(frente, Vector3.UP), Vector3(p.x - org.x, y, p.y - org.y))


## m/s a los que quiere ir: lo que permite la ruta (curvas, fin de calle) y lo
## que permiten los obstáculos de enfrente.
func _vel_objetivo(ia: IA, obst: Array, pos: Vector3) -> float:
	var dec2 := 2.0 * config.desaceleracion
	var mejor := INF
	var d := -ia.t
	for j in range(ia.i + 1, ia.ruta.size()):
		d += ia.ruta[j - 1].distance_to(ia.ruta[j])
		mejor = minf(mejor, sqrt(ia.vel[j] * ia.vel[j] + dec2 * maxf(d, 0.0)))
		if d > 90.0:
			break
	var ruta_v := mejor
	var f := ia.adelante
	var der := f.cross(Vector3.UP)
	var mx := ia.carro.mitad
	var alcance := config.deteccion + mx.z
	ia.rebase_obj = 0.0
	for o: Array in obst:
		if o[5] == ia:
			continue
		var tipo: int = o[4]
		if tipo == 0 and ia.impaciente > 0.0:
			continue
		if tipo == 2 and not ia.fisica:
			continue   # los peatones viven cerca del jugador; en riel no hay
		var rel: Vector3 = o[0] - pos
		var adel := rel.x * f.x + rel.z * f.z
		if adel > alcance or adel < -mx.z - o[3]:
			continue
		var lat_s := rel.x * der.x + rel.z * der.z
		var lat := absf(lat_s)
		var ofw: Vector3 = o[1]
		var cos_ := absf(ofw.dot(f))
		var o_ancho: float = o[2] * cos_ + o[3] * (1.0 - cos_)
		var o_largo: float = o[3] * cos_ + o[2] * (1.0 - cos_)
		var libre := mx.x + o_ancho + config.margen_lateral
		if tipo == 1 and o[6]:
			# carro estacionado: lo libra haciéndose a un lado si alcanza
			# (en coordenadas del carril: + = derecha; el carro va en -rebase)
			var x_o := lat_s - ia.rebase
			var por_izq := x_o - libre      # pasar por su izquierda
			var por_der := x_o + libre      # o por su derecha (poco: está la banqueta)
			if absf(x_o) >= libre:
				continue
			if por_izq >= -config.rebase_max:
				ia.rebase_obj = maxf(ia.rebase_obj, -por_izq)
				continue
			if por_der <= config.rebase_der_max:
				ia.rebase_obj = minf(ia.rebase_obj, -por_der)
				continue
		if adel <= 0.0 or lat > libre:
			continue
		var hueco := adel - mx.z - o_largo
		if tipo < 2 and ofw.dot(f) < -0.3 and hueco > 1.0:
			continue   # viene de frente por su carril: no esperarlo (evita trabarse)
		var deja := config.hueco_peaton if tipo == 2 else config.hueco_min
		var v_o := sqrt(dec2 * maxf(hueco - deja, 0.0))
		if v_o < mejor:
			mejor = v_o
			ia.estorbo = "tipo%d hueco=%.1f lat=%.1f" % [tipo, hueco, lat]
	ia.bloqueado = ruta_v > 1.0 and mejor < 0.5
	return mejor


## Lo que hay en la calle: [pos, adelante, media anchura, medio largo, tipo, ia, quieto]
## tipo 0 = carro de tránsito, 1 = otro carro, 2 = peatón o jugador a pie,
## 3 = barrera (tren de carga y plumas de cruce a nivel, grupo
## `obstaculos_transito`: no se rebasa ni se ignora de frente).
func _obstaculos() -> Array:
	var lista: Array = []
	for n in get_tree().get_nodes_in_group("obstaculos_transito"):
		n.obstaculos_transito(lista)
	for ia in _activos:
		lista.append([ia.carro.global_position, ia.adelante, ia.carro.mitad.x, ia.carro.mitad.z, 0, ia, false])
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or _ia_de.has(c):
			continue
		var f := (-c.global_basis.z).slide(Vector3.UP).normalized()
		var quieto := c.conductor == null and c.linear_velocity.length_squared() < 0.25
		lista.append([c.global_position, f, c.mitad.x, c.mitad.z, 1, null, quieto])
	if _jugador.visible:
		lista.append([_jugador.global_position, Vector3.FORWARD, config.radio_peaton, config.radio_peaton, 2, null, false])
	if _peatones and "personas" in _peatones:
		for p: Dictionary in _peatones.personas:
			lista.append([p.pos, Vector3.FORWARD, config.radio_peaton, config.radio_peaton, 2, null, false])
	return lista


## Parado mucho tiempo por algo que estorba: se impacienta (ignora a otros
## carros de tránsito un rato) o, si nadie lo ve, se recicla.
func _revisar_atoron(ia: IA, delta: float, d: float) -> void:
	var parado := absf(ia.v) < 0.5
	if parado and ia.golpe <= 0.0 and ia.reversa <= 0.0:
		ia.atorado += delta
	else:
		ia.atorado = 0.0
		if absf(ia.v) > 4.0:
			ia.reversas = 0
	# empuja y no avanza (contra una guarnición o pared): reversa y volver a planear
	var empuja := ia.fisica and not ia.bloqueado and not ia.sin_salida and ia.carro.acelerador > 0.3
	if empuja and ia.atorado > config.segundos_atorado * 0.25:
		ia.atorado = 0.0
		if ia.reversas >= 1:
			# ya se echó en reversa y volvió a atorarse (banquetas encimadas en
			# el mapa, p. ej.): este pedazo lo pasa en riel
			ia.reversas = 0
			ia.u_ini = ia.i
			ia.u_fin = ia.i + 2
			return
		ia.reversas += 1
		ia.reversa = config.segundos_reversa
		ia.volante_reversa = -ia.carro.volante
		return
	if ia.atorado < config.segundos_atorado:
		return
	ia.atorado = 0.0
	if d > config.radio_aparicion_min * 0.5 and not _a_la_vista(ia.carro.global_position):
		_liberar(ia)
	elif ia.bloqueado:
		ia.impaciente = config.segundos_impaciente


# ---------------------------------------------------------------- jugador

func _al_chocar(cuerpo: Node, c: Carro) -> void:
	var ia: IA = _ia_de.get(c)
	if ia == null or not ia in _activos:
		return
	var del_jugador := cuerpo is Jugador or (cuerpo is Carro and (cuerpo as Carro).conductor != null)
	if not del_jugador:
		return
	var v_otro := Vector3.ZERO
	if cuerpo is RigidBody3D:
		v_otro = (cuerpo as RigidBody3D).linear_velocity
	elif cuerpo is CharacterBody3D:
		v_otro = (cuerpo as CharacterBody3D).velocity
	if (c.linear_velocity - v_otro).length() >= config.velocidad_golpe or cuerpo is Carro:
		if ia.golpe <= 0.0:
			golpes += 1
		ia.golpe = config.segundos_golpe


## El jugador se subió a un carro del tránsito: el "conductor" se esfuma y el
## carro ya es del jugador (se borra cuando lo deje lejos).
func _al_subir(_quien: Node3D, c: Carro) -> void:
	if _soltar(c):
		robados += 1


## El carro deja de ser del tránsito (robado, abandonado, descompuesto): sale
## del pool, con física, y se borra cuando quede lejos del jugador.
func _soltar(c: Carro) -> bool:
	var ia: IA = _ia_de.get(c)
	if ia == null:
		return false
	_activos.erase(ia)
	_libres.erase(ia)
	_ia_de.erase(c)
	_creados -= 1
	c.contact_monitor = false
	c.process_mode = Node.PROCESS_MODE_INHERIT
	_abandonados.append(c)
	return true


# ---------------------------------------------------------------- caos
# Hooks para scripts/caos/caos.gd.

## Explosión o balacera en `pos`: los carros a menos de `radio` frenan y se
## quedan parados `segundos`; los que tienen física a menos de `radio_abandonar`
## se abandonan con probabilidad `prob` (el conductor sale corriendo: lo pone
## Caos como peatón). Devuelve los abandonados.
func alarmar(pos: Vector3, radio: float, segundos: float, prob: float, radio_abandonar: float) -> Array[Carro]:
	var fuera: Array[Carro] = []
	for k in range(_activos.size() - 1, -1, -1):
		var ia := _activos[k]
		var c := ia.carro
		var d := c.global_position.distance_to(pos)
		if d > radio:
			continue
		ia.golpe = maxf(ia.golpe, segundos)
		if ia.fisica and d < radio_abandonar and _azar.randf() < prob and _soltar(c):
			c.acelerador = 0.0
			c.volante = 0.0
			c.freno_mano = true
			fuera.append(c)
	return fuera


## Caos: el carro se descompuso (vida 0, va a explotar). Ya no es del tránsito.
func carro_descompuesto(c: Carro) -> void:
	_soltar(c)


# ---------------------------------------------------------------- consulta

## Para pruebas / depuración.
func estadisticas() -> Dictionary:
	var fis := 0
	var suma := 0.0
	var vmax := 0.0
	var parados := 0
	for ia in _activos:
		if ia.fisica:
			fis += 1
		var v := absf(ia.v)
		suma += v
		vmax = maxf(vmax, v)
		if v < 0.5:
			parados += 1
	return {"activos": _activos.size(), "fisica": fis, "riel": _activos.size() - fis, "creados": _creados,
		"v_media_kmh": suma / maxf(_activos.size(), 1) * 3.6, "v_max_kmh": vmax * 3.6, "parados": parados,
		"golpes": golpes, "robados": robados, "aristas": red.cantidad_aristas(), "costo_us": costo_us}


func activos() -> Array[IA]:
	return _activos
