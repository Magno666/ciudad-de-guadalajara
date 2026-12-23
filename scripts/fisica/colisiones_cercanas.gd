class_name ColisionesCercanas
extends Node
## Colisión barata del mobiliario que NO la trae horneada en el cuadro (bancas,
## botes, árboles de banqueta, el puesto realista más grande que su caja vieja),
## solo cerca del jugador. Ver docs/colisiones.md.
## - Al cargar un cuadro se reparten sus instancias (MultiMesh Mob_<tipo>, la
##   original del cuadro: ArbolesOsm le cambia la de árboles después, con los de
##   parque, que ya traen su tronco horneado) en celdas de `config.celda` m.
## - Cada `config.paso` m que se mueve el jugador se ven las celdas a menos de
##   `config.radio`: los muebles que entran reciben un cuerpo estático directo
##   en PhysicsServer3D (sin nodos) con la forma compartida de su tipo, y los
##   que salen se liberan. Cuerpos en la capa `config.capa` (mobiliario), sin máscara.
## - Recentrado del origen: se mueven los cuerpos vivos.
## - Derribables (botes): su cuerpo va en `capa_ligera` (solo el jugador a pie lo
##   ve). Si un carro lo toca, se esconde su instancia en la MultiMesh del cuadro
##   y sale un RigidBody3D con su malla, empujado por el carro. La instancia se
##   restituye al descargarse el cuadro (la MultiMesh es la de la escena en caché).
## Parámetros en recursos/fisica/config_colisiones.tres.

const RUTA_CONFIG := "res://recursos/fisica/config_colisiones.tres"

@export var ciudad: Ciudad
@export var config: ConfigColisiones

var _tipos: Array[String] = []
var _celdas := {}        # Vector2i (cuadro) -> {Vector2i (celda) -> PackedInt32Array de índices en xfs}
var _nodos := {}         # Vector2i (cuadro) -> {nodo, xfs: Array[Transform3D] locales, tipos: PackedInt32Array}
var _vivos := {}         # Vector4i(cuadro.x, cuadro.y, tipo, índice) -> RID del cuerpo
var _xf := {}            # misma clave -> Transform3D global del cuerpo
var _ultimo := Vector3(INF, INF, INF)
var _sucio := true
var _espacio: RID
var _derribables := {}   # clave -> true (vivos de tipo derribable)
var _quitados := {}      # clave (árbol) -> bool: ¿ArbolesOsm lo quitó? (caché de ArbolesOsm.quitado)
var _ocultos := {}       # clave -> [MultiMesh, índice, Transform3D original]
var _fuera := {}         # clave -> true: escondido por MobiliarioArroyo (caía en la calle): sin cuerpo
var _sueltos: Array[RigidBody3D] = []
var creados := 0          ## medición: cuerpos creados desde el arranque
var tumbados := 0         ## medición: muebles tumbados por carros
var costo_us := 0.0       ## medición: µs del último rearmado


func _ready() -> void:
	if ciudad == null or config == null:
		set_physics_process(false)
		return
	for tipo: String in config.formas:
		if config.formas[tipo] is Shape3D:
			_tipos.append(tipo)
	_espacio = ciudad.get_world_3d().space
	# el jugador (objetivo de la ciudad) choca con el mobiliario; los carros lo
	# prenden en carro.gd
	if ciudad.objetivo is CollisionObject3D:
		(ciudad.objetivo as CollisionObject3D).set_collision_mask_value(config.capa, true)
		(ciudad.objetivo as CollisionObject3D).set_collision_mask_value(config.capa_ligera, true)
	ciudad.cuadro_cargado.connect(_al_cargar)
	ciudad.cuadro_descargado.connect(_al_descargar)
	ciudad.origen_movido.connect(_recorrer)
	# ArbolesOsm planta (o replanta) en su hilo: puede terminar después de que aquí
	# ya se creó/cacheó el tronco; al avisar, se vuelve a preguntar por ese cuadro
	var arboles := get_parent().get_node_or_null("ArbolesOsm")
	if arboles and arboles.has_signal("arboles_puestos"):
		arboles.connect("arboles_puestos", _al_poner_arboles)
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		_al_cargar(k, actuales[k])


func _exit_tree() -> void:
	for clave in _vivos:
		PhysicsServer3D.free_rid(_vivos[clave])
	_vivos.clear()
	_xf.clear()
	_derribables.clear()
	for k: Vector2i in _nodos.keys():
		_restituir(k)


func _al_cargar(k: Vector2i, nodo: Node3D) -> void:
	_al_descargar(k)
	# Las posiciones se copian ya: ArbolesOsm cambia después la MultiMesh de
	# árboles (agrega los de parque y quita los que caen en un monumento).
	var xfs: Array[Transform3D] = []
	var tipos := PackedInt32Array()
	var indices := PackedInt32Array()   # índice en la MultiMesh de su tipo
	var mms := {}                       # tipo -> MultiMesh del cuadro
	var celdas := {}
	for t in _tipos.size():
		var mmi := nodo.get_node_or_null("Mob_" + _tipos[t]) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		mms[t] = mm
		var rel := mmi.transform
		for i in mm.instance_count:
			var xf := rel * mm.get_instance_transform(i)
			if absf(xf.basis.determinant()) < 1e-6:
				continue  # instancia escondida (escala 0): sin cuerpo (antes: «det == 0» al crearlo)
			xf.basis = xf.basis.orthonormalized()
			var c := Vector2i(floori(xf.origin.x / config.celda), floori(xf.origin.z / config.celda))
			if not celdas.has(c):
				celdas[c] = PackedInt32Array()
			var lista: PackedInt32Array = celdas[c]
			lista.append(xfs.size())
			celdas[c] = lista
			xfs.append(xf)
			tipos.append(t)
			indices.append(i)
	if xfs.is_empty():
		return
	_nodos[k] = {"nodo": nodo, "xfs": xfs, "tipos": tipos, "indices": indices, "mms": mms}
	_celdas[k] = celdas
	_sucio = true


## ArbolesOsm terminó (o rehizo) el cuadro k: la caché de `quitado()` de ese
## cuadro pudo quedar vieja (p. ej. sin las calles del vecino todavía). Se borra,
## se quitan los troncos vivos de ese cuadro y el siguiente rearmado pregunta otra vez.
func _al_poner_arboles(k: Vector2i, _nodo: Node3D) -> void:
	if not _nodos.has(k):
		return
	for clave: Vector4i in _quitados.keys():
		if clave.x == k.x and clave.y == k.y:
			_quitados.erase(clave)
	_releer(k)
	for clave: Vector4i in _vivos.keys():
		if clave.x == k.x and clave.y == k.y:
			_quitar(clave)
	_sucio = true


## ArbolesOsm (MobiliarioArroyo) pudo esconder o mover muebles del cuadro k en su
## MultiMesh (los que caían en el arroyo): se releen sus posiciones sin cambiar
## los índices (las claves de _vivos/_ocultos siguen valiendo). Los árboles no:
## su MultiMesh la cambia ArbolesOsm por otra y se usa `quitado()`.
func _releer(k: Vector2i) -> void:
	var datos: Dictionary = _nodos[k]
	var nodo: Node3D = datos["nodo"]
	if not is_instance_valid(nodo):
		return
	var xfs: Array[Transform3D] = datos["xfs"]
	var tipos: PackedInt32Array = datos["tipos"]
	var indices: PackedInt32Array = datos["indices"]
	var mms: Dictionary = datos["mms"]
	var celdas: Dictionary = _celdas[k]
	var rels := {}
	for i in xfs.size():
		var t := tipos[i]
		if _tipos[t] == "arbol" or _ocultos.has(Vector4i(k.x, k.y, t, i)):
			continue
		if not rels.has(t):
			var mmi := nodo.get_node_or_null("Mob_" + _tipos[t]) as Node3D
			rels[t] = mmi.transform if mmi else Transform3D.IDENTITY
		var xf: Transform3D = rels[t] * (mms[t] as MultiMesh).get_instance_transform(indices[i])
		if absf(xf.basis.determinant()) < 1e-6:
			_fuera[Vector4i(k.x, k.y, t, i)] = true   # escondido: sin cuerpo
			continue
		xf.basis = xf.basis.orthonormalized()
		if xf.origin.is_equal_approx(xfs[i].origin):
			continue
		# se movió (puesto a la banqueta): cambia de celda
		var c0 := Vector2i(floori(xfs[i].origin.x / config.celda), floori(xfs[i].origin.z / config.celda))
		var c1 := Vector2i(floori(xf.origin.x / config.celda), floori(xf.origin.z / config.celda))
		xfs[i] = xf
		if c0 != c1:
			if celdas.has(c0):
				var l0: PackedInt32Array = celdas[c0]
				var j := l0.find(i)
				if j >= 0:
					l0.remove_at(j)
				celdas[c0] = l0
			var l1: PackedInt32Array = celdas.get(c1, PackedInt32Array())
			l1.append(i)
			celdas[c1] = l1


func _al_descargar(k: Vector2i) -> void:
	if not _nodos.has(k):
		return
	_restituir(k)
	_nodos.erase(k)
	_celdas.erase(k)
	for clave: Vector4i in _quitados.keys():
		if clave.x == k.x and clave.y == k.y:
			_quitados.erase(clave)
	for clave: Vector4i in _fuera.keys():
		if clave.x == k.x and clave.y == k.y:
			_fuera.erase(clave)
	for clave: Vector4i in _vivos.keys():
		if clave.x == k.x and clave.y == k.y:
			_quitar(clave)


func _recorrer(d: Vector3) -> void:
	for clave: Vector4i in _vivos:
		var xf: Transform3D = _xf[clave]
		xf.origin -= d
		_xf[clave] = xf
		PhysicsServer3D.body_set_state(_vivos[clave], PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	for b in _sueltos:
		if is_instance_valid(b):
			b.global_position -= d
	_ultimo -= d


func _physics_process(_delta: float) -> void:
	var obj := ciudad.objetivo
	if obj == null:
		return
	var p := obj.global_position
	if _sucio or Vector2(p.x - _ultimo.x, p.z - _ultimo.z).length() > config.paso:
		_rearmar(p)
	if not _derribables.is_empty():
		_revisar_choques(p)
	if not _sueltos.is_empty():
		_limpiar_sueltos(p)


func _rearmar(p: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	_ultimo = p
	_sucio = false
	var alcance := config.radio
	var alcance2 := alcance * alcance
	var quedan := {}
	for k: Vector2i in _nodos:
		var datos: Dictionary = _nodos[k]
		var nodo: Node3D = datos["nodo"]
		if not is_instance_valid(nodo) or not nodo.is_inside_tree():
			continue
		var base := nodo.global_transform
		var local := base.affine_inverse() * p
		var c0 := Vector2i(floori((local.x - alcance) / config.celda), floori((local.z - alcance) / config.celda))
		var c1 := Vector2i(floori((local.x + alcance) / config.celda), floori((local.z + alcance) / config.celda))
		var celdas: Dictionary = _celdas[k]
		var xfs: Array[Transform3D] = datos["xfs"]
		var tipos: PackedInt32Array = datos["tipos"]
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var c := Vector2i(cx, cz)
				if not celdas.has(c):
					continue
				var lista: PackedInt32Array = celdas[c]
				for i in lista:
					var xf_local := xfs[i]
					var dx := xf_local.origin.x - local.x
					var dz := xf_local.origin.z - local.z
					if dx * dx + dz * dz > alcance2:
						continue
					var clave := Vector4i(k.x, k.y, tipos[i], i)
					if _ocultos.has(clave) or _fuera.has(clave):
						continue  # tumbado o en la calle: ya no está ahí
					if not _vivos.has(clave):
						if _tipos[tipos[i]] == "arbol":
							if not _quitados.has(clave):
								_quitados[clave] = _sin_arbol(xf_local.origin, base)
							if _quitados[clave]:
								continue  # ArbolesOsm lo quitó (monumento, vía, carril): sin tronco invisible
						_crear(clave, base * xf_local)
					quedan[clave] = true
	for clave: Vector4i in _vivos.keys():
		if not quedan.has(clave):
			_quitar(clave)
	costo_us = float(Time.get_ticks_usec() - t0)


## ¿ArbolesOsm quitó el árbol de banqueta de esta posición (local del cuadro)?
## Las posiciones se copian al cargar el cuadro, ANTES de que ArbolesOsm quite
## los que caen en un monumento o en la vía: antes quedaban troncos invisibles.
func _sin_arbol(local: Vector3, base: Transform3D) -> bool:
	var r := ciudad.a_real(base * local)
	return ArbolesOsm.quitado(Vector2(r.x, r.z))


func _crear(clave: Vector4i, xf: Transform3D) -> void:
	var tipo := _tipos[clave.z]
	var cuerpo := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(cuerpo, PhysicsServer3D.BODY_MODE_STATIC)
	var centro: Vector3 = config.centros.get(tipo, Vector3.ZERO)
	PhysicsServer3D.body_add_shape(cuerpo, (config.formas[tipo] as Shape3D).get_rid(), Transform3D(Basis.IDENTITY, centro))
	var ligero := config.derribables.has(tipo)
	PhysicsServer3D.body_set_collision_layer(cuerpo, 1 << ((config.capa_ligera if ligero else config.capa) - 1))
	if ligero:
		_derribables[clave] = true
	PhysicsServer3D.body_set_collision_mask(cuerpo, 0)
	PhysicsServer3D.body_set_state(cuerpo, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_space(cuerpo, _espacio)
	_vivos[clave] = cuerpo
	_xf[clave] = xf
	creados += 1


func _quitar(clave: Vector4i) -> void:
	PhysicsServer3D.free_rid(_vivos[clave])
	_vivos.erase(clave)
	_xf.erase(clave)
	_derribables.erase(clave)


# ---------------------------------------------------------------- derribables

## ¿Algún carro en movimiento cerca toca un derribable? Entonces se tumba.
func _revisar_choques(p: Vector3) -> void:
	var carros: Array[Carro] = []
	var lejos := config.radio * config.radio
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c.process_mode == Node.PROCESS_MODE_DISABLED or not c.is_inside_tree():
			continue
		if c.linear_velocity.length_squared() < config.velocidad_tumbar * config.velocidad_tumbar:
			continue
		var o := c.global_position
		if Vector2(o.x - p.x, o.z - p.z).length_squared() > lejos:
			continue
		carros.append(c)
	if carros.is_empty():
		return
	for clave: Vector4i in _derribables.keys():
		var xf: Transform3D = _xf[clave]
		var forma: Shape3D = config.formas[_tipos[clave.z]]
		var r := 0.3
		if forma is CylinderShape3D:
			r = (forma as CylinderShape3D).radius
		elif forma is BoxShape3D:
			r = (forma as BoxShape3D).size.x * 0.5
		for c in carros:
			var o := c.global_position
			var cerca := c.mitad.z + r + 0.5
			if Vector2(o.x - xf.origin.x, o.z - xf.origin.z).length_squared() > cerca * cerca:
				continue
			if c.distancia_a(xf.origin) <= r + 0.05:
				_tumbar(clave, c)
				break


func _tumbar(clave: Vector4i, c: Carro) -> void:
	var xf: Transform3D = _xf[clave]
	var tipo := _tipos[clave.z]
	_quitar(clave)
	# esconder la instancia (en la MultiMesh del cuadro: la ven la lejana y PropsCercanos)
	var k := Vector2i(clave.x, clave.y)
	var datos: Dictionary = _nodos.get(k, {})
	if datos.is_empty():
		return
	var mm: MultiMesh = datos["mms"][clave.z]
	var idx: int = datos["indices"][clave.w]
	_ocultos[clave] = [mm, idx, mm.get_instance_transform(idx)]
	mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0)))
	var pc := get_parent().get_node_or_null("PropsCercanos")
	if pc and pc.has_method("refrescar"):
		pc.refrescar()
	tumbados += 1
	# el mueble suelto
	var malla: Mesh = config.mallas_derribables.get(tipo)
	if malla == null:
		return
	var b := RigidBody3D.new()
	b.name = "Suelto_" + tipo
	b.mass = config.masa_derribable
	b.collision_layer = 1 << (config.capa_ligera - 1)
	b.collision_mask = 1  # cae al piso y topa con muros; carros y jugador no lo empujan raro
	b.continuous_cd = true
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = config.formas[tipo]
	cs.position = config.centros.get(tipo, Vector3.ZERO)
	b.add_child(cs)
	add_child(b)
	b.global_transform = xf
	var v := c.linear_velocity.slide(Vector3.UP)
	b.linear_velocity = v * config.empuje_derribable + Vector3.UP * config.brinco_derribable
	b.angular_velocity = v.cross(Vector3.UP).normalized() * -minf(v.length(), 8.0)
	_sueltos.append(b)
	while _sueltos.size() > config.max_sueltos:
		var viejo: RigidBody3D = _sueltos.pop_front()
		if is_instance_valid(viejo):
			viejo.queue_free()


## Los sueltos que quedan lejos del jugador se quitan (su instancia sigue
## escondida hasta que se descargue el cuadro: tirado, no reaparece de la nada).
func _limpiar_sueltos(p: Vector3) -> void:
	var lejos := config.radio * config.radio
	for i in range(_sueltos.size() - 1, -1, -1):
		var b := _sueltos[i]
		if not is_instance_valid(b):
			_sueltos.remove_at(i)
			continue
		var o := b.global_position
		if Vector2(o.x - p.x, o.z - p.z).length_squared() > lejos:
			b.queue_free()
			_sueltos.remove_at(i)


## Regresa a su lugar las instancias escondidas del cuadro k (antes de soltarlo:
## su MultiMesh es la de la escena en caché y se vuelve a usar al recargarlo).
func _restituir(k: Vector2i) -> void:
	for clave: Vector4i in _ocultos.keys():
		if clave.x == k.x and clave.y == k.y:
			var o: Array = _ocultos[clave]
			(o[0] as MultiMesh).set_instance_transform(o[1], o[2])
			_ocultos.erase(clave)


## Para pruebas y telemetría.
func estadisticas() -> Dictionary:
	return {"cuerpos": _vivos.size(), "creados": creados, "cuadros": _nodos.size(), "costo_us": costo_us,
		"tumbados": tumbados, "sueltos": _sueltos.size()}


## Capa del mobiliario cercano (para la máscara de jugador, carros…).
static func capa_mobiliario() -> int:
	var cfg := load(RUTA_CONFIG) as ConfigColisiones
	return cfg.capa if cfg else 4


## Bits de las capas del mobiliario (normal y ligero/derribable), para quitarlos
## de una máscara (rayos de pared de los peatones).
static func mascara_mobiliario() -> int:
	var cfg := load(RUTA_CONFIG) as ConfigColisiones
	if cfg == null:
		return 1 << 3
	return (1 << (cfg.capa - 1)) | (1 << (cfg.capa_ligera - 1))
