class_name AparicionSegura
extends Node
## Aparición segura del jugador y desatorador (lo crea Mundo como «AparicionSegura»).
##
## - `colocar(pos)`: para reaparecer (muerte, guarida, teletransporte). Espera a
##   que el cuadro del punto esté en el árbol CON su colisión (en la web llega
##   por HTTP: antes el jugador quedaba donde caía el punto, muchas veces dentro
##   de un edificio que aparecía después), y busca el punto de banqueta libre más
##   cercano validado con la física: piso de verdad bajo los pies, la cápsula no
##   se empalma con nada, no está encerrado (rayos) y puede dar un paso.
## - Desatorador: si el jugador queda encerrado/empalmado unos segundos, bajo el
##   terreno, o queriendo caminar sin avanzar y sin salida, lo saca a la calle.
## - Botón «Desatorarme» en el menú de pausa (Opciones).
## Parámetros: recursos/fisica/config_aparicion.tres. Ver docs/colisiones.md.

signal colocado(posicion: Vector3, motivo: String)

const RUTA_CONFIG := "res://recursos/fisica/config_aparicion.tres"

@export var config: ConfigAparicion
var ciudad: Ciudad
var jugador: Jugador

## Medición (pruebas): veces que el desatorador sacó al jugador, y el último motivo.
var rescates := 0
var ultimo_motivo := ""
## Medición (pruebas): cuántos puntos revisó la última búsqueda y por qué se
## descartaron ({"sin piso": n, "empalmado": n, "encerrado": n, "sin pasos": n}).
var revisados := 0
var descartes := {}

var _ocupado := false
var _reloj := 0.0
var _t_encerrado := 0.0
var _t_sin_avanzar := 0.0
var _ventana := Vector3.ZERO
var _capsula: CapsuleShape3D
var _capsula_chica: CapsuleShape3D
var _alto_centro := 0.9
var _aviso: Label
var _aviso_t := 0.0


func _ready() -> void:
	if config == null:
		config = load(RUTA_CONFIG) as ConfigAparicion
	if ciudad == null or jugador == null:
		push_warning("AparicionSegura: falta ciudad/jugador")
		set_physics_process(false)
		return
	var col := jugador.get_node_or_null("Colision") as CollisionShape3D
	_capsula = col.shape as CapsuleShape3D if col else null
	if _capsula == null:
		_capsula = CapsuleShape3D.new()
		_capsula.radius = 0.35
		_capsula.height = 1.8
	else:
		_alto_centro = col.position.y
	_capsula_chica = CapsuleShape3D.new()
	_capsula_chica.radius = _capsula.radius - config.encoger_m
	_capsula_chica.height = _capsula.height - 2.0 * config.encoger_m
	ciudad.origen_movido.connect(func(d: Vector3) -> void: _ventana -= d)
	_ventana = jugador.global_position
	_armar_aviso()
	_boton_en_opciones.call_deferred()


## Botón «Desatorarme» en Opciones (menú de pausa).
func _boton_en_opciones() -> void:
	var opciones := get_parent().get_node_or_null("Opciones") if get_parent() else null
	if opciones and opciones.has_method("agregar_boton"):
		opciones.agregar_boton(config.texto_boton, func() -> void:
			opciones.cerrar()
			desatorar())


# ---------------------------------------------------------------- aparecer

## Pone al jugador (a pie) en el punto libre más cercano a `pos` (escena).
## Espera a que cargue el cuadro; devuelve dónde quedó. Usar con await.
func colocar(pos: Vector3, motivo := "", distancia_min := 0.0) -> Vector3:
	while _ocupado:
		await get_tree().process_frame
	_ocupado = true
	if jugador.carro:
		jugador.carro.bajar()
	var real := ciudad.a_real(pos)
	var previo := jugador.process_mode
	# congelado y fuera del espacio de física mientras se espera el piso
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	jugador.velocity = Vector3.ZERO
	jugador.global_position = ciudad.a_escena(Vector3(real.x, ciudad.altura_en(real) + 1.0, real.z))
	ciudad.cargar_ya(jugador.global_position)
	await _esperar_cuadro(real)
	var p := punto_libre(ciudad.a_escena(real), distancia_min)
	jugador.global_position = p
	jugador.velocity = Vector3.ZERO
	jugador.process_mode = previo if previo != Node.PROCESS_MODE_DISABLED else Node.PROCESS_MODE_INHERIT
	_t_encerrado = 0.0
	_t_sin_avanzar = 0.0
	_ventana = p
	_ocupado = false
	colocado.emit(p, motivo)
	return p


## Botón del menú (o tecla): saca al jugador a la calle libre más cercana.
func desatorar() -> void:
	if _ocupado or jugador == null:
		return
	if jugador.carro:
		# en carro: el carro lo deja en su lugar para bajar; luego se revisa
		jugador.carro.bajar()
		await get_tree().physics_frame
	await _rescatar("menú", config.distancia_min_menu_m)


func ocupado() -> bool:
	return _ocupado


func _esperar_cuadro(real: Vector3) -> void:
	var tam := ciudad.tamano_cuadro()
	var k := Vector2i(floori(real.x / tam), floori(real.z / tam))
	var t0 := Time.get_ticks_msec()
	var limite := int(config.espera_max_s * 1000.0)
	if ciudad.existe_cuadro(k):
		while not ciudad.cuadros_actuales().has(k) and Time.get_ticks_msec() - t0 < limite:
			await get_tree().process_frame
	# los vecinos (la banqueta libre puede estar en otro cuadro): un rato más
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 4000 and Time.get_ticks_msec() - t0 < limite:
		var faltan := false
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var v := k + Vector2i(dx, dz)
				if ciudad.existe_cuadro(v) and not ciudad.cuadros_actuales().has(v):
					faltan = true
		if not faltan:
			break
		await get_tree().process_frame
	# con el juego en pausa la física no corre: que se reanude (Ciudad la quita al llegar)
	while get_tree().paused and Time.get_ticks_msec() - t0 < limite:
		await get_tree().process_frame
	for i in config.cuadros_asentar:
		await get_tree().physics_frame


## Punto (escena) libre y con piso más cercano a `pos`, ya con su altura.
## SIEMPRE sobre una banqueta del mapa (la red de calles: meta "banquetas" de
## los cuadros), nunca el punto crudo si cae en un corazón de manzana o un patio:
## el Hospital del Santo Curita (Centro Barranquitas) cae a 22 m de la calle más
## cercana, en el patio de una manzana cerrada.
## `distancia_min`: no acepta puntos más cerca que eso (desatorar desde el menú).
func punto_libre(pos: Vector3, distancia_min := 0.0) -> Vector3:
	revisados = 0
	descartes = {}
	var candidatos: Array = []   # [d², x, z]
	var r2 := config.radio_busqueda_m * config.radio_busqueda_m
	var dmin2 := distancia_min * distancia_min
	var banq_cerca := INF        # distancia de `pos` al eje de banqueta más cercano
	var cuadros := ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, pts.size() - 1, 2):
			var a := nodo.to_global(pts[i])
			var b := nodo.to_global(pts[i + 1])
			var cerca := Geometry3D.get_closest_point_to_segment(pos, a, b)
			var dc2 := Vector2(cerca.x - pos.x, cerca.z - pos.z).length_squared()
			banq_cerca = minf(banq_cerca, sqrt(dc2))
			if dc2 > r2:
				continue
			var tramo := Vector2(b.x - a.x, b.z - a.z)
			var largo := tramo.length()
			if largo < 0.5:
				continue
			var eje := tramo / largo
			var lado := Vector2(-eje.y, eje.x)
			var n := maxi(1, int(largo / config.paso_tramo_m))
			for s in n + 1:
				var c := Vector2(a.x, a.z) + eje * (largo * float(s) / n)
				for desf in config.desfases_ancho_m:
					var q := c + lado * desf
					var d2 := Vector2(q.x - pos.x, q.y - pos.z).length_squared()
					if d2 <= r2 and d2 >= dmin2:
						candidatos.append([d2, q.x, q.y])
	# el punto mismo solo si ya está en la banqueta (o junto a ella)
	if distancia_min <= 0.0 and banq_cerca <= config.max_dist_banqueta_m:
		candidatos.append([0.0, pos.x, pos.z])
	candidatos.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var lista := candidatos.slice(0, config.max_revisados)
	for cand in lista:
		var v := validar(Vector3(cand[1], pos.y, cand[2]), config.min_rayos_libres)
		if not is_nan(v.x):
			return v
	# ninguna perfecta: la banqueta más cercana con piso y sin empalmarse
	print("AparicionSegura: sin banqueta perfecta cerca de %s (%d candidatos; descartes %s); se relaja" % [
		ciudad.a_real(pos).snapped(Vector3.ONE * 0.1), lista.size(), descartes])
	for cand in lista:
		var v2 := validar(Vector3(cand[1], pos.y, cand[2]), 0, 1)
		if not is_nan(v2.x):
			return v2
	push_warning("AparicionSegura: no hallé banqueta libre cerca de %s; a la aparición" % ciudad.a_real(pos))
	var ap := ciudad.a_escena(ciudad.aparicion)
	var v3 := validar(ap, 0, 0)
	return v3 if not is_nan(v3.x) else ap + Vector3.UP * 0.5


## Si en (x, z) de `p` (escena) se puede parar el jugador, la posición donde
## quedaría (pies); si no, NAN. Lo usan las pruebas.
func validar(p: Vector3, min_libres := 2, min_pasos := -1) -> Vector3:
	if min_pasos < 0:
		min_pasos = config.min_pasos_libres
	revisados += 1
	var nada := Vector3(NAN, NAN, NAN)
	var espacio := jugador.get_world_3d().direct_space_state
	var suelo := ciudad.altura_escena(p)
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, suelo + config.alto_piso_max_m + 0.5, p.z),
		Vector3(p.x, suelo - config.bajo_piso_max_m, p.z), 1, [jugador.get_rid()])
	q.hit_back_faces = false
	var golpe := espacio.intersect_ray(q)
	if not golpe.is_empty() and golpe.get("collider") is PhysicsBody3D and not (golpe["collider"] is StaticBody3D):
		_descarte("carro")
		return nada  # encima de un carro
	if golpe.is_empty() or (golpe["normal"] as Vector3).y < 0.7:
		_descarte("sin piso")
		return nada
	var piso: float = (golpe["position"] as Vector3).y
	if piso - suelo > config.alto_piso_max_m:
		_descarte("piso alto")
		return nada
	var pies := Vector3(p.x, piso + config.alto_aparicion_m, p.z)
	if empalmado(pies):
		_descarte("empalmado")
		return nada
	if rayos_libres(pies) < min_libres:
		_descarte("encerrado")
		return nada
	if pasos_libres(pies) < min_pasos:
		_descarte("sin pasos")
		return nada
	return pies


func _descarte(por: String) -> void:
	descartes[por] = int(descartes.get(por, 0)) + 1


## ¿La cápsula (un poco encogida) con los pies en `pies` se empalma con algo?
func empalmado(pies: Vector3) -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _capsula_chica
	params.transform = Transform3D(Basis(), pies + Vector3.UP * (_alto_centro + config.encoger_m))
	params.collision_mask = jugador.collision_mask
	params.exclude = [jugador.get_rid()]
	return not jugador.get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


## Cuántos rayos horizontales (de `rayos_encierro`) salen sin pegar en pared.
func rayos_libres(pies: Vector3) -> int:
	var espacio := jugador.get_world_3d().direct_space_state
	var o := pies + Vector3.UP * config.alto_rayos_m
	var libres := 0
	for i in config.rayos_encierro:
		var ang := TAU * (i + 0.37) / config.rayos_encierro  # no alineados con las calles
		var d := Vector3(cos(ang), 0.0, sin(ang)) * config.largo_rayo_encierro_m
		# a dos alturas: un rayo que se cuela por la arista entre dos triángulos
		# del muro (o por un hueco del muro tapado por el vecino) no cuenta
		var o2 := o + Vector3.UP * 0.6
		if _rayo_a_pared(espacio, o, o + d).is_empty() and _rayo_a_pared(espacio, o2, o2 + d).is_empty():
			libres += 1
	return libres


## Primer golpe del rayo contra algo FIJO de la capa 1 (paredes, piso): los
## carros, enemigos y demás cuerpos que se mueven se brincan (un carro
## estacionado no encierra a nadie).
func _rayo_a_pared(espacio: PhysicsDirectSpaceState3D, desde: Vector3, hasta: Vector3) -> Dictionary:
	var excluir: Array[RID] = [jugador.get_rid()]
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(desde, hasta, 1, excluir)
		q.hit_back_faces = true
		var g := espacio.intersect_ray(q)
		if g.is_empty() or not (g.get("collider") is PhysicsBody3D) or g["collider"] is StaticBody3D:
			return g
		excluir.append(g["rid"])
	return {}


## En cuántas direcciones la cápsula puede avanzar `prueba_paso_m` sin chocar.
func pasos_libres(pies: Vector3) -> int:
	var espacio := jugador.get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _capsula_chica
	# un poco arriba: la guarnición (≤ altura de escalón) no cuenta como pared
	var alto := jugador.config.altura_escalon if jugador.config else 0.3
	params.transform = Transform3D(Basis(), pies + Vector3.UP * (_alto_centro + config.encoger_m + alto))
	params.collision_mask = jugador.collision_mask
	params.exclude = [jugador.get_rid()]
	var libres := 0
	for i in 8:
		var ang := TAU * i / 8.0
		params.motion = Vector3(cos(ang), 0.0, sin(ang)) * config.prueba_paso_m
		var r := espacio.cast_motion(params)
		if r.size() == 2 and r[0] >= 0.999:
			libres += 1
	return libres


# ---------------------------------------------------------------- desatorador

func _physics_process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_aviso.modulate.a = clampf(_aviso_t * 2.0, 0.0, 1.0)
		_aviso.visible = _aviso_t > 0.0
	if not config.desatorador_activo:
		return
	_reloj += delta
	if _reloj < config.revisar_cada_s:
		return
	var dt := _reloj
	_reloj = 0.0
	if _ocupado or not _puede_revisar():
		_t_encerrado = 0.0
		_t_sin_avanzar = 0.0
		_ventana = jugador.global_position
		return
	var p := jugador.global_position
	var k := ciudad._cuadro_de(p)
	if not ciudad.cuadros_actuales().has(k):
		return  # sin su cuadro no se juzga (la web lo está bajando)
	if p.y < ciudad.altura_escena(p) - config.bajo_terreno_m:
		_rescatar("bajo el piso")
		return
	var atrapado := rayos_libres(p) < 1 or empalmado(p)
	_t_encerrado = _t_encerrado + dt if atrapado else 0.0
	if _t_encerrado >= config.segundos_encerrado:
		_rescatar("encerrado" if rayos_libres(p) < 1 else "empalmado")
		return
	var entrada := Input.get_vector("mover_izq", "mover_der", "mover_adelante", "mover_atras")
	if entrada.length() > 0.2 and jugador.factor_velocidad > 0.05:
		_t_sin_avanzar += dt
		var avance := Vector2(p.x - _ventana.x, p.z - _ventana.z).length()
		if avance > config.avance_min_m:
			_t_sin_avanzar = 0.0
			_ventana = p
		elif _t_sin_avanzar >= config.segundos_sin_avanzar:
			# empujar una pared no cuenta: solo si de veras no hay por dónde
			if not jugador.is_on_floor() or pasos_libres(p) < config.min_pasos_libres:
				_rescatar("sin poder caminar")
				return
			_t_sin_avanzar = 0.0
			_ventana = p
	else:
		_t_sin_avanzar = 0.0
		_ventana = p


func _puede_revisar() -> bool:
	if jugador == null or jugador.carro != null or not jugador.controles_activos:
		return false
	if not jugador.is_inside_tree() or jugador.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	var inter := get_parent().get_node_or_null("Interacciones") if get_parent() else null
	if inter and inter.get("estado") != null and int(inter.get("estado")) != 0:
		return false  # sentado / sentándose
	return true


func _rescatar(motivo: String, distancia_min := 1.0) -> void:
	rescates += 1
	ultimo_motivo = motivo
	print("AparicionSegura: desatorado (%s) en %s" % [motivo, ciudad.a_real(jugador.global_position)])
	var desde := ciudad.a_real(jugador.global_position)
	var p := await colocar(jugador.global_position, motivo, distancia_min)
	print("AparicionSegura: … a %s (%.1f m)" % [ciudad.a_real(p), Vector2(desde.x, desde.z).distance_to(Vector2(ciudad.a_real(p).x, ciudad.a_real(p).z))])
	_mostrar_aviso()


# ---------------------------------------------------------------- aviso

func _armar_aviso() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 8
	add_child(capa)
	_aviso = Label.new()
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aviso.grow_vertical = Control.GROW_DIRECTION_BOTH
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_aviso.add_theme_constant_override("outline_size", 6)
	_aviso.add_theme_font_size_override("font_size", 28)
	_aviso.offset_top = -160.0
	_aviso.offset_bottom = -160.0
	_aviso.visible = false
	capa.add_child(_aviso)


func _mostrar_aviso() -> void:
	_aviso.text = config.texto_aviso
	_aviso.visible = true
	_aviso_t = config.segundos_aviso
