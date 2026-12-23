extends Node3D
## Rutas y peatones sin cuerpos físicos. Todos usan el modelo por piezas
## (ModeloVecino.construir_piezas): una MultiMesh por pieza, compartida
## por todos, y la animación procedural de Andar (caminar, correr al esquivar,
## parado respirando, tumbado). La variedad (Protagonistas, señoras del mandado,
## godínez…) sale de VestuarioPeatones: paleta por persona, escala y 2
## MultiMesh de accesorios; los tipos y el reparto están en ConfigPeatones.tipos.
## Con los carros (grupo "vehiculos") se arreglan por distancias, sin física:
## si uno viene hacia ellos se hacen a un lado; si un carro rápido los alcanza
## se caen (se tumban, se levantan y siguen o se van); uno lento los empuja.
## LOD: los más cercanos a la cámara se dibujan como personaje realista
## (PeatonesRealistas, hijo "Realistas"); su pieza aquí se esconde.
## Entre sí, con el jugador, con carros parados y con el mobiliario no se
## traspasan: SeparacionPeatones (rejilla barata, sin física; ConfigPeatones.separacion).

## Un carro tumbó a un peatón (lo escucha la búsqueda/estrellas).
signal atropellado(posicion: Vector3, velocidad: Vector3, carro: Carro)

@export var config: ConfigPeatones
@onready var ciudad: Ciudad = get_parent().get_node("Ciudad")
@onready var jugador: Node3D = get_parent().get_node("Jugador")
var rutas := {} # cuadro -> pares globales
const ALTO_BANQUETA := 0.26  ## relleno.altura_banqueta_m de mapa/config_mapa.json
var personas: Array[Dictionary] = []
var partes: Array[MultiMeshInstance3D] = []
var vestuario: VestuarioPeatones
## Accesorios: [0] pegados al torso, [1] en la mano derecha (ver AccesoriosPeaton).
var accesorios: Array[MultiMeshInstance3D] = []
var _buf_acc: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
const STRIDE := 16  ## floats por instancia: transformación (12) + INSTANCE_CUSTOM (4)
const PIEZA_ACC := [ModeloVecino.Pieza.TORSO, ModeloVecino.Pieza.ANTEBRAZO_DER]
var reloj := 0.0
var azar := RandomNumberGenerator.new()
var caidas := 0      ## peatones tumbados por carros (para pruebas)
var esquivadas := 0
var _tareas_dentro: Array[int] = []
var _dentro_listo := {}  ## Vector2i -> [tramos, índices adentro] (lo escribe el hilo)
var _mutex_dentro := Mutex.new()
var tramos_dentro := 0  ## medición: tramos de banqueta quitados por ir dentro de un edificio
var _libres := {}  ## Vector4(tramo) -> bool: ¿la banqueta no atraviesa paredes?  ## veces que alguien empezó a hacerse a un lado
var costo_us := 0.0  ## promedio móvil del _process en microsegundos
var _bloque := 0  ## floats por pieza en el buffer (cantidad × STRIDE)
## Transformaciones de todas las piezas (bloques seguidos por pieza). Se guarda
## entre cuadros: a los lejanos se les recalcula la pose cada 2 cuadros.
var _buffer := PackedFloat32Array()
var _cuadro_par := false
var _todo := true  ## recalcular a todos (se quitó alguien o se recentró el mundo)
var _poses: Array[Transform3D] = []
var _medir := false
var _medido_us := 0
var _medido_cuadros := 0
var _medido_dibujo_us := 0
## Los más cercanos como personaje realista (null = todos de piezas).
var realistas: PeatonesRealistas
## Que no se traspasen (null = sin separación, como antes).
var separacion: SeparacionPeatones
var costo_sep_us := 0.0  ## promedio móvil de la separación (µs por cuadro, dentro de costo_us)

func _ready() -> void:
	azar.randomize()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--peatones="):
			config = config.duplicate()
			config.cantidad = int(arg.trim_prefix("--peatones="))
		elif arg == "--medir-peatones":
			_medir = true
		elif arg == "--sin-separacion":  # como antes (comparar costo y traspasos)
			config = config.duplicate()
			config.separacion = null
		elif arg.begins_with("--peatones-realistas="):  # cuántos (0 = ninguno)
			config = config.duplicate()
			if config.realistas:
				config.realistas = config.realistas.duplicate()
				config.realistas.cuantos = int(arg.trim_prefix("--peatones-realistas="))
	if config.separacion:
		separacion = SeparacionPeatones.new(config.separacion, self, ciudad)
	ciudad.cuadro_cargado.connect(_cargar)
	ciudad.cuadro_descargado.connect(_descargar)
	ciudad.origen_movido.connect(_recorrer)
	add_to_group("mobiliario_cambiado")   # ArbolesOsm esconde/mueve muebles que caían en la calle
	for clave in ciudad.cuadros_actuales():
		_cargar(clave, ciudad.cuadros_actuales()[clave])
	_crear_mallas()
	var cr := config.realistas
	if cr and cr.activo and cr.cuantos > 0:
		realistas = PeatonesRealistas.new(cr, self)
		add_child(realistas)

## ArbolesOsm (MobiliarioArroyo) escondió o movió muebles del cuadro: la
## separación vuelve a leer sus obstáculos (los escondidos ya no estorban).
func mobiliario_cambiado(clave: Vector2i) -> void:
	var cuadro: Variant = ciudad.cuadros_actuales().get(clave)
	if separacion and cuadro != null and is_instance_valid(cuadro):
		separacion.cargar_cuadro(clave, cuadro)


func _cargar(clave: Vector2i, cuadro: Node3D) -> void:
	var puntos: PackedVector3Array = cuadro.get_meta("banquetas", PackedVector3Array())
	var tramos: Array = []
	for i in range(0, puntos.size() - 1, 2):
		var a := cuadro.to_global(puntos[i])
		var b := cuadro.to_global(puntos[i + 1])
		if a.distance_to(b) > 0.1:
			tramos.append([a, b])
	rutas[clave] = tramos
	_libres.clear()  # las paredes del cuadro nuevo aún no estaban al revisar antes
	if separacion:
		separacion.cargar_cuadro(clave, cuadro)
	_revisar_dentro(clave, tramos)


## En un hilo: qué tramos del cuadro van por adentro de un edificio (el rayo de
## _libre no los ve). Al terminar se quitan de la ruta (_aplicar_dentro).
func _revisar_dentro(clave: Vector2i, tramos: Array) -> void:
	var ruta := FuenteMapa.ruta("res://mapa/intermedio/c_%d_%d.json" % [clave.x, clave.y])
	if tramos.is_empty() or ruta.is_empty() or not FileAccess.file_exists(ruta):
		return
	var reales := PackedVector2Array()
	for tramo in tramos:
		for punta: Vector3 in tramo:
			var r := ciudad.a_real(punta)
			reales.append(Vector2(r.x, r.z))
	var margen := config.margen_dentro_edificio
	var tarea := WorkerThreadPool.add_task(func() -> void:
		var dentro := BanquetasDentro.calcular(ruta, reales, margen, 1.5)
		_mutex_dentro.lock()
		_dentro_listo[clave] = [tramos, dentro]
		_mutex_dentro.unlock(), false, "banquetas_dentro")
	_tareas_dentro.append(tarea)


func _aplicar_dentro() -> void:
	for i in range(_tareas_dentro.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tareas_dentro[i]):
			WorkerThreadPool.wait_for_task_completion(_tareas_dentro[i])
			_tareas_dentro.remove_at(i)
	_mutex_dentro.lock()
	var listos := _dentro_listo.duplicate()
	_dentro_listo.clear()
	_mutex_dentro.unlock()
	for clave: Vector2i in listos:
		var tramos: Array = listos[clave][0]
		var dentro: PackedInt32Array = listos[clave][1]
		# el cuadro se pudo descargar (o recargar) mientras: solo si es la misma ruta
		if dentro.is_empty() or not rutas.has(clave) or not is_same(rutas[clave], tramos):
			continue
		var quitar := {}
		for i in dentro:
			quitar[i] = true
		var quedan: Array = []
		for i in tramos.size():
			if not quitar.has(i):
				quedan.append(tramos[i])
			else:
				tramos_dentro += 1
				# quien ya iba por ese tramo se va (se le recicla afuera)
				for p in personas:
					if p.cuadro == clave and (p.fin == tramos[i][0] or p.fin == tramos[i][1]) \
							and (p.inicio == tramos[i][0] or p.inicio == tramos[i][1]):
						p.quitar = true
		rutas[clave] = quedan

## El mundo se recentró: recorrer rutas y peatones guardados en coordenadas globales.
func _recorrer(d: Vector3) -> void:
	for clave in rutas:
		for tramo in rutas[clave]:
			tramo[0] -= d
			tramo[1] -= d
	_todo = true
	_libres.clear()
	if separacion:
		separacion.recentrar()
	for p in personas:
		p.pos -= d
		p.fin -= d
		p.inicio -= d
		if p.has("despues"):
			p.despues = [p.despues[0] - d, p.despues[1] - d]
		if p.has("susto"):
			p.susto_de -= d


func _descargar(clave: Vector2i) -> void:
	rutas.erase(clave)
	if separacion:
		separacion.descargar_cuadro(clave)
	for i in range(personas.size() - 1, -1, -1):
		if personas[i].cuadro == clave:
			personas.remove_at(i)
			_todo = true  # se recorren los índices: recalcular poses, ropa y accesorios

func _crear_mallas() -> void:
	var generador: MeshInstance3D = config.modelo_script.new()
	if "resolucion" in generador:
		generador.set("resolucion", config.resolucion_modelo)
	var piezas: Array[ArrayMesh] = generador.construir_piezas()
	generador.free()
	vestuario = VestuarioPeatones.new(config)
	_poses.resize(piezas.size())
	for malla in piezas:
		partes.append(_multimesh(malla))
	var extra: MeshInstance3D = AccesoriosPeaton.new()
	var mallas: Dictionary = extra.construir_accesorios()
	extra.free()
	for k in ["torso", "mano"]:
		accesorios.append(_multimesh(mallas[k]))
	_capacidad(config.cantidad)


## Lugar en buffers y MultiMesh para n personas (config.cantidad; las pruebas
## y el combate pueden agregar de más).
func _capacidad(n: int) -> void:
	_bloque = n * STRIDE
	_buffer.resize(_bloque * partes.size())
	for i in 2:
		_buf_acc[i].resize(_bloque)
	for parte in partes + accesorios:
		parte.multimesh.instance_count = n
		parte.multimesh.visible_instance_count = 0
	_todo = true


func _multimesh(malla: ArrayMesh) -> MultiMeshInstance3D:
	malla.surface_set_material(0, vestuario.material)
	var instancia := MultiMeshInstance3D.new()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = malla
	instancia.multimesh = multi
	instancia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instancia)
	return instancia

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	reloj += delta
	if not _tareas_dentro.is_empty():
		_aplicar_dentro()
	if reloj >= config.intervalo_reposicion:
		reloj = 0.0
		_reponer()
	var carros := _carros_cerca()
	var sep := separacion if separacion and config.separacion and config.separacion.activa else null
	var t_sep := 0
	if sep:
		var ts := Time.get_ticks_usec()
		sep.cfg = config.separacion
		sep.preparar(personas, jugador, carros, config.velocidad_atropello)
		t_sep += Time.get_ticks_usec() - ts
	for idx in personas.size():
		var persona: Dictionary = personas[idx]
		var posicion: Vector3 = persona.pos
		if posicion.distance_to(jugador.global_position) > config.radio_aparicion * 1.5:
			persona.quitar = true
			continue
		persona.objetivo = 0.0  # velocidad que verá la animación (0 = parado)
		# "rumbo" (hacia dónde camina de verdad) solo vale caminando con la separación
		var rumbo_antes: Variant = persona.get("rumbo")
		if rumbo_antes != null:
			persona.erase("rumbo")
		if persona.get("caido", -1.0) >= 0.0:
			_tirado(persona, delta)
			continue
		# Hook del combate (scripts/combate/combate.gd): a un peatón que se
		# puso al tiro lo mueve Combate (pos, giro_huida); aquí solo se anima.
		if persona.has("control"):
			persona.objetivo = persona.control
			continue
		if not carros.is_empty() and _carros(persona, carros, delta):
			continue
		if persona.has("susto") and _huir(persona, delta):
			continue
		var vel: float = config.velocidad * float(persona.ritmo)
		var direccion: Vector3 = (persona.fin - posicion).normalized()
		if sep:
			var ts := Time.get_ticks_usec()
			if rumbo_antes != null:
				persona.rumbo = rumbo_antes
			_caminar_separado(sep, persona, idx, posicion, direccion, vel, delta)
			t_sep += Time.get_ticks_usec() - ts
			continue
		var proximo: Vector3 = posicion + direccion * vel * delta
		if Vector2(proximo.x - jugador.global_position.x, proximo.z - jugador.global_position.z).length() < config.distancia_jugador:
			continue
		persona.objetivo = vel
		if posicion.distance_to(persona.fin) <= vel * delta:
			persona.pos = persona.fin
			_siguiente(persona)
		else:
			persona.pos = proximo
	for i in range(personas.size() - 1, -1, -1):
		if personas[i].get("quitar", false):
			personas.remove_at(i)
			_todo = true
	if sep:
		costo_sep_us = lerpf(costo_sep_us, float(t_sep), 0.05)
	var t1 := Time.get_ticks_usec()
	if realistas:
		realistas.elegir(delta)
		_todo = _todo or realistas.cambio
	_dibujar(delta)
	if realistas:
		realistas.sincronizar(delta)
	if _medir and personas.size() >= config.cantidad:
		_medido_dibujo_us += Time.get_ticks_usec() - t1
	var costo := Time.get_ticks_usec() - t0
	costo_us = lerpf(costo_us, float(costo), 0.05)
	if _medir and personas.size() >= config.cantidad:
		_medido_us += costo
		_medido_cuadros += 1


## Caminar con la separación (SeparacionPeatones.mover): rodea a los demás, al
## jugador, carros parados y muebles; si lleva `espera_max` s tapado, se regresa.
func _caminar_separado(sep: SeparacionPeatones, p: Dictionary, i: int, pos: Vector3, dir: Vector3,
		vel: float, delta: float) -> void:
	var falta: float = Vector2(p.fin.x - pos.x, p.fin.z - pos.z).length()
	if falta < 0.001:
		_siguiente(p)
		return
	var mov := sep.mover(p, i, dir, vel, delta)
	p.objetivo = minf(mov.length() / maxf(delta, 0.0001), vel * 1.3)
	p.pos = pos + mov
	if mov.dot(dir) >= falta:
		_siguiente(p)
	elif float(p.get("espera", 0.0)) > sep.cfg.espera_max:
		# banqueta tapada (no hay por dónde rodear): se da la vuelta
		p.espera = 0.0
		var antes: Vector3 = p.inicio
		p.inicio = p.fin
		p.fin = antes
		p.erase("despues")


func _exit_tree() -> void:
	for tarea in _tareas_dentro:
		WorkerThreadPool.wait_for_task_completion(tarea)
	_tareas_dentro.clear()
	if _medir:
		var n := maxi(_medido_cuadros, 1)
		print("peatones: %d personas, _process promedio %.0f us (animación+buffers %.0f us, separación %.0f us) en %d cuadros" % [
			config.cantidad, float(_medido_us) / n, float(_medido_dibujo_us) / n, costo_sep_us, _medido_cuadros])
		if realistas:
			print("peatones realistas: %d activos, %d creados, sincronizar %.0f us" % [
				realistas.activos(), realistas.creados, realistas.costo_us])

## Carros que se mueven cerca: [carro, velocidad (Vector3)].
func _carros_cerca() -> Array:
	var lista: Array = []
	var yo := jugador.global_position
	var lejos := config.radio_aparicion * 1.5 + config.distancia_carros
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or not c.visible or c.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		if c.global_position.distance_squared_to(yo) > lejos * lejos:
			continue
		lista.append([c, c.linear_velocity.slide(Vector3.UP)])
	return lista


## Revisa los carros contra este peatón. true si ya se movió (esquivó, lo
## empujaron o se cayó) y no debe caminar este cuadro.
func _carros(p: Dictionary, carros: Array, delta: float) -> bool:
	var pos: Vector3 = p.pos
	for par in carros:
		var c: Carro = par[0]
		var v: Vector3 = par[1]
		var rapidez := v.length()
		var dist := c.distancia_a(pos)
		if dist < config.radio_cuerpo:
			if rapidez >= config.velocidad_atropello:
				_caer(p, v)
				atropellado.emit(pos, v, c)
			elif separacion and config.separacion and config.separacion.activa:
				continue  # carro lento o parado: lo rodea SeparacionPeatones (este empujón lo tumbaba contra la pared)
			else:
				# lento: lo hace a un lado (sale por el costado más cercano del carro)
				var local := c.global_transform.affine_inverse() * pos
				var lado := (c.global_basis.x * (1.0 if local.x >= 0.0 else -1.0)).slide(Vector3.UP).normalized()
				var nuevo := pos + lado * (config.radio_cuerpo - dist + 0.05)
				if _libre(pos, nuevo + lado * config.radio_cuerpo):
					p.pos = nuevo
				else:
					_caer(p, lado)  # contra la pared: se cae ahí, no se mete a la casa
			return true
		if rapidez < config.velocidad_carro_min:
			continue
		# ¿viene hacia él? posición relativa en la dirección del carro
		var dir := v / rapidez
		var rel := (pos - c.global_position).slide(Vector3.UP)
		var adelante := rel.dot(dir)
		var lateral := rel.dot(dir.cross(Vector3.UP))
		if adelante < -c.mitad.z or adelante > c.mitad.z + rapidez * config.tiempo_reaccion:
			continue
		if absf(lateral) > c.mitad.x + config.margen_esquivar:
			continue
		# se aparta hacia el lado donde ya está (o al azar si va justo al centro)
		if not p.has("esquiva"):
			p.esquiva = signf(lateral) if absf(lateral) > 0.05 else (1.0 if azar.randf() < 0.5 else -1.0)
			esquivadas += 1
		var huida := dir.cross(Vector3.UP) * float(p.esquiva)
		if not _libre(pos, pos + huida * (config.radio_cuerpo + 0.4)):
			p.esquiva = -float(p.esquiva)  # pared de ese lado: al otro
			huida = -huida
			if not _libre(pos, pos + huida * (config.radio_cuerpo + 0.4)):
				return true  # encerrado: se queda (mejor que meterse a la casa)
		p.pos = pos + huida * config.velocidad_esquivar * delta
		p.objetivo = config.velocidad_esquivar  # corre
		p.giro_huida = atan2(huida.x, huida.z)
		return true
	if p.has("esquiva"):
		p.erase("esquiva")
		_retomar(p)
	p.erase("giro_huida")
	return false


func _caer(p: Dictionary, v: Vector3) -> void:
	p.caido = 0.0
	p.dir_caida = v.normalized()
	p.empuje = v.length() * config.empuje_caida
	# se desliza frenando a 9 m/s² (ver _tirado): hasta la pared, no a través
	var largo := float(p.empuje) * float(p.empuje) / 18.0
	p.tope_caida = maxf(0.0, _hasta_pared(p.pos, p.dir_caida, largo + config.radio_cuerpo) - config.radio_cuerpo) \
		if largo > 0.01 else 0.0
	p.irse = azar.randf() < config.probabilidad_irse
	p.erase("esquiva")
	p.erase("giro_huida")
	caidas += 1


## Tumbado: se desliza un poco, se queda en el piso y se levanta (o se va).
func _tirado(p: Dictionary, delta: float) -> void:
	p.caido += delta
	var avance := minf(float(p.empuje) * delta, float(p.get("tope_caida", INF)))
	p.pos += (p.dir_caida as Vector3) * avance
	p.tope_caida = float(p.get("tope_caida", INF)) - avance
	p.empuje = 0.0 if p.tope_caida <= 0.0 else move_toward(p.empuje, 0.0, 9.0 * delta)
	if p.caido >= config.segundos_caer + config.segundos_tirado + float(p.get("tirado_extra", 0.0)) + config.segundos_levantarse:
		if p.irse:
			p.quitar = true
		else:
			p.caido = -1.0
			p.erase("tirado_extra")
			p.erase("tope_caida")
			# sigue su camino desde donde quedó
			_retomar(p)


## Ángulo de "tumbado" (0 = de pie, 1 = en el piso) según el tiempo caído.
func _tumbado(p: Dictionary) -> float:
	var t: float = p.get("caido", -1.0)
	if t < 0.0:
		return 0.0
	if t < config.segundos_caer:
		var k := t / config.segundos_caer
		return k * k
	t -= config.segundos_caer + config.segundos_tirado + float(p.get("tirado_extra", 0.0))
	if t < 0.0:
		return 1.0
	return 1.0 - smoothstep(0.0, config.segundos_levantarse, t)


func _reponer() -> void:
	var candidatos: Array = []
	for clave in rutas:
		for tramo in rutas[clave]:
			var a: Vector3 = tramo[0]
			var b: Vector3 = tramo[1]
			var ab := b - a
			var t := clampf((jugador.global_position - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			if a.lerp(b, t).distance_to(jugador.global_position) < config.radio_aparicion and _tramo_libre(a, b):
				candidatos.append([clave, a, b, t])
	if candidatos.is_empty():
		return
	var intentos := 0
	while personas.size() < config.cantidad and intentos < config.cantidad * 20:
		intentos += 1
		var c: Array = candidatos[azar.randi_range(0, candidatos.size() - 1)]
		var a: Vector3 = c[1]
		var b: Vector3 = c[2]
		var t := clampf(float(c[3]) + azar.randf_range(-1.0, 1.0) * minf(1.0, config.radio_aparicion / a.distance_to(b)), 0.0, 1.0)
		var pos := a.lerp(b, t)
		if pos.distance_to(jugador.global_position) < config.distancia_jugador * 2.0:
			continue
		var fin: Vector3 = b if azar.randi_range(0, 1) == 0 else a
		personas.append({"cuadro": c[0], "pos": pos, "fin": fin, "inicio": a if fin == b else b, "fase": azar.randf_range(0, TAU),
			"ritmo": azar.randf_range(1.0 - config.variacion_ritmo, 1.0 + config.variacion_ritmo),
			"vel": 0.0, "objetivo": 0.0, "respira": azar.randf_range(0.0, 10.0)})
		vestuario.vestir(personas[-1], azar)

func _siguiente(p: Dictionary) -> void:
	if p.has("despues"):
		var tramo: Array = p.despues
		p.erase("despues")
		p.inicio = tramo[0]
		p.fin = tramo[1]
		return
	var opciones: Array = []
	for clave in rutas:
		for tramo in rutas[clave]:
			for lado in 2:
				var extremo: Vector3 = tramo[lado]
				var otro: Vector3 = tramo[1 - lado]
				if extremo.distance_to(p.fin) < config.union_esquinas and otro.distance_to(p.inicio) > 0.1 \
						and _libre(p.fin, extremo) and _tramo_libre(extremo, otro):
					opciones.append([clave, extremo, otro])
	if opciones.is_empty():
		var anterior: Vector3 = p.inicio
		p.inicio = p.fin
		p.fin = anterior
	else:
		var elegido: Array = opciones[azar.randi_range(0, opciones.size() - 1)]
		p.cuadro = elegido[0]
		# Primero al extremo cercano del tramo nuevo y luego a lo largo de él:
		# antes iba en diagonal directo al extremo lejano y cortaba por las casas
		# de las esquinas.
		p.inicio = p.pos
		p.fin = elegido[1]
		p.despues = [elegido[1], elegido[2]]

func _dibujar(delta: float) -> void:
	var anda := config.andar
	var n := personas.size()
	if n * STRIDE > _bloque:
		_capacidad(n + 4)
	# un solo arreglo con todas las piezas; al final se reparte con slice
	# (escribir en un PackedArray guardado dentro de un Array lo copiaría)
	var buf := _buffer
	# accesorios: solo quien trae alguno, en orden (lugar estable mientras no se
	# quite a nadie; al quitar, _todo recalcula a todos)
	var acc_t := _buf_acc[0]
	var acc_m := _buf_acc[1]
	_buf_acc[0] = PackedFloat32Array()  # que queden únicos y no se copien al escribir
	_buf_acc[1] = PackedFloat32Array()
	var nt := 0
	var nm := 0
	var yo := jugador.global_position
	var lod := config.distancia_lod * config.distancia_lod
	_cuadro_par = not _cuadro_par
	for i in n:
		var p: Dictionary = personas[i]
		var vel: float = Andar.suavizar(anda, p.vel, p.objetivo, delta)
		p.vel = vel
		p.fase = Andar.avanzar(anda, p.fase, vel, delta)
		p.respira += delta
		if p.has("real"):
			# lo dibuja PeatonesRealistas: aquí solo la altura del piso; su
			# pieza y sus accesorios se esconden (escala 0)
			var en: Vector3 = p.pos
			en.y = ciudad.altura_escena(en) + ALTO_BANQUETA
			p.pos = en
			var o0 := i * STRIDE
			for k in _poses.size():
				for j in 12:
					buf[o0 + j] = 0.0
				o0 += _bloque
			continue
		var mt: int = p.get("acc_torso", 0)
		var mm: int = p.get("acc_mano", 0)
		var lugar_t := nt
		var lugar_m := nm
		if mt != 0:
			nt += 1
		if mm != 0:
			nm += 1
		# lejos: la pose se actualiza cada 2 cuadros (mitad sí, mitad no)
		if not _todo and (i % 2 == 0) == _cuadro_par and (p.pos as Vector3).distance_squared_to(yo) > lod:
			continue
		var dir: Vector3 = p.fin - p.pos
		var base := Basis(Vector3.UP, p.get("giro_huida", p.get("rumbo", atan2(dir.x, dir.z))))
		var origen: Vector3 = p.pos
		# las rutas son rectas entre puntas: la altura sale del relieve (docs/relieve.md)
		origen.y = ciudad.altura_escena(origen) + ALTO_BANQUETA
		p.pos = origen
		var tumbado := _tumbado(p)
		if tumbado > 0.0:
			# se va de espaldas en la dirección del empujón (sin sangre ni nada)
			var d: Vector3 = p.dir_caida
			var eje := Vector3.UP.cross(d).normalized()
			if eje.length_squared() < 0.5:
				eje = Vector3.RIGHT
			base = Basis(eje, tumbado * PI * 0.5) * Basis(Vector3.UP, atan2(-d.x, -d.z))
			origen += Vector3.UP * config.alto_tumbado * tumbado
		Andar.pose(anda, p.fase, vel, tumbado, p.respira, _poses)
		if tumbado <= 0.0 and p.has("pelea"):  # combate: guardia y golpes (Vector3(guardia, golpe, avance))
			var f: Vector3 = p.pelea
			Andar.pelea(anda, f.x, int(f.y), f.z, 0, 0.0, 0.0, _poses)
		var raiz := Transform3D(base, origen)
		# estatura y complexión del tipo (VestuarioPeatones.vestir)
		raiz.basis = raiz.basis * Basis.from_scale(p.get("escala", Vector3.ONE))
		var fila := float(p.get("fila", 0))
		var o := i * STRIDE
		for k in _poses.size():
			var tr := raiz * _poses[k]
			var b := tr.basis
			buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = tr.origin.x
			buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = tr.origin.y
			buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = tr.origin.z
			buf[o + 12] = fila
			o += _bloque
		if mt != 0:
			_escribir(acc_t, lugar_t * STRIDE, raiz * _poses[PIEZA_ACC[0]], fila, mt)
		if mm != 0:
			_escribir(acc_m, lugar_m * STRIDE, raiz * _poses[PIEZA_ACC[1]], fila, mm)
	_buffer = buf
	_buf_acc[0] = acc_t
	_buf_acc[1] = acc_m
	_todo = false
	for k in partes.size():
		var multi := partes[k].multimesh
		RenderingServer.multimesh_set_buffer(multi.get_rid(), buf.slice(k * _bloque, (k + 1) * _bloque))
		multi.visible_instance_count = n
	var cuantos := [nt, nm]
	for g in 2:
		var multi := accesorios[g].multimesh
		if cuantos[g] > 0:
			RenderingServer.multimesh_set_buffer(multi.get_rid(), _buf_acc[g])
		multi.visible_instance_count = cuantos[g]


## Una instancia de accesorio: transformación + (fila de paleta, máscara).
static func _escribir(dst: PackedFloat32Array, o: int, tr: Transform3D, fila: float, mascara: int) -> void:
	var b := tr.basis
	dst[o] = b.x.x; dst[o + 1] = b.y.x; dst[o + 2] = b.z.x; dst[o + 3] = tr.origin.x
	dst[o + 4] = b.x.y; dst[o + 5] = b.y.y; dst[o + 6] = b.z.y; dst[o + 7] = tr.origin.y
	dst[o + 8] = b.x.z; dst[o + 9] = b.y.z; dst[o + 10] = b.z.z; dst[o + 11] = tr.origin.z
	dst[o + 12] = fila
	dst[o + 13] = mascara


## ¿Hay pared (cuerpo estático) entre a y b, a la altura del pecho?
func _libre(a: Vector3, b: Vector3) -> bool:
	if a.distance_squared_to(b) < 0.0001:
		return true
	var espacio := get_world_3d().direct_space_state
	var alto := Vector3.UP * config.altura_rayo
	var q := PhysicsRayQueryParameters3D.create(a + alto, b + alto, _mascara_paredes())
	q.collide_with_areas = false
	var golpe := espacio.intersect_ray(q)
	return golpe.is_empty() or not (golpe.collider is StaticBody3D)


var _mascara := -1

## Todo menos el mobiliario cercano (ColisionesCercanas: cuerpos sin nodo que
## taparían la pared de atrás; bancas y botes no son muros para el peatón).
func _mascara_paredes() -> int:
	if _mascara < 0:
		_mascara = 0xFFFFFFFF & ~ColisionesCercanas.mascara_mobiliario()
	return _mascara


## Metros libres desde `a` en la dirección `dir` hasta la primera pared (o `largo`).
func _hasta_pared(a: Vector3, dir: Vector3, largo: float) -> float:
	if dir.length_squared() < 0.0001 or largo <= 0.0:
		return largo
	var alto := Vector3.UP * config.altura_rayo
	var q := PhysicsRayQueryParameters3D.create(a + alto, a + alto + dir.normalized() * largo, _mascara_paredes())
	q.collide_with_areas = false
	var golpe := get_world_3d().direct_space_state.intersect_ray(q)
	if golpe.is_empty() or not (golpe.collider is StaticBody3D):
		return largo
	return (golpe.position as Vector3).distance_to(a + alto)


## Después de caerse, huir o hacerse a un lado: sigue desde donde quedó, pero si
## entre él y su destino hay pared (quedó fuera de la banqueta), primero regresa
## al punto más cercano de su tramo (antes iba en diagonal y cruzaba la casa).
func _retomar(p: Dictionary) -> void:
	var pos: Vector3 = p.pos
	var a: Vector3 = p.inicio
	var b: Vector3 = p.fin
	p.inicio = pos
	var ab := b - a
	if ab.length_squared() < 0.0001 or _libre(pos, b):
		return
	var c := a + ab * clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	if pos.distance_to(c) > 0.3 and _libre(pos, c):
		p.fin = c
		if not p.has("despues"):
			p.despues = [c, b]


## Igual que _libre, pero recordando el resultado por tramo (las banquetas no se mueven;
## se olvida al recentrar o descargar).
func _tramo_libre(a: Vector3, b: Vector3) -> bool:
	var k := Vector4(snappedf(a.x, 0.1), snappedf(a.z, 0.1), snappedf(b.x, 0.1), snappedf(b.z, 0.1))
	if not _libres.has(k):
		_libres[k] = _libre(a, b)
	return _libres[k]


# ---------------------------------------------------------------- combate
# Hooks públicos para scripts/combate/combate.gd (los peatones siguen siendo
# datos, sin nodos: la vida es la clave "vida" de cada persona).

## Peatones cercanos a `pos` salen corriendo `segundos` lejos de ahí (como al
## esquivar carros: revisan paredes con _libre). Devuelve cuántos.
func asustar(pos: Vector3, radio: float, segundos: float, velocidad: float) -> int:
	var n := 0
	for p in personas:
		if p.has("control") or p.get("caido", -1.0) >= 0.0:
			continue
		if (p.pos as Vector3).distance_squared_to(pos) < radio * radio:
			p.susto = segundos
			p.susto_de = pos
			p.susto_vel = velocidad * azar.randf_range(0.85, 1.15)
			p.susto_revisa = azar.randf_range(0.0, 0.2)  # reparte los rayos entre cuadros
			p.erase("susto_dir")
			n += 1
	return n


## Un golpe del combate: lo empuja `empuje` m hacia `dir`, o lo tumba (sale a
## `vel_tumbar` m/s). `extra` = s de más en el piso (noqueado); `irse` = al
## levantarse desaparece.
func golpear(p: Dictionary, dir: Vector3, empuje: float, tumbar: bool, vel_tumbar := 4.0,
		extra := 0.0, irse := false) -> void:
	dir = dir.slide(Vector3.UP)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	if tumbar:
		if p.get("caido", -1.0) < 0.0:
			_caer(p, dir * vel_tumbar)
		p.irse = bool(p.get("irse", false)) or irse
		p.tirado_extra = maxf(float(p.get("tirado_extra", 0.0)), extra)
	elif p.get("caido", -1.0) < 0.0:
		var pos: Vector3 = p.pos
		if _libre(pos, pos + dir * (empuje + config.radio_cuerpo)):
			p.pos = pos + dir * empuje


## ¿Está tirado en el piso?
func tumbado(p: Dictionary) -> bool:
	return p.get("caido", -1.0) >= 0.0


func _huir(p: Dictionary, delta: float) -> bool:
	p.susto -= delta
	if p.susto <= 0.0:
		if p.has("efimero"):  # el conductor que abandonó su carro (Caos): se va
			p.quitar = true
		p.erase("susto")
		p.erase("susto_dir")
		p.erase("giro_huida")
		_retomar(p)  # sigue su camino desde donde quedó (como tras caer)
		return false
	var pos: Vector3 = p.pos
	var lejos: Vector3 = (pos - (p.susto_de as Vector3)).slide(Vector3.UP)
	lejos = lejos.normalized() if lejos.length_squared() > 0.01 else Vector3.FORWARD.rotated(Vector3.UP, azar.randf() * TAU)
	var dir: Vector3 = p.get("susto_dir", lejos)
	p.susto_revisa -= delta
	if p.susto_revisa <= 0.0:
		# cada 0.3 s: lejos del golpe si se puede; si hay pared, el rumbo que
		# traía o uno girado (sin meterse a las casas)
		p.susto_revisa = 0.3
		# lo que corre hasta la siguiente revisión, más el cuerpo: si no, cruzaba
		# muros delgados entre una revisión y otra
		var paso := config.radio_cuerpo + float(p.susto_vel) * 0.3 + 0.3
		var nuevo := Vector3.ZERO
		for d in [lejos, dir, lejos.rotated(Vector3.UP, 0.9), lejos.rotated(Vector3.UP, -0.9),
				lejos.rotated(Vector3.UP, 1.7), lejos.rotated(Vector3.UP, -1.7)]:
			if d != Vector3.ZERO and _libre(pos, pos + d * paso):
				nuevo = d
				break
		dir = nuevo
		p.susto_dir = dir
	if dir == Vector3.ZERO:
		return true  # encerrado: se queda
	p.pos = pos + dir * float(p.susto_vel) * delta
	p.objetivo = p.susto_vel
	p.giro_huida = atan2(dir.x, dir.z)
	return true


## Caos (scripts/caos/caos.gd): alguien que sale corriendo de `pos` lejos de
## `de` (el conductor que abandona su carro); desaparece al calmarse. false si
## ya hay `config.cantidad` + 6 (los buffers crecen solos).
func agregar_huyendo(pos: Vector3, de: Vector3, segundos: float, velocidad: float) -> bool:
	if personas.size() >= config.cantidad + 6:
		return false
	personas.append({"cuadro": Vector2i(1 << 30, 0), "pos": pos, "fin": pos, "inicio": pos,
		"fase": azar.randf_range(0, TAU), "ritmo": 1.0, "vel": 0.0, "objetivo": 0.0,
		"respira": 0.0, "efimero": true, "susto": segundos, "susto_de": de,
		"susto_vel": velocidad, "susto_revisa": 0.0})
	vestuario.vestir(personas[-1], azar)
	_todo = true
	return true
