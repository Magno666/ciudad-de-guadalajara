class_name DetallesCasas
extends Node3D
## Detalles de las casas cerca de la cámara (docs/casas.md): pretiles, cornisas
## de cantera, canales, aleros de teja, marcos de ventana, balcones de herrería,
## protecciones, varilla de castillos sin terminar, tendederos, antenas,
## parabólicas, calentadores solares y cuartos de azotea de block.
##
## Sin regenerar el mapa: los cuadros ya traen las casas horneadas (una malla por
## cuadro); aquí se leen sus huellas del intermedio (mapa/intermedio/c_I_J.json,
## que en la web ya bajó con el cuadro) y, en un hilo, se calcula dónde va cada
## detalle con las mismas reglas que scripts/herramientas/generar_cuadros.gd
## (color del muro, bahías, ventanas, altura de la azotea con el relieve). El
## estilo sale de la colonia ("zona" del intermedio): colonial (Centro y barrios
## antiguos), popular (autoconstrucción), residencial (Chapalita, Providencia…),
## edificio y bodega.
##
## Dibujo: UNA MultiMesh por tipo de detalle para toda la ciudad (≈13 draw calls
## en total), rearmada al moverse la cámara `paso_m`, con los detalles de las
## celdas a menos del radio de su tipo. Las instancias van en coordenadas REALES
## y el nodo se pone en -origen (Ciudad.a_escena), así rearmar es solo pegar
## arreglos ya hechos.
## Parámetros en recursos/casas/config_detalles_casas.tres.

const RUTA := "res://mapa/intermedio/c_%d_%d.json"
const FLOTANTES := 20  # 12 de la transformación + 4 de color (blanco) + 4 de custom data por instancia
const CON_REMATE := ["templo"]  # mismos que generar_cuadros.gd: nave sin ventanas de casa

@export var ciudad: Ciudad
@export var config: ConfigDetallesCasas
@export var material: Material
## Material de los cables (sin descarte de caras).
@export var material_cables: Material

## Apagado = no se dibuja nada (las pruebas lo usan para comparar antes/después).
var activo := true:
	set(v):
		activo = v
		visible = v
		_sucio = true

## Partir cada tipo en 4 sectores alrededor de la cámara (descarte por frustum a
## cambio de más draw calls). Lo toma de la config; las pruebas lo cambian.
var sectores := false:
	set(v):
		sectores = v
		_sucio = true

var _tam := 250.0
var _piso := 3.3
var _bahia := 3.6
var _paleta: Array[Color] = []
var _mmi := {}           # tipo -> [4 MultiMeshInstance3D] (sectores)
var _radios := {}        # tipo -> radio efectivo (m)
var _datos := {}         # Vector2i cuadro -> {"celdas": {Vector2i: {tipo: PackedFloat32Array}}}
var _pendientes := {}    # Vector2i -> id de tarea
var _resultados := {}    # Vector2i -> Dictionary (escrito en el hilo)
var _mutex := Mutex.new()
var _ultimo := Vector3(INF, INF, INF)
var _sucio := true
var _relieve := false
var _n_rel := 33
var _paso_rel := 7.8125
var _colonial: Array = []      # [[prefijo, municipio], …] normalizados
var _residencial: Array = []
var _hay_prueba := false
var _cargados := {}      # Vector2i -> Node3D: cuadros que Ciudad tiene cargados
var _revisar := true
var _centro_revision := Vector3(INF, INF, INF)
var _radio_max := 0.0

## Medición: instancias dibujadas por tipo, total y ms del último rearmado.
var instancias := {}
var instancias_total := 0
var ms_rearmar := 0.0
var ms_calculo_total := 0.0
var cuadros_calculados := 0


var _rehacer := {}   # Vector2i -> true: su cálculo en curso usó postes que ya se escondieron


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--casas-prueba="):
			_hay_prueba = true
			var prueba: Node = load("res://scripts/pruebas/prueba_casas.gd").new()
			prueba.name = "PruebaCasas"
			prueba.set("detalles", self)
			get_parent().add_child.call_deferred(prueba)
	if ciudad == null or config == null:
		set_process(false)
		return
	preparar_datos()
	var factor := config.factor_celular if PerfilCelular.activo() else 1.0
	for tipo: String in KitCasas.TIPOS:
		_radios[tipo] = float(config.radios.get(tipo, 120.0)) * factor
		_radio_max = maxf(_radio_max, _radios[tipo])
		var malla := KitCasas.malla(tipo)
		malla.surface_set_material(0, material_cables if tipo == "cable" and material_cables else material)
		var lista: Array[MultiMeshInstance3D] = []
		# 4 sectores (cuadrantes alrededor de la cámara al rearmar): así el motor
		# descarta los que quedan detrás. Sin sectores solo se usa el primero.
		for q in 4:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			# Con custom data SIN colores, el renderer Compatibility leía el color de la
			# instancia de la transformación (pretiles verdes, herrería blanca): se
			# mandan colores blancos (no cambian nada) y el tinte va en custom data.
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = malla
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Detalle_%s_%d" % [tipo, q]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tipo in config.con_sombra \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			lista.append(mmi)
		_mmi[tipo] = lista
		instancias[tipo] = 0
	sectores = config.sectores
	position = -ciudad.origen
	ciudad.cuadro_cargado.connect(_al_cargar)
	ciudad.cuadro_descargado.connect(_al_descargar)
	ciudad.origen_movido.connect(func(_d: Vector3) -> void:
		position = -ciudad.origen)
	add_to_group("mobiliario_cambiado")   # ArbolesOsm esconde postes que caen en la calle (cables)
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		_al_cargar(k, actuales[k])


## Lo que el cálculo necesita (también lo usa scripts/herramientas/medir_casas.gd sin juego).
func preparar_datos() -> void:
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	if cfg is Dictionary:
		_tam = float(cfg.get("tamano_cuadro_m", 250.0))
		_piso = float(cfg["edificios"]["altura_por_piso"])
		_bahia = float(cfg["texturas"]["ancho_bahia_m"])
		for c in cfg["edificios"]["colores_fachada"]:
			_paleta.append(Color(c[0], c[1], c[2]))
	if _paleta.is_empty():
		_paleta.append(Color(0.85, 0.82, 0.76))
	_colonial = _normalizar_lista(config.colonias_colonial)
	_residencial = _normalizar_lista(config.colonias_residencial)
	# inicializar en el hilo principal lo estático que el hilo va a leer
	ExclusionMonumentos.hay()
	_relieve = Relieve.activo()
	_n_rel = Relieve.muestras_por_lado()
	_paso_rel = Relieve.paso()


## Cuadros sin calcular todavía (para las pruebas: esperar a que acaben).
func pendientes() -> int:
	return _pendientes.size()


func _al_cargar(k: Vector2i, nodo: Node3D) -> void:
	_cargados[k] = nodo
	_revisar = true


## Calcula los cuadros cargados que quedan a alcance de la cámara y suelta los
## que se alejaron (memoria: ~250–500 KB por cuadro de detalles).
func _revisar_alcance(p: Vector3) -> void:
	_revisar = false
	_centro_revision = p
	var c2 := Vector2(p.x, p.z)
	for k: Vector2i in _cargados:
		var d := _dist_cuadro(k, c2)
		if d <= _radio_max + config.paso_m * 2.0:
			if not _datos.has(k) and not _pendientes.has(k):
				_empezar(k)
		elif d > _radio_max + config.margen_soltar_m and _datos.has(k):
			_datos.erase(k)
			_sucio = true


func _dist_cuadro(k: Vector2i, c2: Vector2) -> float:
	var caja := Rect2(k.x * _tam, k.y * _tam, _tam, _tam)
	var cerca := Vector2(clampf(c2.x, caja.position.x, caja.end.x), clampf(c2.y, caja.position.y, caja.end.y))
	return cerca.distance_to(c2)


func _empezar(k: Vector2i) -> void:
	var ruta := FuenteMapa.ruta(RUTA % [k.x, k.y])
	if ruta.is_empty() or not FileAccess.file_exists(ruta):
		return
	# alturas del cuadro y sus vecinos (Relieve no es seguro entre hilos)
	var alturas := {}
	if _relieve:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var a := Relieve.cuadro(k + Vector2i(dx, dz))
				if not a.is_empty():
					alturas[Vector2i(dx, dz)] = a
	# postes del cuadro y sus vecinos cargados (Mob_poste del generador), para los cables
	var postes := []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var kk := k + Vector2i(dx, dz)
			var nodo: Variant = _cargados.get(kk)
			if nodo == null or not is_instance_valid(nodo):
				continue
			var mmi := (nodo as Node3D).get_node_or_null("Mob_poste") as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var esq := Vector3(kk.x * _tam, 0.0, kk.y * _tam)
			for i in mmi.multimesh.instance_count:
				var t := mmi.multimesh.get_instance_transform(i)
				if absf(t.basis.determinant()) < 1e-6:
					continue  # escondido (en la calle: MobiliarioArroyo)
				postes.append([esq + t.origin, t.basis.x.normalized(), t.basis.z.normalized(), kk == k])
	_pendientes[k] = WorkerThreadPool.add_task(_calcular.bind(k, ruta, alturas, postes), false, "detalles_casas")


func _al_descargar(k: Vector2i) -> void:
	_cargados.erase(k)
	if _datos.erase(k):
		_sucio = true


func _exit_tree() -> void:
	for k: Vector2i in _pendientes:
		WorkerThreadPool.wait_for_task_completion(_pendientes[k])
	_pendientes.clear()


func _process(_delta: float) -> void:
	if not _pendientes.is_empty():
		for k: Vector2i in _pendientes.keys():
			var id: int = _pendientes[k]
			if not WorkerThreadPool.is_task_completed(id):
				continue
			WorkerThreadPool.wait_for_task_completion(id)
			_pendientes.erase(k)
			_mutex.lock()
			var r: Variant = _resultados.get(k)
			_resultados.erase(k)
			_mutex.unlock()
			if _rehacer.has(k):
				_rehacer.erase(k)   # se calculó con postes que ya no están: otra vez
				_revisar = true
				continue
			if r != null and _cargados.has(k):
				_datos[k] = r
				ms_calculo_total += float(r["ms"])
				cuadros_calculados += 1
				_sucio = true
	if not activo:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := ciudad.a_real(cam.global_position)
	if _revisar or Vector2(p.x - _centro_revision.x, p.z - _centro_revision.z).length() > config.paso_m:
		_revisar_alcance(p)
	if _sucio or Vector2(p.x - _ultimo.x, p.z - _ultimo.z).length() > config.paso_m:
		_rearmar(p)


## Junta en cada MultiMesh los detalles de las celdas cercanas a la cámara.
func _rearmar(p: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	_ultimo = p
	_sucio = false
	var radio_max := _radio_max
	var medio := config.celda_m * 0.5
	var holgura := medio * 1.42  # medio diagonal de la celda
	var buf := {}  # tipo -> [4 sectores] -> Array de pedazos (PackedFloat32Array) de las celdas cercanas
	for tipo: String in _radios:
		buf[tipo] = [[], [], [], []]
	var c2 := Vector2(p.x, p.z)
	for k: Vector2i in _datos:
		var caja := Rect2(k.x * _tam, k.y * _tam, _tam, _tam)
		var cerca := Vector2(clampf(c2.x, caja.position.x, caja.end.x), clampf(c2.y, caja.position.y, caja.end.y))
		if cerca.distance_to(c2) > radio_max + config.paso_m:
			continue
		var celdas: Dictionary = _datos[k]["celdas"]
		for cel: Vector2i in celdas:
			var centro := Vector2((cel.x + 0.5) * config.celda_m, (cel.y + 0.5) * config.celda_m)
			var d := centro.distance_to(c2) - holgura
			var tipos: Dictionary = celdas[cel]
			var q := 0
			if sectores:
				q = (1 if centro.x >= c2.x else 0) + (2 if centro.y >= c2.y else 0)
			for tipo: String in tipos:
				if d <= _radios[tipo]:
					(buf[tipo][q] as Array).append(tipos[tipo])
	instancias_total = 0
	for tipo: String in buf:
		var n_tipo := 0
		for q in 4:
			var datos := PackedFloat32Array()
			for pedazo: PackedFloat32Array in buf[tipo][q]:
				datos.append_array(pedazo)
			var mm: MultiMesh = (_mmi[tipo][q] as MultiMeshInstance3D).multimesh
			var n := datos.size() / FLOTANTES
			if mm.instance_count != n:
				mm.instance_count = n
			if n > 0:
				mm.buffer = datos
			n_tipo += n
		instancias[tipo] = n_tipo
		instancias_total += n_tipo
	ms_rearmar = (Time.get_ticks_usec() - t0) / 1000.0


# ---------------------------------------------------------------------------
# En el hilo: del intermedio a las instancias de cada celda.
# ---------------------------------------------------------------------------

## Sin hilo, para la herramienta de medición: {"celdas": …, "ms": …}.
func calcular_ya(k: Vector2i, ruta: String, alturas: Dictionary, postes: Array = []) -> Dictionary:
	_calcular(k, ruta, alturas, postes)
	return _resultados.get(k, {})


func _calcular(k: Vector2i, ruta: String, alturas: Dictionary, postes: Array = []) -> void:
	var t0 := Time.get_ticks_usec()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	var celdas := {}
	if d is Dictionary:
		var estilos_zona := _estilos_zona(d.get("zona", {}))
		var zona: Dictionary = d.get("zona", {})
		# sin huellas de monumento que toquen el cuadro no hace falta revisar cada edificio
		var con_excl := not ExclusionMonumentos.firma_cuadro(k.x, k.y, _tam).is_empty()
		var fachadas := {}  # celda de 10 m -> [[p, q, base, alto, normal], …] (para las acometidas)
		for e: Dictionary in d.get("edificios", []):
			_edificio(e, k, zona, estilos_zona, alturas, celdas, fachadas, con_excl)
		if not postes.is_empty():
			_cables(postes, fachadas, celdas)
	var r := {"celdas": celdas, "ms": (Time.get_ticks_usec() - t0) / 1000.0}
	_mutex.lock()
	_resultados[k] = r
	_mutex.unlock()


## Estilo de cada nombre de colonia del intermedio ("zona": nombres [[colonia, cp, municipio]]).
func _estilos_zona(zona: Dictionary) -> Array:
	var res := []
	for nom in zona.get("nombres", []):
		var col := _normal(str(nom[0]))
		var mun := _normal(str(nom[2])) if (nom as Array).size() > 2 else ""
		var est := "popular"
		if _coincide(col, mun, _colonial):
			est = "colonial"
		elif _coincide(col, mun, _residencial):
			est = "residencial"
		res.append(est)
	return res


func _coincide(col: String, mun: String, lista: Array) -> bool:
	for par: Array in lista:
		if col.begins_with(par[0]) and (par[1] == "" or mun == par[1]):
			return true
	return false


func _normalizar_lista(l: PackedStringArray) -> Array:
	var r := []
	for s in l:
		var partes := s.split("|")
		r.append([_normal(partes[0]), _normal(partes[1]) if partes.size() > 1 else ""])
	return r


static func _normal(s: String) -> String:
	s = s.to_upper().strip_edges()
	for par in [["Á", "A"], ["É", "E"], ["Í", "I"], ["Ó", "O"], ["Ú", "U"], ["Ü", "U"], ["Ñ", "N"]]:
		s = s.replace(par[0], par[1])
	return s


## Número "al azar" estable 0..1 por edificio y uso.
static func _r(semilla: int, sal: int) -> float:
	return float(absi(hash(Vector2i(semilla % 1000003, sal))) % 100000) / 100000.0


## Altura del terreno en (x, z) reales: copia de Relieve.altura() sobre las
## alturas del cuadro k y sus vecinos (sin vecino, se toma la orilla del propio).
func _altura(alturas: Dictionary, k: Vector2i, x: float, z: float) -> float:
	if alturas.is_empty():
		return 0.0
	var i := floori(x / _tam)
	var j := floori(z / _tam)
	var dk := Vector2i(i, j) - k
	if not alturas.has(dk):
		i = k.x
		j = k.y
		x = clampf(x, i * _tam, (i + 1) * _tam - 0.001)
		z = clampf(z, j * _tam, (j + 1) * _tam - 0.001)
		dk = Vector2i.ZERO
		if not alturas.has(dk):
			return 0.0
	var a: PackedFloat32Array = alturas[dk]
	var n := _n_rel
	var u := (x - i * _tam) / _paso_rel
	var v := (z - j * _tam) / _paso_rel
	var c := mini(int(u), n - 2)
	var f := mini(int(v), n - 2)
	var fu := u - c
	var fv := v - f
	var m := f * n + c
	var h10 := a[m + 1]
	var h01 := a[m + n]
	if fu + fv <= 1.0:
		var h00 := a[m]
		return h00 + (h10 - h00) * fu + (h01 - h00) * fv
	var h11 := a[m + n + 1]
	return h11 + (h01 - h11) * (1.0 - fu) + (h10 - h11) * (1.0 - fv)


func _meter(celdas: Dictionary, cel: Vector2i, tipo: String, b: Basis, o: Vector3, custom: Color) -> void:
	var tipos: Dictionary = celdas.get(cel, {})
	if tipos.is_empty():
		celdas[cel] = tipos
	var arr: PackedFloat32Array = tipos.get(tipo, PackedFloat32Array())
	tipos.erase(tipo)  # que el arreglo quede con una sola referencia: se agrega sin copiarlo
	arr.append_array(PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, o.x,
		b.x.y, b.y.y, b.z.y, o.y,
		b.x.z, b.y.z, b.z.z, o.z,
		1.0, 1.0, 1.0, 1.0,
		custom.r, custom.g, custom.b, custom.a]))
	tipos[tipo] = arr


func _edificio(e: Dictionary, k: Vector2i, zona: Dictionary, estilos_zona: Array, alturas: Dictionary, celdas: Dictionary,
		fachadas: Dictionary, con_excl := true) -> void:
	var puntos: Array = e.get("p", [])
	var n := puntos.size()
	if n < 3:
		return
	if con_excl and ExclusionMonumentos.excluido_edificio(e):
		return
	var giro := ""
	if e.has("tiendas") and not (e["tiendas"] as Array).is_empty():
		giro = str(e["tiendas"][0][0])
	elif e.has("tienda"):
		giro = str(e["tienda"])
	if giro in CON_REMATE:
		return
	var pol := PackedVector2Array()
	pol.resize(n)
	var centro := Vector2.ZERO
	for m in n:
		pol[m] = Vector2(float(puntos[m][0]), float(puntos[m][1]))
		centro += pol[m]
	centro /= n
	var area2 := 0.0
	for m in n:
		area2 += pol[m].x * pol[(m + 1) % n].y - pol[(m + 1) % n].x * pol[m].y
	var signo := -1.0 if area2 > 0.0 else 1.0
	var area := absf(area2) * 0.5
	var semilla := absi(hash(str(e["id"])))
	var alto := float(e["h"])
	var pisos := maxi(1, roundi(alto / _piso))
	# estilo: colonia de la celda de la zona donde cae el centro
	var estilo := "popular"
	var paso_z := float(zona.get("paso", 50.0))
	var nz := maxi(1, roundi(_tam / paso_z))
	var ci := clampi(floori((centro.x - k.x * _tam) / paso_z), 0, nz - 1)
	var cj := clampi(floori((centro.y - k.y * _tam) / paso_z), 0, nz - 1)
	var lista_celdas: Array = zona.get("celdas", [])
	if cj * nz + ci < lista_celdas.size():
		var idx := int(lista_celdas[cj * nz + ci])
		if idx >= 0 and idx < estilos_zona.size():
			estilo = estilos_zona[idx]
	if estilo != "colonial":
		if pisos >= config.pisos_edificio:
			estilo = "edificio"
		elif area >= config.area_bodega_m2 and pisos <= 2:
			estilo = "bodega"
	var P: Dictionary = config.estilos.get(estilo, {})
	# base: igual que generar_cuadros.gd (_edificio)
	var base := 0.0
	if _relieve:
		var h_min := INF
		var h_max := -INF
		for m in n:
			var pa := pol[m]
			var pb := pol[(m + 1) % n]
			var pasos := maxi(1, ceili(pa.distance_to(pb) / _paso_rel))
			for s in pasos:
				var q := pa.lerp(pb, float(s) / pasos)
				var hh := _altura(alturas, k, q.x, q.y)
				h_min = minf(h_min, hh)
				h_max = maxf(h_max, hh)
		base = h_min + minf((h_max - h_min) * 0.3, 1.2)
	var top := base + alto
	var col := _paleta[semilla % _paleta.size()]
	var desgaste := _r(semilla, 99)
	var tinte_muro := Color(col.r, col.g, col.b, desgaste)
	var cel := Vector2i(floori(centro.x / config.celda_m), floori(centro.y / config.celda_m))
	var oc := {}
	for par in e.get("oc", []):
		oc[int(par[0])] = float(par[1])
	var frente := int(e.get("f", -1))

	var con_pretil := _r(semilla, 1) < float(P.get("pretil", 0.0))
	var con_cornisa := _r(semilla, 2) < float(P.get("cornisa", 0.0)) and pisos >= 1
	var con_entrepiso := con_cornisa and _r(semilla, 3) < float(P.get("entrepiso", 0.0)) / maxf(float(P.get("cornisa", 1.0)), 0.01)
	var con_canal := con_cornisa and _r(semilla, 4) < float(P.get("canal", 0.0))
	var con_alero := _r(semilla, 5) < float(P.get("alero", 0.0)) and pisos <= 2
	var con_marco := _r(semilla, 6) < float(P.get("marco", 0.0))
	var con_balcon := _r(semilla, 7) < float(P.get("balcon", 0.0))
	var con_proteccion := _r(semilla, 8) < float(P.get("proteccion", 0.0))
	var con_varilla := not con_pretil and pisos <= 3 and _r(semilla, 9) < float(P.get("varilla", 0.0))
	var rango: Array = config.alto_pretil.get(estilo, [0.5, 0.9])
	var alto_pretil := lerpf(float(rango[0]), float(rango[1]), _r(semilla, 10))
	var g := config.grueso_pretil_m
	var cantera := config.color_cantera if _r(semilla, 11) < 0.7 else config.color_cantera_gris
	var col_marco := cantera if estilo == "colonial" else (config.color_marco_residencial if estilo == "residencial" else config.color_cantera_gris)
	var col_cornisa := cantera if estilo == "colonial" else col.lightened(0.15)
	var colonial_alto := semilla % 3 == 0  # misma regla que el generador (cas_alto)
	var rx := config.colonial_x if colonial_alto else config.ventana_x
	var ry := config.colonial_y if colonial_alto else config.ventana_y
	var largo_max := 0.0
	var arista_larga := 0

	for m in n:
		var p := pol[m]
		var q := pol[(m + 1) % n]
		var largo := p.distance_to(q)
		if largo < 0.05:
			continue
		if largo > largo_max:
			largo_max = largo
			arista_larga = m
		var tapado := float(oc.get(m, 0.0))
		if tapado >= alto - 0.05:
			continue
		var dir2 := (q - p) / largo
		var nrm := Vector3(-dir2.y, 0, dir2.x) * signo  # hacia afuera (como el generador)
		# base derecha (X, arriba, afuera): sin reflejo, si no se voltean las caras
		var dir := Vector3(nrm.z, 0, -nrm.x)
		var a := Vector3(p.x, 0, p.y) if dir.dot(Vector3(dir2.x, 0, dir2.y)) > 0.0 else Vector3(q.x, 0, q.y)
		if tapado < 3.0 and largo >= 2.0:
			var cf := Vector2i(floori((p.x + q.x) * 0.5 / 10.0), floori((p.y + q.y) * 0.5 / 10.0))
			if not fachadas.has(cf):
				fachadas[cf] = []
			fachadas[cf].append([p, q, base, alto, Vector2(nrm.x, nrm.z)])
		if con_pretil and largo >= 0.6:
			_meter(celdas, cel, "pretil", Basis(dir * (largo + 2.0 * g), Vector3.UP * (alto_pretil + 0.05), nrm * g),
				a - dir * g + nrm * 0.02 + Vector3.UP * (top - 0.05), tinte_muro)
		if con_cornisa and tapado < alto - 0.6 and largo >= 1.0:
			_meter(celdas, cel, "cornisa", Basis(dir * (largo + 0.6), Vector3.UP, nrm),
				a - dir * 0.3 + Vector3.UP * top, Color(col_cornisa.r, col_cornisa.g, col_cornisa.b, desgaste))
			if con_canal and largo >= 4.0:
				var cada := maxi(1, roundi(largo / (_bahia * 2.0)))
				for s in cada:
					var pc := p.lerp(q, (s + 0.5) / cada)
					_meter(celdas, cel, "canal", Basis(dir, Vector3.UP, nrm), Vector3(pc.x, top - 0.22, pc.y),
						Color(cantera.r, cantera.g, cantera.b, desgaste))
		if con_entrepiso and largo >= 1.0:
			for f in range(1, pisos):
				var y := f * _piso
				if y > tapado + 0.3 and y < alto - 0.5:
					_meter(celdas, cel, "cornisa", Basis(dir * (largo + 0.3), Vector3.UP * 0.4, nrm * 0.35),
						a - dir * 0.15 + Vector3.UP * (base + y + 0.12), Color(col_cornisa.r, col_cornisa.g, col_cornisa.b, desgaste))
		# ventanas de los pisos altos (las de la casilla del atlas: mismas bahías que el generador)
		if alto > _piso + 0.1 and largo >= 1.5 and pisos <= config.pisos_max_ventanas \
				and (con_marco or con_balcon or con_proteccion):
			var bahias := maxi(1, roundi(largo / _bahia))
			var bw := largo / bahias
			var w := (rx.y - rx.x) * bw
			var h := ry.y - ry.x
			var f := 1
			while (f + 1) * _piso <= alto + 0.01:
				var y0 := f * _piso
				if y0 + ry.x >= tapado:
					for b in bahias:
						var pc := p.lerp(q, (b + 0.5) / bahias)
						var o := Vector3(pc.x, base + y0 + ry.x, pc.y)
						var hb := _r(semilla + m * 131 + f * 17, b + 20)
						if con_marco:
							_meter(celdas, cel, "marco", Basis(dir * w, Vector3.UP * h, nrm), o,
								Color(col_marco.r, col_marco.g, col_marco.b, desgaste))
						if colonial_alto and con_balcon and hb < 0.85:
							_meter(celdas, cel, "balcon", Basis(dir * (w + 0.4), Vector3.UP, nrm), o,
								Color(cantera.r, cantera.g, cantera.b, desgaste))
						elif not colonial_alto and con_proteccion and hb < 0.9:
							_meter(celdas, cel, "proteccion", Basis(dir * (w + 0.06), Vector3.UP * (h + 0.04), nrm),
								o - Vector3.UP * 0.02, tinte_muro)
				f += 1
		if con_alero and m == frente and largo >= 3.0 and tapado < 0.1:
			var y_al := top - 0.55 if pisos <= 1 else base + _piso - 0.05
			_meter(celdas, cel, "alero", Basis(dir * largo, Vector3.UP, nrm), a + Vector3.UP * y_al, tinte_muro)

	# ---- azotea ----
	if area < 14.0:
		return
	var y_az := top
	var usados: Array[Vector2] = []
	usados.append(centro.lerp(pol[semilla % n], 0.55))  # ahí va el tinaco del generador
	if con_varilla:
		var puestas := 0
		for m in n:
			if puestas >= 8:
				break
			var v := pol[m]
			var hacia := (centro - v).normalized()
			_meter(celdas, cel, "varilla", Basis(Vector3.UP, _r(semilla, 30 + m) * TAU), Vector3(v.x, y_az, v.y) + Vector3(hacia.x, 0, hacia.y) * 0.14,
				Color(1, 1, 1, desgaste))
			puestas += 1
	var dir_larga := (pol[(arista_larga + 1) % n] - pol[arista_larga]).normalized()
	var giro_largo := atan2(-dir_larga.y, dir_larga.x)
	var orden := [["cuarto", 1.7], ["tendedero", 1.0], ["calentador", 1.2], ["antena", 0.4]]
	for o_i in orden.size():
		var tipo: String = orden[o_i][0]
		var holgura: float = orden[o_i][1]
		if _r(semilla, 40 + o_i) >= float(P.get(tipo, 0.0)):
			continue
		if tipo == "cuarto" and (pisos > 3 or area < 45.0):
			continue
		var lugar := _lugar_azotea(pol, centro, semilla, 50 + o_i, holgura, usados, tipo == "tendedero", dir_larga)
		if lugar.x == INF:
			continue
		usados.append(lugar)
		var giro_t := giro_largo
		if tipo == "calentador":
			giro_t = (_r(semilla, 60) - 0.5) * 0.5  # mirando al sur (+z), un poco chueco
		elif tipo == "antena":
			giro_t = _r(semilla, 61) * TAU
		elif tipo == "cuarto":
			giro_t = giro_largo + PI * float(semilla % 2)
		var col_t := tinte_muro if tipo != "cuarto" else Color(1, 1, 1, desgaste)
		_meter(celdas, cel, tipo, Basis(Vector3.UP, giro_t), Vector3(lugar.x, y_az, lugar.y), col_t)
		if tipo == "cuarto" and _r(semilla, 62) < 0.6:
			var bc := Basis(Vector3.UP, giro_t)
			for esq in [Vector3(-1.2, 0, -1.2), Vector3(1.2, 0, -1.2), Vector3(1.2, 0, 1.2), Vector3(-1.2, 0, 1.2)]:
				_meter(celdas, cel, "varilla", Basis(Vector3.UP, _r(semilla, 63) * TAU),
					Vector3(lugar.x, y_az + 2.55, lugar.y) + bc * esq, Color(1, 1, 1, desgaste))
	# parabólica: en la orilla de la azotea, mirando hacia afuera (al sur si se puede)
	if _r(semilla, 70) < float(P.get("parabolica", 0.0)):
		var mejor := -1
		var mejor_s := -INF
		for m in n:
			var p := pol[m]
			var q := pol[(m + 1) % n]
			if p.distance_to(q) < 2.0:
				continue
			var d2 := (q - p).normalized()
			var nr := Vector2(-d2.y, d2.x) * signo
			var s := nr.y + _r(semilla, 71 + m) * 0.8  # +z = sur
			if s > mejor_s:
				mejor_s = s
				mejor = m
		if mejor >= 0:
			var p := pol[mejor]
			var q := pol[(mejor + 1) % n]
			var d2 := (q - p).normalized()
			var nr := Vector2(-d2.y, d2.x) * signo
			var pc := p.lerp(q, 0.25 + 0.5 * _r(semilla, 72)) - nr * 0.45
			var giro_p := atan2(nr.x, nr.y)  # +Z de la malla hacia afuera
			_meter(celdas, cel, "parabolica", Basis(Vector3.UP, giro_p), Vector3(pc.x, y_az, pc.y), Color(1, 1, 1, desgaste))


## Punto de la azotea para un objeto de radio `holgura` (lejos de las orillas y
## de lo ya puesto). Con `alargado` (tendedero de 3.2 m) prueba también sus puntas.
func _lugar_azotea(pol: PackedVector2Array, centro: Vector2, semilla: int, sal: int, holgura: float,
		usados: Array[Vector2], alargado: bool, dir: Vector2) -> Vector2:
	var n := pol.size()
	for intento in 6:
		var v := pol[(semilla / 7 + sal * 3 + intento) % n]
		var t := 0.2 + 0.45 * _r(semilla, sal * 10 + intento)
		var lugar := centro.lerp(v, t)
		var puntos := [lugar]
		if alargado:
			puntos.append(lugar + dir * 1.6)
			puntos.append(lugar - dir * 1.6)
		var ok := true
		for pt: Vector2 in puntos:
			if not Geometry2D.is_point_in_polygon(pt, pol) or _dist_orilla(pt, pol) < (0.5 if alargado else holgura):
				ok = false
				break
		if not ok:
			continue
		for u in usados:
			if u.distance_to(lugar) < holgura + 1.4:
				ok = false
				break
		if ok:
			return lugar
	return Vector2(INF, INF)


static func _dist_orilla(pt: Vector2, pol: PackedVector2Array) -> float:
	var m := INF
	for i in pol.size():
		var c := Geometry2D.get_closest_point_to_segment(pt, pol[i], pol[(i + 1) % pol.size()])
		m = minf(m, c.distance_to(pt))
	return m


## Cables de luz y teléfono entre postes vecinos de la misma banqueta, y
## acometidas de cada poste a las fachadas de enfrente (la maraña de cables de
## cualquier calle de GDL). Solo para los postes del propio cuadro.
## Postes: [posición real, eje X (a lo largo de la banqueta), eje Z (hacia las casas), propio].
func _cables(postes: Array, fachadas: Dictionary, celdas: Dictionary) -> void:
	var alturas_cable := [7.05, 6.6, 6.2]
	for i in postes.size():
		var pi: Array = postes[i]
		if not pi[3]:
			continue
		var o: Vector3 = pi[0]
		var ex: Vector3 = pi[1]
		var ez: Vector3 = pi[2]
		var sem := absi(hash(Vector2i(roundi(o.x * 10.0), roundi(o.z * 10.0))))
		var cel := Vector2i(floori(o.x / config.celda_m), floori(o.z / config.celda_m))
		# vecino hacia +X en la misma banqueta
		var mejor := -1
		var mejor_d := INF
		for j in postes.size():
			if j == i:
				continue
			var pj: Array = postes[j]
			var dv: Vector3 = pj[0] - o
			dv.y = 0.0
			var dist := dv.length()
			if dist < 10.0 or dist > config.cable_max_m or dist >= mejor_d:
				continue
			if dv.normalized().dot(ex) < 0.95 or (pj[2] as Vector3).dot(ez) < 0.7:
				continue
			mejor = j
			mejor_d = dist
		if mejor >= 0:
			var fin: Vector3 = postes[mejor][0]
			for c in alturas_cable.size():
				var lado := ez * (0.12 if c % 2 == 0 else -0.12)
				var a: Vector3 = o + Vector3.UP * alturas_cable[c] + lado
				var b: Vector3 = fin + Vector3.UP * alturas_cable[c] + lado
				var caida := 0.25 + mejor_d * (0.012 + 0.01 * _r(sem, c))
				_meter(celdas, cel, "cable", Basis(b - a, Vector3.UP * caida, ez), a, Color(0, 0, 0, 0))
		# acometidas: a 1–3 fachadas cercanas del lado de las casas
		var cf := Vector2i(floori(o.x / 10.0), floori(o.z / 10.0))
		var puestas := 0
		var tope := 1 + sem % 3
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				if puestas >= tope:
					break
				for f: Array in fachadas.get(cf + Vector2i(dx, dz), []):
					if puestas >= tope:
						break
					var cp := Geometry2D.get_closest_point_to_segment(Vector2(o.x, o.z), f[0], f[1])
					var dv := cp - Vector2(o.x, o.z)
					var dist := dv.length()
					if dist < 3.0 or dist > config.acometida_max_m:
						continue
					if (f[4] as Vector2).dot(-dv / dist) < 0.5:  # la fachada debe mirar al poste
						continue
					if _r(sem, 200 + puestas + dx * 7 + dz * 13) > 0.55:
						continue
					var y_f: float = float(f[2]) + minf(float(f[3]) - 0.4, 3.0 + 1.5 * _r(sem, 300 + puestas))
					var a := o + Vector3.UP * 6.8 + ez * 0.1
					var b := Vector3(cp.x, y_f, cp.y) + Vector3((f[4] as Vector2).x, 0, (f[4] as Vector2).y) * 0.05
					_meter(celdas, cel, "cable", Basis(b - a, Vector3.UP * (0.15 + dist * 0.02), ez), a, Color(0, 0, 0, 0))
					puestas += 1


## ArbolesOsm escondió postes del cuadro k (caían en el arroyo): los cables de k
## y sus vecinos se vuelven a calcular (los postes de un vecino también cuentan).
func mobiliario_cambiado(k: Vector2i) -> void:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var n := k + Vector2i(dx, dz)
			if _pendientes.has(n):
				_rehacer[n] = true
			elif _datos.erase(n):
				_sucio = true
	_revisar = true
