class_name ArbolesOsm
extends Node
## Árboles de OSM con el árbol realista (docs/modelos_reales.md).
## Los cuadros ya generados traen los árboles de parques y plazas horneados en
## su malla como rombos verdes (generar_cuadros.gd, `_arbol`). El shader de la
## ciudad los oculta (`ocultar_arboles` en recursos/ciudad.gdshader) y aquí se
## ponen, en la MultiMesh de árboles de banqueta del cuadro (Mob_arbol, misma
## malla) o en una nueva si no hay, el árbol realista en las mismas posiciones
## (las del intermedio, mapa/intermedio/c_I_J.json, "arboles": [x, z, alto]).
## Así no hay que regenerar el mapa. El JSON se lee en un hilo; la altura del
## piso (Relieve) y la exclusión de monumentos, en el hilo principal.
## Parámetros en recursos/props/reales/config_arboles_osm.tres.
##
## Árboles en la calle (docs/arboles_calle.md): ni los de OSM ni los de banqueta
## horneados se plantan si su base cae en el arroyo vehicular de una calle
## (ArroyoCalles, con las calles de los 3 × 3 cuadros alrededor). A los de OSM
## que no se plantan se les quita además el tronco horneado en la colisión del
## cuadro. Si al plantar faltaban las calles de un vecino (web: aún no se baja),
## se vuelve a plantar cuando llegan. Avisa con `arboles_puestos` (ColisionesCercanas
## rehace la colisión de los de banqueta).

signal arboles_puestos(k: Vector2i, nodo: Node3D)

const RUTA := "res://mapa/intermedio/c_%d_%d.json"

@export var ciudad: Ciudad
@export var config: ConfigArbolesOsm

var _tam := 250.0
var _pendientes := {}     # Vector2i -> id de tarea en WorkerThreadPool
var _nodos := {}          # Vector2i -> Node3D del cuadro (esperando sus árboles)
var _resultados := {}     # Vector2i -> Array (escrito en el hilo)
var _mutex := Mutex.new()
var _conteo := {}         # Vector2i -> árboles puestos (medición)
var instancias := 0       ## medición: árboles puestos en los cuadros cargados
var _ajenos := {}         # id de tarea -> [k, nodo] (cuadros de otro mundo, ver preparar_ajeno)
var _ajenos_res := {}     # id de tarea -> Array (escrito en el hilo)
var _crudos := {}         # Vector2i -> Array: árboles del intermedio de los cuadros plantados
var _faltan := {}         # Vector2i -> Array[Vector2i]: vecinos sin calles al plantar
var _plantados := {}      # Vector2i -> Node3D (cuadros con sus árboles ya puestos)
var _recien: Array[Vector2i] = []   # calles registradas en el hilo (escrito con _mutex)
var _troncos := {}        # id de tarea -> [ConcavePolygonShape3D, PackedVector3Array (escrito en el hilo)]
var _en_calle := {}       # Vector2i -> árboles que no se plantaron por caer en la calle
var quitados_calle := 0   ## medición: suma de _en_calle (cuadros cargados)
var _reloj_faltan := 0.0
var _sin_intermedio := {}  # Vector2i -> Node3D: cargado sin su intermedio en disco (web)
var _reloj_intermedio := 0.0
var troncos_pedidos := 0   ## medición: filtrados de troncos lanzados / aplicados / caras quitadas
var troncos_aplicados := 0
var caras_quitadas := 0
var replantados := 0       ## medición: cuadros replantados al llegar calles de un vecino
var _leyendo_vecinos := -1   # id de tarea que lee intermedios de vecinos que faltaban
var _mob_quitados := {}    # Vector2i -> {tipo: n} muebles escondidos (MobiliarioArroyo)
var _mob_movidos := {}     # Vector2i -> puestos movidos a la banqueta
var _mob_tareas := {}      # id de tarea -> [k, nodo, origen, serie, decisiones (escritas en el hilo)]
var _mob_serie := 0
var _mob_ultima := {}      # Vector2i -> serie de la última tarea (las viejas no se aplican)
var _sin_tronco := {}      # Vector2i -> troncos de OSM quitados (para filtrar junto con las cajas)
var mob_quitados := {}     ## medición: tipo -> muebles escondidos en los cuadros cargados
var mob_movidos := 0       ## medición: puestos movidos en los cuadros cargados
var us_mobiliario := 0     ## medición: µs de MobiliarioArroyo.aplicar (acumulado)


static var _quitar_en_calle := true


## ¿Se quita el árbol (de banqueta horneado) cuya base está en `pt` (REAL)? En la
## huella de un monumento, en un despeje (Monumentos.sin_arbol), en la vía o el
## carril del Macrobús (TransporteVisible) o en el arroyo de una calle
## (ArroyoCalles; solo con las calles ya registradas). Lo usan este filtro y
## ColisionesCercanas (para no dejar troncos de colisión sin árbol).
static func quitado(pt: Vector2) -> bool:
	return ExclusionMonumentos.excluido(pt) or Monumentos.sin_arbol(pt) or TransporteVisible.excluido(pt) \
		or (_quitar_en_calle and ArroyoCalles.en_arroyo(pt))


func _ready() -> void:
	if ciudad == null or config == null or config.malla == null:
		set_process(false)
		return
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	if cfg is Dictionary:
		_tam = float(cfg.get("tamano_cuadro_m", 250.0))
	ArroyoCalles.tam = _tam
	if "--arboles-en-calle" in OS.get_cmdline_user_args():
		config = config.duplicate() as ConfigArbolesOsm
		config.quitar_en_calle = false   # pruebas: como antes (docs/arboles_calle.md)
	_quitar_en_calle = config.quitar_en_calle
	MobiliarioArroyo.activo = config.quitar_mobiliario_en_calle and not "--props-en-calle" in OS.get_cmdline_user_args()
	add_to_group("preparar_cuadros_ajenos")
	ciudad.cuadro_cargado.connect(_al_cargar)
	ciudad.cuadro_descargado.connect(_al_descargar)
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		_al_cargar(k, actuales[k])


func _al_cargar(k: Vector2i, nodo: Node3D) -> void:
	_al_descargar(k)
	var banqueta := nodo.get_node_or_null("Mob_arbol") as GeometryInstance3D
	if banqueta:
		_rango(banqueta)
	var ruta := FuenteMapa.ruta(RUTA % [k.x, k.y])
	if ruta.is_empty() or not FileAccess.file_exists(ruta):
		# web: a veces el cuadro entra antes que su intermedio (medido: 4 de 30 en
		# la prueba de árboles en la calle se quedaban sin árboles de OSM y sin
		# filtro). Se reintenta cuando llegue (ver _reintentar).
		if FuenteMapa.estado(RUTA % [k.x, k.y]) != FuenteMapa.FALTA:
			_sin_intermedio[k] = nodo
		return
	_nodos[k] = nodo
	if _pendientes.has(k):
		return  # ya se está leyendo (se descargó y volvió a cargar): mismos datos
	_pendientes[k] = WorkerThreadPool.add_task(_leer.bind(k, ruta, _vecinos(k)), false, "arboles_osm")


## Intermedios de los vecinos de k cuyas calles aún no están registradas y que
## ya están en disco ([cuadro, ruta]; ruta "" = no existe: sin calles). En la web
## no se piden: los que faltan se esperan (ver _replantar).
func _vecinos(k: Vector2i) -> Array:
	var out := []
	for n in ArroyoCalles.faltantes(k):
		if n == k:
			continue
		var r := RUTA % [n.x, n.y]
		match FuenteMapa.estado(r):
			FuenteMapa.LISTO:
				out.append([n, FuenteMapa.ruta(r)])
			FuenteMapa.FALTA:
				out.append([n, ""])
	return out


## Cuadros de otro mundo (mini mundo EN VIVO de Streaming): también llevan sus
## árboles de OSM (el shader de la ciudad esconde los rombos en todos lados).
## Lo llama streaming.gd por el grupo "preparar_cuadros_ajenos".
func preparar_ajeno(k: Vector2i, nodo: Node3D) -> void:
	var ruta := FuenteMapa.ruta(RUTA % [k.x, k.y])
	if ruta.is_empty() or not FileAccess.file_exists(ruta):
		return
	var id := WorkerThreadPool.add_task(_leer_ajeno.bind(nodo.get_instance_id(), ruta), false, "arboles_osm")
	_ajenos[id] = [k, nodo]


func _leer_ajeno(clave: int, ruta: String) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	var arboles: Array = d.get("arboles", []) if d is Dictionary else []
	# no se registran sus calles (no se olvidarían al irse el cuadro ajeno): se
	# filtra con las que haya del mundo principal
	_mutex.lock()
	_ajenos_res[clave] = arboles
	_mutex.unlock()


func _revisar_ajenos() -> void:
	for id: int in _ajenos.keys():
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var par: Array = _ajenos[id]
		_ajenos.erase(id)
		var nodo: Variant = par[1]
		var clave := 0
		if is_instance_valid(nodo):
			clave = (nodo as Node3D).get_instance_id()
		_mutex.lock()
		var arboles: Array = _ajenos_res.get(clave, [])
		_ajenos_res.erase(clave)
		_mutex.unlock()
		if is_instance_valid(nodo) and (nodo as Node3D).is_inside_tree():
			_poner(par[0], nodo, arboles, false)


## Los árboles son hijos del cuadro y se van con él; aquí solo se olvida la espera.
func _al_descargar(k: Vector2i) -> void:
	_nodos.erase(k)
	_sin_intermedio.erase(k)
	instancias -= int(_conteo.get(k, 0))
	_conteo.erase(k)
	_crudos.erase(k)
	_faltan.erase(k)
	_plantados.erase(k)
	quitados_calle -= int(_en_calle.get(k, 0))
	_en_calle.erase(k)
	_contar_mob(k, {}, 0)
	_mob_ultima.erase(k)
	_sin_tronco.erase(k)
	_podar()


## Las calles registradas solo hacen falta para los cuadros cargados y sus vecinos.
func _podar() -> void:
	if ArroyoCalles.cuantos() < 4 * maxi(1, ciudad.cuadros_actuales().size()) + 64:
		return
	var sirve := {}
	for k: Vector2i in ciudad.cuadros_actuales():
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				sirve[k + Vector2i(dx, dz)] = true
	for k: Vector2i in ArroyoCalles.registrados():
		if not sirve.has(k):
			ArroyoCalles.olvidar(k)


## En el hilo: leer el JSON (FileAccess y JSON son seguros entre hilos) y
## registrar sus calles y las de los vecinos que falten (ArroyoCalles, con candado).
func _leer(k: Vector2i, ruta: String, vecinos: Array) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	var arboles: Array = d.get("arboles", []) if d is Dictionary else []
	var nuevos: Array[Vector2i] = [k]
	if d is Dictionary:
		ArroyoCalles.registrar(k, ArroyoCalles.preparar(d.get("calles", []), d.get("cruces", [])))
	else:
		ArroyoCalles.registrar(k, {})
	for par: Array in vecinos:
		var n: Vector2i = par[0]
		if ArroyoCalles.tiene(n):
			continue
		var dv: Variant = JSON.parse_string(FileAccess.get_file_as_string(par[1])) if not (par[1] as String).is_empty() else null
		ArroyoCalles.registrar(n, ArroyoCalles.preparar(dv.get("calles", []), dv.get("cruces", [])) if dv is Dictionary else {})
		nuevos.append(n)
	_mutex.lock()
	_resultados[k] = arboles
	_recien.append_array(nuevos)
	_mutex.unlock()


func _process(_delta: float) -> void:
	if not _ajenos.is_empty():
		_revisar_ajenos()
	if not _troncos.is_empty():
		_revisar_troncos()
	if not _mob_tareas.is_empty():
		_revisar_mob()
	_vigilar_faltantes(_delta)
	if not _sin_intermedio.is_empty():
		_reintentar(_delta)
	if _pendientes.is_empty():
		_replantar()
		return
	for k: Vector2i in _pendientes.keys():
		var id: int = _pendientes[k]
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		_pendientes.erase(k)
		_mutex.lock()
		var arboles: Array = _resultados.get(k, [])
		_resultados.erase(k)
		_mutex.unlock()
		var nodo: Node3D = _nodos.get(k)
		_nodos.erase(k)
		if nodo != null and is_instance_valid(nodo) and nodo.is_inside_tree():
			_crudos[k] = arboles
			_plantados[k] = nodo
			_poner(k, nodo, arboles)
	_replantar()


## Cuadros que entraron sin su intermedio: cuando ya está en disco, se plantan.
func _reintentar(delta: float) -> void:
	_reloj_intermedio += delta
	if _reloj_intermedio < 0.5:
		return
	_reloj_intermedio = 0.0
	for k: Vector2i in _sin_intermedio.keys():
		var nodo: Variant = _sin_intermedio[k]
		var estado := FuenteMapa.estado(RUTA % [k.x, k.y])
		if not is_instance_valid(nodo) or not (nodo as Node3D).is_inside_tree() or estado == FuenteMapa.FALTA:
			_sin_intermedio.erase(k)
		elif estado == FuenteMapa.LISTO:
			_sin_intermedio.erase(k)
			_al_cargar(k, nodo)
		elif estado == FuenteMapa.NADA:
			FuenteMapa.pedir(RUTA % [k.x, k.y])


## Web: el intermedio de un vecino que faltaba puede bajarse sin que ese cuadro
## se cargue (FuenteMapa adelanta descargas). Cada segundo se revisa y, si ya está
## en disco (o el servidor no lo tiene), se lee en un hilo y se replanta.
func _vigilar_faltantes(delta: float) -> void:
	if _faltan.is_empty():
		return
	if _leyendo_vecinos >= 0:
		if not WorkerThreadPool.is_task_completed(_leyendo_vecinos):
			return
		WorkerThreadPool.wait_for_task_completion(_leyendo_vecinos)
		_leyendo_vecinos = -1
	_reloj_faltan += delta
	if _reloj_faltan < 1.0:
		return
	_reloj_faltan = 0.0
	var vistos := {}
	var lista := []
	var ya: Array[Vector2i] = []   # registradas por otro (TransporteVisible): replantar igual
	for k: Vector2i in _faltan:
		for n: Vector2i in _faltan[k]:
			if vistos.has(n):
				continue
			if ArroyoCalles.tiene(n):
				vistos[n] = true
				ya.append(n)
				continue
			vistos[n] = true
			var r := RUTA % [n.x, n.y]
			match FuenteMapa.estado(r):
				FuenteMapa.LISTO:
					lista.append([n, FuenteMapa.ruta(r)])
				FuenteMapa.FALTA:
					lista.append([n, ""])
	if not ya.is_empty():
		_mutex.lock()
		_recien.append_array(ya)
		_mutex.unlock()
	if not lista.is_empty():
		_leyendo_vecinos = WorkerThreadPool.add_task(_leer_vecinos.bind(lista), false, "arboles_osm_vecinos")


## En el hilo: registra las calles de los vecinos que faltaban.
func _leer_vecinos(vecinos: Array) -> void:
	var nuevos: Array[Vector2i] = []
	for par: Array in vecinos:
		var n: Vector2i = par[0]
		var dv: Variant = JSON.parse_string(FileAccess.get_file_as_string(par[1])) if not (par[1] as String).is_empty() else null
		ArroyoCalles.registrar(n, ArroyoCalles.preparar(dv.get("calles", []), dv.get("cruces", [])) if dv is Dictionary else {})
		nuevos.append(n)
	_mutex.lock()
	_recien.append_array(nuevos)
	_mutex.unlock()


## Cuadros plantados sin las calles de algún vecino: si ya llegaron, otra vez.
func _replantar() -> void:
	_mutex.lock()
	var recien := _recien.duplicate()
	_recien.clear()
	_mutex.unlock()
	if recien.is_empty() or _faltan.is_empty():
		return
	for k: Vector2i in _faltan.keys():
		var faltan: Array = _faltan[k]
		var antes := faltan.size()
		for n: Vector2i in recien:
			faltan.erase(n)
		if faltan.size() == antes:
			continue
		var nodo: Variant = _plantados.get(k)
		if nodo != null and is_instance_valid(nodo) and (nodo as Node3D).is_inside_tree():
			(nodo as Node3D).remove_meta("arboles_osm")
			replantados += 1
			_poner(k, nodo, _crudos.get(k, []))
		else:
			_faltan.erase(k)


func _exit_tree() -> void:
	if _leyendo_vecinos >= 0:
		WorkerThreadPool.wait_for_task_completion(_leyendo_vecinos)
		_leyendo_vecinos = -1
	for id: int in _troncos:
		WorkerThreadPool.wait_for_task_completion(id)
	_troncos.clear()
	for id: int in _mob_tareas:
		WorkerThreadPool.wait_for_task_completion(id)
	_mob_tareas.clear()
	for k: Vector2i in _pendientes:
		WorkerThreadPool.wait_for_task_completion(_pendientes[k])
	_pendientes.clear()
	for id: int in _ajenos:
		WorkerThreadPool.wait_for_task_completion(id)
	_ajenos.clear()


func _poner(k: Vector2i, nodo: Node3D, arboles: Array, contar := true) -> void:
	if nodo.has_meta("arboles_osm"):
		return
	nodo.set_meta("arboles_osm", true)
	if contar:
		var faltan: Array[Vector2i] = ArroyoCalles.faltantes(k)
		if faltan.is_empty():
			_faltan.erase(k)
			_crudos.erase(k)   # ya no se replanta: no hace falta guardarlos
		else:
			_faltan[k] = faltan
	var origen := Vector2(k.x * _tam, k.y * _tam)
	var xfs: Array[Transform3D] = []
	var tintes: Array[Color] = []
	var sin_tronco := PackedVector2Array()   # de OSM que no se plantan: su tronco horneado sobra
	var en_calle := 0
	for a in arboles:
		var real := Vector2(float(a[0]), float(a[1]))
		# mismas reglas que generar_cuadros.gd: sin árboles en la huella de un monumento
		if ExclusionMonumentos.excluido(real):
			continue  # el generador ya no lo horneó (ni tronco)
		if Monumentos.sin_arbol(real) or TransporteVisible.excluido(real):
			sin_tronco.append(real - origen)
			continue
		if config.quitar_en_calle and ArroyoCalles.en_arroyo(real):
			sin_tronco.append(real - origen)
			en_calle += 1
			continue
		var h := _azar(real, 1)
		var esc := float(a[2]) * config.escala_alto / config.alto_malla * (1.0 + (h - 0.5) * 2.0 * config.variacion_tamano)
		var ancho := esc * config.escala_ancho * (1.0 + (_azar(real, 2) - 0.5) * 2.0 * config.variacion_ancho)
		var base := Basis(Vector3.UP, _azar(real, 3) * TAU).scaled(Vector3(ancho, esc, ancho))
		var local := real - origen
		xfs.append(Transform3D(base, Vector3(local.x, Relieve.altura(real.x, real.y), local.y)))
		tintes.append(config.tinte_a.lerp(config.tinte_b, _azar(real, 4)))
	# Si el cuadro ya trae árboles de banqueta (Mob_arbol: misma malla y material),
	# van todos en la misma MultiMesh: ni un draw call más. Se arma una MultiMesh
	# nueva (la del cuadro es de la escena en caché y se comparte entre instancias).
	var banqueta := nodo.get_node_or_null("Mob_arbol") as MultiMeshInstance3D
	var previos: Array[Transform3D] = []
	# la MultiMesh horneada del cuadro (si ya se replantó, la de antes de cambiarla)
	var original: MultiMesh = banqueta.get_meta("mm_original", banqueta.multimesh) if banqueta else null
	if original and original.mesh == config.malla:
		for i in original.instance_count:
			var t := original.get_instance_transform(i)
			# los de banqueta no se excluyeron en el generador: algunos quedan dentro
			# del monumento (Catedral) y la copa realista, más ancha, se asoma por el muro
			var pt := origen + Vector2(t.origin.x, t.origin.z)
			# ni en la vía a nivel / columnas del viaducto / carril del Macrobús (TransporteVisible)
			# ni en el arroyo de otra calle (cruces, camellones angostos, Macrobús…): quitado()
			if quitado(pt):
				if _quitar_en_calle and ArroyoCalles.en_arroyo(pt):
					en_calle += 1
				continue
			previos.append(t)
	else:
		banqueta = null
	if contar:
		quitados_calle += en_calle - int(_en_calle.get(k, 0))
		_en_calle[k] = en_calle
		_quitar_troncos(nodo, sin_tronco)
		_sin_tronco[k] = sin_tronco
		# el resto del mobiliario horneado en el arroyo (postes, puestos…): mismas
		# calles; se decide en un hilo (en la web eran ~13 ms por cuadro aquí)
		var t_mob := Time.get_ticks_usec()
		var datos := MobiliarioArroyo.leer(nodo)
		us_mobiliario += Time.get_ticks_usec() - t_mob
		if not datos.is_empty():
			_mob_serie += 1
			_mob_ultima[k] = _mob_serie
			var par := [k, nodo, origen, _mob_serie, {}]
			_mob_tareas[WorkerThreadPool.add_task(_decidir_mob.bind(par, datos), false, "mobiliario_arroyo")] = par
	var otro := nodo.get_node_or_null("ArbolesOsm") as MultiMeshInstance3D
	if xfs.is_empty() and otro == null and (banqueta == null or previos.size() == original.instance_count):
		if contar:
			arboles_puestos.emit(k, nodo)
		return  # nada que agregar ni quitar
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = config.malla
	mm.instance_count = previos.size() + xfs.size()
	for i in previos.size():
		mm.set_instance_transform(i, previos[i])
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))  # banqueta: sin tinte
	for i in xfs.size():
		var t := tintes[i]
		mm.set_instance_transform(previos.size() + i, xfs[i])
		# custom.a = 1: el shader del árbol aplica el tinte (rgb = tinte / 2)
		mm.set_instance_custom_data(previos.size() + i, Color(t.r * 0.5, t.g * 0.5, t.b * 0.5, 1.0))
	var mmi := banqueta
	if mmi != null and not mmi.has_meta("mm_original"):
		mmi.set_meta("mm_original", original)
	if mmi == null:
		mmi = otro
	if mmi == null:
		mmi = MultiMeshInstance3D.new()
		mmi.name = "ArbolesOsm"
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if config.con_sombra \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nodo.add_child(mmi)
	mmi.multimesh = mm
	_rango(mmi)
	if contar:
		instancias += xfs.size() - int(_conteo.get(k, 0))
		_conteo[k] = xfs.size()
		arboles_puestos.emit(k, nodo)


## Quita de la colisión horneada del cuadro (generar_cuadros.gd: «Colision», una
## ConcavePolygonShape3D) los troncos de los árboles de OSM que no se plantan:
## 8 triángulos verticales a ≤ 0.18 m de su centro. La forma es la de la escena
## en caché (se comparte entre instancias del mismo cuadro): se marca y se hace
## una vez. Filtra en un hilo; set_faces en el principal.
func _quitar_troncos(nodo: Node3D, locales: PackedVector2Array, cajas: Array = []) -> void:
	if locales.is_empty() and cajas.is_empty():
		return
	var cs: CollisionShape3D = null
	var cuerpo := nodo.get_node_or_null("Colision")
	if cuerpo:
		for h in cuerpo.get_children():
			if h is CollisionShape3D and (h as CollisionShape3D).shape is ConcavePolygonShape3D:
				cs = h
				break
	if cs == null:
		return
	var forma := cs.shape as ConcavePolygonShape3D
	# (al replantar con más calles puede haber más: se filtra otra vez con todos)
	# (cajas: postes, semáforos y puestos de MobiliarioArroyo; van en la misma
	# tarea para que dos filtros de la misma forma no se pisen)
	if int(forma.get_meta("sin_troncos", 0)) >= locales.size() and int(forma.get_meta("sin_cajas", 0)) >= cajas.size():
		return
	forma.set_meta("sin_troncos", locales.size())
	forma.set_meta("sin_cajas", cajas.size())
	var par := [forma, PackedVector3Array()]
	troncos_pedidos += 1
	var id := WorkerThreadPool.add_task(_filtrar_troncos.bind(par, forma.get_faces(), locales, cajas), false, "arboles_osm_troncos")
	_troncos[id] = par


## En el hilo: quita los triángulos con sus tres vértices a ≤ 0.25 m (en x, z) del
## centro de un árbol quitado. Solo datos propios (las caras van copiadas).
static func _filtrar_troncos(par: Array, caras: PackedVector3Array, locales: PackedVector2Array, cajas: Array = []) -> void:
	if not cajas.is_empty():
		caras = MobiliarioArroyo.filtrar_caras(caras, cajas)
	var celdas := {}
	for p in locales:
		celdas[Vector2i(floori(p.x), floori(p.y))] = true
	var out := PackedVector3Array()
	out.resize(caras.size())
	var n := 0
	for i in range(0, caras.size() - 2, 3):
		var a := caras[i]
		var quitar := false
		if celdas.has(Vector2i(floori(a.x), floori(a.z))) or celdas.has(Vector2i(floori(a.x + 0.25), floori(a.z + 0.25))) \
				or celdas.has(Vector2i(floori(a.x - 0.25), floori(a.z - 0.25))) or celdas.has(Vector2i(floori(a.x + 0.25), floori(a.z - 0.25))) \
				or celdas.has(Vector2i(floori(a.x - 0.25), floori(a.z + 0.25))):
			for p in locales:
				var c := Vector2(p.x, p.y)
				if c.distance_to(Vector2(a.x, a.z)) <= 0.25 and c.distance_to(Vector2(caras[i + 1].x, caras[i + 1].z)) <= 0.25 \
						and c.distance_to(Vector2(caras[i + 2].x, caras[i + 2].z)) <= 0.25:
					quitar = true
					break
		if not quitar:
			out[n] = a
			out[n + 1] = caras[i + 1]
			out[n + 2] = caras[i + 2]
			n += 3
	out.resize(n)
	par[1] = out


func _revisar_troncos() -> void:
	for id: int in _troncos.keys():
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var par: Array = _troncos[id]
		_troncos.erase(id)
		var forma := par[0] as ConcavePolygonShape3D
		var caras: PackedVector3Array = par[1]
		var antes := forma.get_faces().size() if forma != null else 0
		if forma != null and caras.size() < antes:
			forma.set_faces(caras)
			troncos_aplicados += 1
			caras_quitadas += (antes - caras.size()) / 3


## ¿Se quita aquí un árbol de banqueta horneado (posición REAL)? Dentro de un


## Distancia de dibujo de los árboles (config.distancia_visible; 0 = mientras el
## cuadro esté cargado). Godot la mide para TODA la MultiMesh (no por árbol): con
## los 108–180 m de los Mob_* se apagaban árboles de banqueta a menos de 40 m de la
## cámara (medido en la glorieta de La Minerva, preset bajo). Vista (scripts/vista/vista.gd)
## la escala con su factor a partir de la meta "rango_base".
func _rango(g: GeometryInstance3D) -> void:
	g.set_meta("rango_base", config.distancia_visible)
	var factor := 1.0
	var vista := get_parent().get_node_or_null("Vista")
	if vista and vista.get("actual") and config.distancia_visible > 0.0:
		factor = float(vista.get("actual").factor_mobiliario)
	g.visibility_range_end = config.distancia_visible * factor
	g.visibility_range_end_margin = g.visibility_range_end * 0.05


## Número "al azar" estable a partir de la posición (mismo árbol cada vez).
static func _azar(p: Vector2, sal: int) -> float:
	return float(absi(hash(Vector3i(roundi(p.x * 10.0), roundi(p.y * 10.0), sal + 31))) % 100000) / 100000.0


## Medición del mobiliario escondido/movido por cuadro cargado (MobiliarioArroyo).
func _contar_mob(k: Vector2i, quitados: Dictionary, movidos: int) -> void:
	for tipo: String in _mob_quitados.get(k, {}):
		mob_quitados[tipo] = int(mob_quitados.get(tipo, 0)) - int(_mob_quitados[k][tipo])
	mob_movidos -= int(_mob_movidos.get(k, 0))
	_mob_quitados.erase(k)
	_mob_movidos.erase(k)
	if quitados.is_empty() and movidos == 0:
		return
	_mob_quitados[k] = quitados
	_mob_movidos[k] = movidos
	for tipo: String in quitados:
		mob_quitados[tipo] = int(mob_quitados.get(tipo, 0)) + int(quitados[tipo])
	mob_movidos += movidos


## En el hilo: qué muebles del cuadro estorban en el arroyo y qué se hace.
static func _decidir_mob(par: Array, datos: Dictionary) -> void:
	par[4] = MobiliarioArroyo.decidir_todo(datos, par[2])


## Hilo principal: escribe lo decidido (si sigue siendo lo último de ese cuadro),
## quita las cajas horneadas (junto con los troncos) y avisa.
func _revisar_mob() -> void:
	for id: int in _mob_tareas.keys():
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var par: Array = _mob_tareas[id]
		_mob_tareas.erase(id)
		var k: Vector2i = par[0]
		var nodo: Variant = par[1]
		if int(_mob_ultima.get(k, -1)) != int(par[3]) or not is_instance_valid(nodo) or not (nodo as Node3D).is_inside_tree():
			continue
		var t0 := Time.get_ticks_usec()
		var mob := MobiliarioArroyo.escribir(nodo, par[2], par[4])
		us_mobiliario += Time.get_ticks_usec() - t0
		_contar_mob(k, mob["quitados"], int(mob["movidos"]))
		if not (mob["sin_colision"] as Array).is_empty():
			_quitar_troncos(nodo, _sin_tronco.get(k, PackedVector2Array()), mob["sin_colision"])
		if mob["cambios"]:
			var pc := get_parent().get_node_or_null("PropsCercanos")
			if pc and pc.has_method("refrescar"):
				pc.refrescar()
			# ColisionesCercanas relee el cuadro; faroles y quien más copie Mob_*
			arboles_puestos.emit(k, nodo)
			get_tree().call_group("mobiliario_cambiado", "mobiliario_cambiado", k)
