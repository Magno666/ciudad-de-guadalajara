extends SceneTree
## Convierte mapa/intermedio/c_I_J.json (salida de importar_osm.py) en escenas
## listas para cargar: mapa/cuadros/c_I_J.scn.
## Uso: godot --headless --path . --script res://scripts/herramientas/generar_cuadros.gd
##
## Cada cuadro = UNA malla (1 draw call) con el material de la ciudad: atlas de
## texturas (recursos/texturas/atlas_ciudad.png) + color por vértice para teñir
## muros. Más un cuerpo estático con la colisión de las paredes. Vértices
## relativos a la esquina del cuadro (números chicos = sin temblor).
##
## RELIEVE (docs/relieve.md): si existe mapa/relieve/, el piso del cuadro es una
## rejilla de 33×33 alturas (con su colisión) y todo lo plano (parques, calles,
## banquetas, cruces) se pega a esa superficie: si el terreno bajo una pieza no es
## un plano (desvío > relieve.tolerancia_m) se corta con la rejilla, así cada
## pedazo cae en una sola cara del terreno y no hay parpadeo ni huecos. Los
## edificios se asientan cerca de la altura mínima de su huella con un zócalo.
## Sin mapa/relieve/ sale idéntico al mapa plano.

const MATERIAL := "res://recursos/mat_ciudad.tres"
const FINAL := "res://mapa/cuadros"
const SALIDA := "res://mapa/cuadros.nuevo"
const PROPS := preload("res://scripts/props/props.gd")

## Casillas del atlas, en el mismo orden que NOMBRES en mapa/generar_texturas.py;
## después van las tiendas de la config ("locales"). Posición = (i % COLUMNAS, i / COLUMNAS).
const COLUMNAS := 16  # debe coincidir con N de mapa/generar_texturas.py y 'casillas' del material
const NOMBRES_BASE := ["ventana", "ventana_colonial", "cortina", "puerta",
	"azotea", "calle", "avenida", "banqueta",
	"pasto", "plaza", "patio", "liso",
	"asfalto"]
## Casillas extra de edificios especiales, al final del atlas (después de los
## locales); mismo orden que fachadas_procedurales.EXTRAS en mapa/generar_texturas.py.
const EXTRAS := ["barda", "remate"]
## Giros con edificio distinto: barda (en vez de cortinas) en la planta baja del
## frente, o remate (espadaña) sobre la azotea.
const CON_BARDA := ["escuela", "taller_fabrica", "bodega_mayoreo"]
const CON_REMATE := ["templo"]
var CASILLAS := {}
var LOCALES: Array = []
var LOCALES_RELLENO: Array = []  # los que pueden salir al azar (no bancos, hoteles, plazas…)

# Alturas (Y) de cada capa plana, para que no se peleen al dibujarse.
const Y_SUELO := 0.0
const Y_AREA := 0.05
const Y_CALLE := 0.09
const Y_PRINCIPAL := 0.12
const Y_CRUCE := 0.14
const PENDIENTE_MONTE := 0.958  # normal.y: más empinado que ~30 % el piso sale con pasto
const BLOQUE_PISO := 4  # celdas por lado de los bloques del piso que se simplifican si son planos
const PRINCIPALES := ["motorway", "trunk", "primary", "secondary"]
const SIN_BANQUETA := ["pedestrian", "service", "motorway", "motorway_link"]

var cfg: Dictionary
var tex: Dictionary
var tam: float
var piso: float
var banqueta: float
var alto_banqueta: float
var col_guarnicion: Color
var _rutas := PackedVector3Array()  # banquetas del cuadro en construcción (pares a,b)
var mob: Dictionary                  # config "mobiliario"
var _ocupado := {}                   # celdas (Vector2i) con mobiliario en el cuadro actual
var _paredes_actual: PackedVector3Array
var _inst := {}                      # mobiliario del cuadro actual: tipo -> Array[Transform3D]
var _mallas_props := {}              # tipo -> Mesh guardada una sola vez (mapa/cuadros/props/)
var rel: Dictionary                  # config "relieve"
var _hay_relieve := false
var _org := Vector2.ZERO             # esquina real del cuadro en construcción
var _puestos_movidos := []           # REAL: puestos ya reubicados en este cuadro (MobiliarioArroyo)
var _tol := 0.03        # desvío permitido del terreno: piso y parques
var _tol_calle := 0.06  # calles y cruces (van 9–14 cm arriba del piso)
var _tol_banq := 0.08   # banquetas (26 cm arriba)
var _tol_piso := 0.04   # dibujo del piso simplificado por bloques planos (los parques van +5 cm)
var _paso := 7.8125                  # separación de la rejilla del relieve
var _locales_cuadro: Array = []      # [[x, z, nx, nz, giro]] reales del cuadro en construcción (meta "locales")
var _pd: PasosDesnivel               # puentes, deprimidos y túneles (scripts/mapa/pasos_desnivel.gd)
const TIPOS_PROPS := ["poste", "semaforo", "banca", "tinaco", "puesto", "bote", "arbol"]


func _init() -> void:
	cfg = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	tex = cfg["texturas"]
	mob = cfg["mobiliario"]
	LOCALES = cfg["locales"]["nombres"]
	var solo_reales: Array = cfg["locales"].get("solo_reales", [])
	LOCALES_RELLENO = LOCALES.filter(func(x): return not solo_reales.has(x))
	var todos: Array = NOMBRES_BASE + LOCALES + EXTRAS
	for k in todos.size():
		CASILLAS[todos[k]] = Vector2(k % COLUMNAS, k / COLUMNAS)
	tam = cfg["tamano_cuadro_m"]
	piso = cfg["edificios"]["altura_por_piso"]
	banqueta = cfg["relleno"]["banqueta_m"]
	alto_banqueta = cfg["relleno"]["altura_banqueta_m"]
	col_guarnicion = _color(cfg["relleno"]["color_guarnicion"])
	rel = cfg.get("relieve", {})
	_tol = float(rel.get("tolerancia_m", _tol))
	_tol_calle = float(rel.get("tolerancia_calles_m", _tol_calle))
	_tol_banq = float(rel.get("tolerancia_banquetas_m", _tol_banq))
	_tol_piso = float(rel.get("tolerancia_piso_m", _tol_piso))
	_pd = PasosDesnivel.new(self, cfg.get("desnivel", {}))
	_hay_relieve = Relieve.activo()
	if _hay_relieve:
		_paso = Relieve.paso()
		print("Relieve: sí (mapa/relieve/), rejilla de %.3f m" % _paso)
	else:
		print("Relieve: no hay mapa/relieve/; el mapa sale plano")
	var indice: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/intermedio/indice.json"))
	# Se escribe en una carpeta aparte y al final se cambia por la buena: así el
	# juego (o la web) nunca ve mapa/cuadros a medias ni sin indice.json.
	_borrar_carpeta(SALIDA)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA))
	var mat: Material = load(MATERIAL)
	_preparar_props(mat)
	var n := 0
	var reusados := 0
	var stats := {"edificios": 0, "fallidos": 0, "triangulos": 0, "arboles": 0, "tiendas": 0, "reales": 0, "denue": 0, "triangulos_mob": 0, "triangulos_piso": 0, "vertices": 0, "monumento": 0}
	var t_ini := Time.get_ticks_msec()
	var lista: Array = indice["cuadros"].duplicate()
	var solo_terreno := _cuadros_solo_terreno(indice)
	lista.append_array(solo_terreno)
	var vacio := {"calles": [], "areas": [], "edificios": [], "arboles": [], "cruces": []}
	# Reuso: cada cuadro lleva una huella (su JSON + su relieve + este código y la
	# config). Si el mapa anterior tiene el mismo cuadro con la misma huella, se copia su .scn.
	var base := ""
	for r in ["res://scripts/herramientas/generar_cuadros.gd", "res://mapa/config_mapa.json",
			"res://scripts/props/props.gd", "res://scripts/relieve.gd", MATERIAL,
			"res://scripts/monumentos/exclusion_monumentos.gd", "res://scripts/props/arroyo_calles.gd",
			"res://scripts/props/mobiliario_arroyo.gd", "res://scripts/mapa/pasos_desnivel.gd"]:
		base += FileAccess.get_file_as_string(r).md5_text()
	var viejas := {}
	if FileAccess.file_exists(FINAL + "/indice.json"):
		var vi = JSON.parse_string(FileAccess.get_file_as_string(FINAL + "/indice.json"))
		if vi is Dictionary:
			viejas = vi.get("huellas", {})
	var huellas := {}
	for par in lista:
		var i := int(par[0])
		var j := int(par[1])
		var ruta_i := "res://mapa/intermedio/c_%d_%d.json" % [i, j]
		var texto := FileAccess.get_file_as_string(ruta_i) if FileAccess.file_exists(ruta_i) else ""
		var ruta_r := "res://mapa/relieve/c_%d_%d.r16" % [i, j]
		var rel := FileAccess.get_file_as_bytes(ruta_r) if FileAccess.file_exists(ruta_r) else PackedByteArray()
		var clave := "%d_%d" % [i, j]
		# monumentos (mapa/monumentos/): si cambia una huella que toca el cuadro, se rehace
		var huella := (base + texto + Marshalls.raw_to_base64(rel).md5_text()
			+ ExclusionMonumentos.firma_cuadro(i, j, tam)).md5_text()
		huellas[clave] = huella
		var nombre := "/c_%d_%d.scn" % [i, j]
		if viejas.get(clave, "") == huella and FileAccess.file_exists(FINAL + nombre):
			if DirAccess.copy_absolute(ProjectSettings.globalize_path(FINAL + nombre),
					ProjectSettings.globalize_path(SALIDA + nombre)) == OK:
				reusados += 1
				n += 1
				continue
		var datos: Dictionary = vacio
		if not texto.is_empty():
			datos = JSON.parse_string(texto)
		var escena := _construir(i, j, datos, mat, stats)
		var empaque := PackedScene.new()
		empaque.pack(escena)
		var err := ResourceSaver.save(empaque, SALIDA + "/c_%d_%d.scn" % [i, j], ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("No se guardó el cuadro %d,%d: %s" % [i, j, err])
		escena.free()
		n += 1
	if not solo_terreno.is_empty():
		print("Relieve: %d cuadros de puro terreno (sin calles ni edificios: barrancas, cerros)" % solo_terreno.size())
	var meta := {"cuadros": lista, "aparicion": indice["aparicion"], "tamano_cuadro_m": tam, "huellas": huellas}
	var f := FileAccess.open(SALIDA + "/indice.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))
	f.close()
	_publicar()
	if _pd.stats["tramos"] > 0:
		print("Pasos a desnivel: %d tramos, %d pilas, %d huecos de trinchera" % [_pd.stats["tramos"], _pd.stats["pilas"], _pd.stats["huecos"]])
	if stats["monumento"] > 0:
		print("Monumentos: %d edificios quitados de sus huellas (mapa/monumentos/monumentos.json)" % stats["monumento"])
	print("Reusados %d cuadros sin cambios del mapa anterior (las cuentas de abajo son de los rehechos)." % reusados)
	print("Generados %d cuadros, %d edificios (%d sin azotea), %d tiendas reales (%d de OSM, %d del DENUE) + %d de relleno, %d árboles, %d triángulos (%d del piso, %d vértices) + %d de mobiliario instanciado (solo de cerca), %.1f s" % [
		n, stats["edificios"], stats["fallidos"], stats["reales"], stats["reales"] - stats["denue"], stats["denue"], stats["tiendas"], stats["arboles"], stats["triangulos"], stats["triangulos_piso"], stats["vertices"], stats["triangulos_mob"],
		(Time.get_ticks_msec() - t_ini) / 1000.0])
	quit()


## Cambia mapa/cuadros.nuevo por mapa/cuadros (el mobiliario compartido, que los
## cuadros referencian como res://mapa/cuadros/props/, se copia adentro antes).
func _publicar() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA + "/props"))
	for f in DirAccess.get_files_at(FINAL + "/props"):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(FINAL + "/props/" + f),
			ProjectSettings.globalize_path(SALIDA + "/props/" + f))
	var final_abs := ProjectSettings.globalize_path(FINAL)
	var viejo := FINAL + ".viejo"
	_borrar_carpeta(viejo)
	if DirAccess.dir_exists_absolute(final_abs):
		DirAccess.rename_absolute(final_abs, ProjectSettings.globalize_path(viejo))
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(SALIDA), final_abs)
	if err != OK:
		push_error("No se pudo publicar %s: %s" % [SALIDA, err])
		return
	_borrar_carpeta(viejo)


func _borrar_carpeta(ruta: String) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(ruta)):
		return
	for d in DirAccess.get_directories_at(ruta):
		_borrar_carpeta(ruta + "/" + d)
	for f in DirAccess.get_files_at(ruta):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta + "/" + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta))


func _color(lista: Array) -> Color:
	return Color(lista[0], lista[1], lista[2])


func _construir(i: int, j: int, d: Dictionary, mat: Material, stats: Dictionary) -> Node3D:
	var origen := Vector2(i * tam, j * tam)
	_org = origen
	_puestos_movidos = []
	_registrar_arroyo(Vector2i(i, j), d)
	_rutas = PackedVector3Array()
	_locales_cuadro = []
	_ocupado = {}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paredes := PackedVector3Array()  # triángulos de colisión
	_paredes_actual = paredes
	_inst = {}

	# Suelo del cuadro = patios / predios (lo que queda entre edificios), con relieve.
	var terreno := PackedVector3Array()  # triángulos de colisión del piso
	var natural: bool = d["calles"].is_empty() and d["edificios"].is_empty()  # barranca, cerro: pasto
	_pd.preparar(d, origen)  # trinchera abierta de un paso deprimido: hueco en el terreno
	stats["triangulos_piso"] += _suelo(st, Vector2i(i, j), origen, terreno, natural)

	# primero las plazas y luego los parques un poco más arriba: los jardines
	# dentro de una plaza (mapa/plazas_relaciones.py) se ven sin pelearse con ella
	for a in d["areas"]:
		if a["t"] != "parque":
			_area_dibujo(st, _poligono(a["p"], origen), Y_AREA, "plaza", tex["plaza_m"], origen)
	for a in d["areas"]:
		if a["t"] == "parque":
			_area_dibujo(st, _poligono(a["p"], origen), Y_AREA + 0.02, "pasto", tex["pasto_m"], origen)

	for c in d["calles"]:
		var s: Array = c["s"]
		var p0 := Vector2(s[0], s[1]) - origen
		var p1 := Vector2(s[2], s[3]) - origen
		var tipo: String = c["t"]
		var ancho := float(c["w"])
		if PasosDesnivel.es_desnivel(c):
			_pd.tramo(st, c, origen, paredes)  # puente, rampa o deprimido: sin banquetas
			continue
		if tipo == "pedestrian":
			_cinta(st, p0, p1, ancho, Y_CALLE, "plaza", tex["plaza_m"], false)
			continue
		if not tipo in SIN_BANQUETA:
			_banquetas(st, p0, p1, ancho, c.get("r", [0, 0, 0, 0]), paredes)
		var principal: bool = tipo in PRINCIPALES
		_cinta(st, p0, p1, ancho, Y_PRINCIPAL if principal else Y_CALLE,
			"avenida" if principal else "calle", tex["largo_raya_calle_m"], true)

	for c in d.get("cruces", []):
		var centro := Vector2(c[0], c[1]) - origen
		var oct := PackedVector2Array()
		for k in 8:
			oct.append(centro + Vector2.from_angle(k * TAU / 8.0) * float(c[2]))
		_poligono_plano(st, oct, Y_CRUCE, "asfalto", tex["largo_raya_calle_m"], origen)
		_mobiliario_esquinas(st, centro, float(c[2]), float(c[3]) if c.size() > 3 else 0.0, origen)

	var paleta: Array = cfg["edificios"]["colores_fachada"]
	var azoteas: Array = cfg["edificios"]["colores_azotea"]
	var pct_locales := int(cfg["locales"]["porcentaje_frentes"])
	if d.get("negocios", "") == "denue":
		pct_locales = 0  # el DENUE cubre este cuadro: solo negocios reales, sin tiendas al azar
	for e in d["edificios"]:
		var pol := _poligono(e["p"], origen)
		if pol.size() < 3:
			continue
		if ExclusionMonumentos.excluido_edificio(e):
			stats["monumento"] += 1
			continue  # ahí va el modelo del monumento (mapa/monumentos/monumentos.json)
		if _pd.hay_huecos() and _pd.en_hueco(_centro(pol)):
			continue  # encima de la trinchera de un paso deprimido
		var semilla := absi(hash(str(e["id"])))
		# locales del frente: [casilla, bahía (-1 = la de en medio), giro]
		var locales_e: Array = []
		# "f" = arista que da a la calle (el importador la calcula; en los generados es la 0).
		var frente := int(e.get("f", -1))
		if frente >= 0 and e.has("tiendas"):
			# varios negocios reales (DENUE) en el mismo edificio, cada uno en su bahía
			for t in e["tiendas"]:
				if CASILLAS.has(str(t[0])):
					locales_e.append([CASILLAS[str(t[0])], int(t[1]), str(t[0])])
		elif frente >= 0 and CASILLAS.has(e.get("tienda", "")):
			# negocio real de OSM o del DENUE: su fachada genérica en su edificio real
			locales_e.append([CASILLAS[e["tienda"]], -1, str(e["tienda"])])
		elif frente >= 0 and not LOCALES_RELLENO.is_empty() and semilla % 100 < pct_locales:
			var g_rel: String = LOCALES_RELLENO[(semilla / 100) % LOCALES_RELLENO.size()]
			locales_e.append([CASILLAS[g_rel], -1, g_rel])
			stats["tiendas"] += 1
		if not locales_e.is_empty() and (e.has("tiendas") or CASILLAS.has(e.get("tienda", ""))):
			stats["reales"] += locales_e.size()
			if e.get("fuente_tienda", "") == "denue":
				stats["denue"] += locales_e.size()
		# paredes tapadas por un vecino pegado ("oc": [[arista, alto del vecino]])
		var oc := {}
		for par in e.get("oc", []):
			oc[int(par[0])] = float(par[1])
		var ok := _edificio(st, pol, float(e["h"]), _color(paleta[semilla % paleta.size()]),
			_color(azoteas[(semilla / 7) % azoteas.size()]), semilla, origen, paredes, locales_e, frente, oc)
		stats["edificios"] += 1
		if not ok:
			stats["fallidos"] += 1

	var arb: Dictionary = cfg["arboles"]
	for a in d.get("arboles", []):
		if ExclusionMonumentos.excluido(Vector2(a[0], a[1])):
			continue
		if _pd.hay_huecos() and _pd.en_hueco(Vector2(a[0], a[1]) - origen):
			continue
		if ArroyoCalles.en_arroyo(Vector2(a[0], a[1])):
			continue  # parque/plaza de OSM que cruza una calle: ni árbol ni tronco en el asfalto
		_arbol(st, Vector2(a[0], a[1]) - origen, float(a[2]), _color(arb["color_tronco"]), _color(arb["color_copa"]), paredes)
		stats["arboles"] += 1
		var h_banca := _azar(Vector2(a[0], a[1]), 7)
		if int(h_banca * 1000.0) % int(mob["banca_cada_arboles"]) == 0:
			var ang := h_banca * TAU
			var pos := Vector2(a[0], a[1]) - origen + Vector2.from_angle(ang) * 1.7
			_poner(st, "banca", pos, _h(pos), ang + PI * 0.5, false)

	if _hay_relieve:
		st.index()  # el piso con relieve comparte casi todos sus vértices
	var malla := st.commit()
	var n_idx := malla.surface_get_array_index_len(0)
	stats["triangulos"] += (n_idx if n_idx > 0 else malla.surface_get_array_len(0)) / 3
	stats["vertices"] += malla.surface_get_array_len(0)
	malla.surface_set_material(0, mat)

	var raiz := Node3D.new()
	raiz.name = "Cuadro_%d_%d" % [i, j]
	raiz.position = Vector3(origen.x, 0, origen.y)
	# Rutas peatonales (para NPCs): centro de cada banqueta, pares de puntos
	# (inicio, fin) en coordenadas locales del cuadro. Ver docs/interfaz_mapa.md.
	raiz.set_meta("banquetas", _rutas)
	# Tiendas del cuadro (economía, misiones): [x, z, nx, nz, giro] en coordenadas
	# REALES (origen = Catedral): puerta al centro de su bahía y normal hacia la calle.
	raiz.set_meta("locales", _locales_cuadro)
	var mi := MeshInstance3D.new()
	mi.name = "Malla"
	mi.mesh = malla
	raiz.add_child(mi)
	mi.owner = raiz
	# mobiliario: un MultiMesh por tipo (la malla es compartida; aquí solo posiciones)
	for que in _inst:
		var lista: Array = _inst[que]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _mallas_props[que]
		multi.instance_count = lista.size()
		for k in lista.size():
			multi.set_instance_transform(k, lista[k])
		stats["triangulos_mob"] += lista.size() * _mallas_props[que].surface_get_array_len(0) / 3
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Mob_" + que
		mmi.multimesh = multi
		mmi.visibility_range_end = float(mob["distancia_visible_m"]) * (1.6 if que == "tinaco" else 1.0)
		mmi.visibility_range_end_margin = 20.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if que in ["bote", "banca"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		raiz.add_child(mmi)
		mmi.owner = raiz
	var col_suelo := _colision_suelo(Vector2i(i, j)) if _hay_relieve or _pd.hay_huecos() else null
	if paredes.size() > 0 or col_suelo != null:
		var cuerpo := StaticBody3D.new()
		cuerpo.name = "Colision"
		raiz.add_child(cuerpo)
		cuerpo.owner = raiz
		if paredes.size() > 0:
			var forma := ConcavePolygonShape3D.new()
			forma.backface_collision = true
			forma.set_faces(paredes)
			var cs := CollisionShape3D.new()
			cs.shape = forma
			cuerpo.add_child(cs)
			cs.owner = raiz
		if col_suelo != null:
			# piso con relieve (sin relieve lo pone el PisoInfinito de Mundo.tscn)
			cuerpo.add_child(col_suelo)
			col_suelo.owner = raiz
	return raiz


func _poligono(puntos: Array, origen: Vector2) -> PackedVector2Array:
	var pol := PackedVector2Array()
	for p in puntos:
		var v := Vector2(p[0], p[1]) - origen
		if pol.is_empty() or pol[pol.size() - 1].distance_squared_to(v) > 0.0001:
			pol.append(v)
	if pol.size() > 1 and pol[0].distance_squared_to(pol[pol.size() - 1]) < 0.0001:
		pol.remove_at(pol.size() - 1)
	return pol


## Un vértice: posición, normal, color (tinte), uv (se repite) y casilla del atlas.
func _v(st: SurfaceTool, p: Vector3, n: Vector3, col: Color, uv: Vector2, casilla: Vector2) -> void:
	st.set_color(col)
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(casilla)
	st.add_vertex(p)


## Triángulo con la cara frontal hacia `n` (Godot: frontal = horario visto desde la cámara).
func _tri(st: SurfaceTool, p: Array, uv: Array, n: Vector3, col: Color, casilla: Vector2) -> void:
	var orden := [0, 1, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) < 0.0 else [0, 2, 1]
	for k in orden:
		_v(st, p[k], n, col, uv[k], casilla)


func _poligono_plano(st: SurfaceTool, pol: PackedVector2Array, y: float, casilla: String, metros: float, origen: Vector2) -> bool:
	if pol.size() < 3:
		return false
	var idx := Geometry2D.triangulate_polygon(pol)
	if idx.is_empty():
		return false
	var cas: Vector2 = CASILLAS[casilla]
	# uv en coordenadas de mundo: sin costuras entre cuadros
	var xf_uv := Transform2D(Vector2(1.0 / metros, 0), Vector2(0, 1.0 / metros), origen / metros)
	for k in range(0, idx.size(), 3):
		_plano_relieve(st, PackedVector2Array([pol[idx[k]], pol[idx[k + 1]], pol[idx[k + 2]]]), y, xf_uv, Color.WHITE, cas,
			_tol_calle if y >= Y_CALLE else _tol)
	return true


## Área (plaza, parque) sobre el terreno; si el cuadro tiene trinchera abierta,
## sin lo que cae en el hueco.
func _area_dibujo(st: SurfaceTool, pol: PackedVector2Array, y: float, casilla: String, metros: float, origen: Vector2) -> void:
	if not _pd.hay_huecos():
		_poligono_plano(st, pol, y, casilla, metros, origen)
		return
	if pol.size() < 3:
		return
	var xf_uv := Transform2D(Vector2(1.0 / metros, 0), Vector2(0, 1.0 / metros), origen / metros)
	for t in _pd.recortar_poligono(pol):
		_plano_relieve(st, t, y, xf_uv, Color.WHITE, CASILLAS[casilla], _tol)


func _centro(pol: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in pol:
		c += q
	return c / maxf(1.0, pol.size())


## Las dos banquetas de un tramo: franjas elevadas a cada lado del arroyo, con
## guarnición (la cara que da a la calle) y tapas donde se recortan en cruceros.
## `r` = [ini_izq, ini_der, fin_izq, fin_der]: cuánto recortar en cada punta.
func _banquetas(st: SurfaceTool, p0: Vector2, p1: Vector2, ancho: float, r: Array, paredes: PackedVector3Array) -> void:
	var largo := p0.distance_to(p1)
	if largo < 0.01:
		return
	var dir := (p1 - p0) / largo
	var izq := Vector2(-dir.y, dir.x)
	var cas_b: Vector2 = CASILLAS["banqueta"]
	var cas_g: Vector2 = CASILLAS["liso"]
	var y := alto_banqueta
	for lado: float in [1.0, -1.0]:
		var i := 0 if lado > 0.0 else 1
		var ini := float(r[i])
		var fin := float(r[2 + i])
		# sin recorte: se alarga un poco para tapar el hueco en las curvas
		var t0 := ini if ini > 0.0 else -banqueta * 0.5
		var t1 := largo - fin if fin > 0.0 else largo + banqueta * 0.5
		if t1 - t0 < 0.3:
			continue
		var n := izq * lado
		var a_in := p0 + dir * t0 + n * (ancho * 0.5)
		var b_in := p0 + dir * t1 + n * (ancho * 0.5)
		var a_out := a_in + n * banqueta
		var b_out := b_in + n * banqueta
		var m: float = tex["banqueta_m"]
		var xf_uv := _afin(a_in, b_in, a_out, Vector2(0, t0 / m), Vector2(0, t1 / m), Vector2(banqueta / m, t0 / m))
		# arriba + guarnición (la cara que da a la calle, en la arista a_in-b_in)
		var n3 := Vector3(-n.x, 0, -n.y)
		paredes.append_array(_franja_relieve(st, PackedVector2Array([a_in, b_in, b_out, a_out]), y, xf_uv, Color.WHITE, cas_b,
			_tol_banq, n3, cas_g))
		_mobiliario_banqueta(st, p0 + dir * t0, dir, n, t1 - t0, ancho)
		var medio_a := (a_in + a_out) * 0.5
		var medio_b := (b_in + b_out) * 0.5
		# (y real en las puntas; a media cuadra usa Ciudad.altura_en, ver docs/interfaz_mapa.md)
		_rutas.append_array([Vector3(medio_a.x, _h(medio_a) + y, medio_a.y), Vector3(medio_b.x, _h(medio_b) + y, medio_b.y)])
		# tapas en las puntas recortadas
		if ini > 0.0:
			_cara(st, a_in, a_out, y, Vector3(-dir.x, 0, -dir.y), cas_g, paredes)
		if fin > 0.0:
			_cara(st, b_in, b_out, y, Vector3(dir.x, 0, dir.y), cas_g, paredes)


## Cara vertical del piso a +y entre a y b (guarniciones), mirando hacia n.
## Con relieve se parte donde la arista cruza la rejilla (igual que la banqueta).
func _cara(st: SurfaceTool, a: Vector2, b: Vector2, y: float, n: Vector3, cas: Vector2, paredes: PackedVector3Array) -> void:
	var ts := [0.0]
	if _hay_relieve and not _linea_ok(a, b, _tol_banq):
		ts.append_array(_cortes(a, b))
	ts.append(1.0)
	for k in ts.size() - 1:
		_cara_tramo(st, a.lerp(b, ts[k]), a.lerp(b, ts[k + 1]), y, n, cas, paredes)


## Un pedazo de cara vertical: del terreno a terreno + y, entre pa y pb.
func _cara_tramo(st: SurfaceTool, pa: Vector2, pb: Vector2, y: float, n: Vector3, cas: Vector2, paredes: PackedVector3Array) -> void:
	var uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var ha := _h(pa)
	var hb := _h(pb)
	var p := [Vector3(pa.x, ha, pa.y), Vector3(pb.x, hb, pb.y), Vector3(pb.x, hb + y, pb.y), Vector3(pa.x, ha + y, pa.y)]
	_tri(st, [p[0], p[1], p[2]], uv, n, col_guarnicion, cas)
	_tri(st, [p[0], p[2], p[3]], uv, n, col_guarnicion, cas)
	paredes.append_array([p[0], p[1], p[2], p[0], p[2], p[3]])


## Franja a lo largo de un tramo (calle o plaza peatonal). Si `transversal`, la textura
## cubre todo el ancho (u 0..1) para que las rayas queden en su lugar.
func _cinta(st: SurfaceTool, p0: Vector2, p1: Vector2, ancho: float, y: float, casilla: String, metros: float, transversal: bool) -> void:
	var largo := p0.distance_to(p1)
	if largo < 0.01:
		return
	var dir := (p1 - p0) / largo
	var lado := Vector2(-dir.y, dir.x) * ancho * 0.5
	# se alarga media anchura en cada punta para tapar los huecos en las esquinas
	var ext := ancho * 0.5
	var a := p0 - dir * ext
	var b := p1 + dir * ext
	var v0 := -ext / metros
	var v1 := (largo + ext) / metros
	var u0 := 0.0
	var u1 := 1.0 if transversal else ancho / metros
	var esq := PackedVector2Array([a + lado, b + lado, b - lado, a - lado])
	var xf_uv := _afin(esq[0], esq[1], esq[3], Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v0))
	_franja_relieve(st, esq, y, xf_uv, Color.WHITE, CASILLAS[casilla], _tol_calle)


func _edificio(st: SurfaceTool, pol: PackedVector2Array, alto: float, col: Color, col_azotea: Color,
		semilla: int, origen: Vector2, paredes: PackedVector3Array, locales_e: Array, frente: int, oc: Dictionary = {}) -> bool:
	var n := pol.size()
	# Área con signo en X/Z: dice de qué lado de cada arista queda el exterior.
	var area2 := 0.0
	for k in n:
		area2 += pol[k].x * pol[(k + 1) % n].y - pol[(k + 1) % n].x * pol[k].y
	var signo := -1.0 if area2 > 0.0 else 1.0
	var alto_pb := minf(piso, alto)  # planta baja
	# Con relieve: se asienta un poco arriba de la altura mínima de su huella
	# (relieve.edificio_sobre_min del desnivel, tope edificio_sobre_min_max_m) y un
	# zócalo baja hasta abajo del punto más bajo para que no flote en la pendiente.
	var h_min := INF
	var h_max := -INF
	for k in n:
		var pa := pol[k]
		var pb := pol[(k + 1) % n]
		var pasos := maxi(1, ceili(pa.distance_to(pb) / _paso))
		for m in pasos:
			var hh := _h(pa.lerp(pb, float(m) / pasos))
			h_min = minf(h_min, hh)
			h_max = maxf(h_max, hh)
	var base := h_min + minf((h_max - h_min) * float(rel.get("edificio_sobre_min", 0.3)), float(rel.get("edificio_sobre_min_max_m", 1.2)))
	var zocalo := 0.0
	if h_max - h_min > _tol:
		zocalo = base - h_min + float(rel.get("zocalo_m", 0.4))
	var col_zocalo := col_guarnicion.darkened(0.15)
	var cas_alto: Vector2 = CASILLAS["ventana_colonial"] if semilla % 3 == 0 else CASILLAS["ventana"]
	var giro_principal: String = str(locales_e[0][2]) if not locales_e.is_empty() else ""
	if giro_principal in CON_REMATE:
		cas_alto = CASILLAS["liso"]  # nave del templo: muro ciego, sin ventanas de casa
	for k in n:
		var p := pol[k]
		var q := pol[(k + 1) % n]
		var a := Vector3(p.x, base, p.y)
		var b := Vector3(q.x, base, q.y)
		var largo := p.distance_to(q)
		if largo < 0.05:
			continue
		var normal := (b - a).cross(Vector3.UP).normalized() * signo
		# bahías enteras para que las ventanas no queden cortadas
		var bahias := maxf(1.0, roundf(largo / tex["ancho_bahia_m"]))
		# Pared pegada a un vecino ("oc"): no se dibuja lo que él tapa.
		var tapado := float(oc.get(k, 0.0))
		if tapado >= alto - 0.05:
			continue  # toda tapada: ni malla ni colisión (la pone el vecino)
		var cas_pb: Vector2 = CASILLAS["cortina"] if (semilla + k) % 2 == 0 else CASILLAS["puerta"]
		if k == frente and giro_principal in CON_BARDA:
			cas_pb = CASILLAS["barda"]
		if tapado < alto_pb - 0.05:
			if k == frente and not locales_e.is_empty():
				_frente_con_locales(st, a, b, alto_pb, normal, col, bahias, cas_pb, locales_e, signo)
			else:
				_muro(st, a, b, 0.0, alto_pb, normal, col, Vector2(0, bahias), 1.0, alto_pb / piso, cas_pb)
		if alto > piso + 0.1:
			var desde := maxf(piso, tapado)
			_muro(st, a, b, desde, alto, normal, col, Vector2(0, bahias), 1.0 - (desde - piso) / piso, (alto - desde) / piso, cas_alto)
		if zocalo > 0.0 and tapado <= 0.0 and _minimo_arista(p, q) < base + 0.02:  # solo donde el terreno queda abajo
			_muro(st, a, b, -zocalo, 0.0, normal, col_zocalo, Vector2.ZERO, 0.0, 0.0, CASILLAS["liso"])
		var a0 := a - Vector3.UP * zocalo
		var b0 := b - Vector3.UP * zocalo
		paredes.append_array([a0, b0, a + Vector3.UP * alto, b0, b + Vector3.UP * alto, a + Vector3.UP * alto])
		if k == frente and giro_principal in CON_REMATE:
			_remate(st, a, b, alto, normal, col)
	# azotea con su propio tinte
	var idx := Geometry2D.triangulate_polygon(pol)
	if idx.is_empty():
		return false
	if absf(area2) * 0.5 >= float(mob["tinaco_area_min_m2"]) and float(semilla % 100) < float(mob["tinaco_prob"]) * 100.0:
		var centro := Vector2.ZERO
		for v in pol:
			centro += v
		centro /= n
		# hacia una esquina, como suelen estar
		var esquina := pol[semilla % n]
		var lugar := centro.lerp(esquina, 0.55)
		if Geometry2D.is_point_in_polygon(lugar, pol):
			_poner(st, "tinaco", lugar, base + alto, float(semilla % 360) * PI / 180.0, false, true)
	var cas: Vector2 = CASILLAS["azotea"]
	for m in range(0, idx.size(), 3):
		var pts := []
		var uv := []
		for o in 3:
			var v := pol[idx[m + o]]
			pts.append(Vector3(v.x, base + alto, v.y))
			uv.append((v + origen) / tex["azotea_m"])
		_tri(st, pts, uv, Vector3.UP, col_azotea, cas)
	return true


## Planta baja del frente con sus locales: cada local en su bahía (-1 = la de en
## medio, como siempre); las bahías genéricas entre ellos van juntas en un muro.
## Anota la puerta de cada local (coordenadas reales) para el meta "locales".
func _frente_con_locales(st: SurfaceTool, a: Vector3, b: Vector3, alto_pb: float, normal: Vector3, col: Color,
		bahias: float, cas_pb: Vector2, locales_e: Array, signo: float) -> void:
	var nb := int(bahias)
	var en_bahia := {}
	for l in locales_e:
		var bi := int(l[1])
		if bi < 0:
			bi = int(floorf((bahias - 1.0) * 0.5))
		bi = clampi(bi, 0, nb - 1)
		if not en_bahia.has(bi):
			en_bahia[bi] = l
	# En el lado opuesto de la calle se invierte el orden de los vértices.
	var u_local := Vector2(0, 1) if signo > 0.0 else Vector2(1, 0)
	var corrida := 0  # primera bahía genérica sin dibujar
	for bi in nb + 1:
		if bi < nb and not en_bahia.has(bi):
			continue
		if bi > corrida:  # bahías genéricas [corrida, bi)
			_muro(st, a.lerp(b, float(corrida) / nb), a.lerp(b, float(bi) / nb), 0.0, alto_pb, normal, col,
				Vector2(0, bi - corrida), 1.0, alto_pb / piso, cas_pb)
		if bi < nb:
			var l: Array = en_bahia[bi]
			var ini := a.lerp(b, float(bi) / nb)
			var fin := a.lerp(b, float(bi + 1) / nb)
			_muro(st, ini, fin, 0.0, alto_pb, normal, col, u_local, 1.0, 1.0, l[0])
			var puerta := (ini + fin) * 0.5
			_locales_cuadro.append([snappedf(puerta.x + _org.x, 0.01), snappedf(puerta.z + _org.y, 0.01),
				snappedf(normal.x, 0.001), snappedf(normal.z, 0.001), l[2]])
		corrida = bi + 1


## Remate de templo (espadaña): muro de cantera con su campana sobre la azotea, al
## centro del frente, y un frontón encima. Se dibuja por las dos caras.
func _remate(st: SurfaceTool, a: Vector3, b: Vector3, alto: float, normal: Vector3, col: Color) -> void:
	var c := (a + b) * 0.5
	var dir := (b - a).normalized()
	var ancho := minf(a.distance_to(b) * 0.5, 7.0)
	var p0 := c - dir * ancho * 0.5
	var p1 := c + dir * ancho * 0.5
	var alto_r := minf(4.0, 1.5 + ancho * 0.4)
	var cas: Vector2 = CASILLAS["remate"]
	var blanco := Color.WHITE
	var cima := Vector3.UP * (alto + alto_r)
	var punta := c + Vector3.UP * (alto + alto_r + ancho * 0.35)
	for lado in [1.0, -1.0]:
		var pa := p0 if lado > 0.0 else p1
		var pb := p1 if lado > 0.0 else p0
		_muro(st, pa, pb, alto, alto + alto_r, normal * lado, blanco, Vector2(0, 1), 1.0, 1.0, cas)
		_tri(st, [pa + cima, pb + cima, punta], [Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5)],
			normal * lado, col.lightened(0.3), CASILLAS["liso"])


## Altura mínima del terreno a lo largo de la arista p-q (cada paso de la rejilla).
func _minimo_arista(p: Vector2, q: Vector2) -> float:
	var pasos := maxi(1, ceili(p.distance_to(q) / _paso))
	var m := INF
	for k in pasos + 1:
		m = minf(m, _h(p.lerp(q, float(k) / pasos)))
	return m


## Un muro de y0 a y1: u recorre las bahías, v los pisos (v=1 abajo, baja hacia arriba).
func _muro(st: SurfaceTool, a: Vector3, b: Vector3, y0: float, y1: float, n: Vector3, col: Color, u: Vector2, v_abajo: float, pisos: float, cas: Vector2) -> void:
	var a0 := a + Vector3.UP * y0
	var b0 := b + Vector3.UP * y0
	var a1 := a + Vector3.UP * y1
	var b1 := b + Vector3.UP * y1
	var v_arriba := v_abajo - pisos
	_tri(st, [a0, b0, b1], [Vector2(u.x, v_abajo), Vector2(u.y, v_abajo), Vector2(u.y, v_arriba)], n, col, cas)
	_tri(st, [a0, b1, a1], [Vector2(u.x, v_abajo), Vector2(u.y, v_arriba), Vector2(u.x, v_arriba)], n, col, cas)


## Árbol low-poly: tronco de 4 caras + copa en rombo (8 caras). Colisión solo del tronco.
func _arbol(st: SurfaceTool, c: Vector2, alto: float, col_tronco: Color, col_copa: Color, paredes: PackedVector3Array) -> void:
	var cas: Vector2 = CASILLAS["liso"]
	var r_tronco := 0.18
	var alto_tronco := alto * 0.45
	var base := Vector3(c.x, _h(c), c.y)
	var giro := fmod(c.x * 13.7 + c.y * 7.3, TAU)
	var lados := []
	for k in 4:
		var ang := giro + k * TAU / 4.0
		lados.append(Vector3(cos(ang), 0, sin(ang)))
	for k in 4:
		var d0: Vector3 = lados[k] * r_tronco
		var d1: Vector3 = lados[(k + 1) % 4] * r_tronco
		var nrm := (d0 + d1).normalized()
		var p0 := base + d0
		var p1 := base + d1
		var p2 := p1 + Vector3.UP * alto_tronco
		var p3 := p0 + Vector3.UP * alto_tronco
		_tri(st, [p0, p1, p2], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], nrm, col_tronco, cas)
		_tri(st, [p0, p2, p3], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], nrm, col_tronco, cas)
		paredes.append_array([p0, p1, p2, p0, p2, p3])
	# copa: rombo con 4 lados
	var r_copa := alto * 0.32
	var centro := base + Vector3.UP * (alto_tronco + (alto - alto_tronco) * 0.45)
	var arriba := base + Vector3.UP * alto
	var abajo := base + Vector3.UP * (alto_tronco * 0.8)
	var sombra := col_copa.darkened(0.25)
	for k in 4:
		var e0: Vector3 = centro + lados[k] * r_copa
		var e1: Vector3 = centro + lados[(k + 1) % 4] * r_copa
		var n_arr := (e1 - e0).cross(arriba - e0).normalized()
		if n_arr.dot(e0 + e1 - 2.0 * centro) < 0.0:
			n_arr = -n_arr
		_tri(st, [e0, e1, arriba], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n_arr, col_copa, cas)
		var n_ab := (e1 - e0).cross(abajo - e0).normalized()
		if n_ab.dot(e0 + e1 - 2.0 * centro) < 0.0:
			n_ab = -n_ab
		_tri(st, [e0, e1, abajo], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n_ab, sombra, cas)


## ---------- Mobiliario urbano (modelos de scripts/props/props.gd) ----------

## Número "al azar" estable a partir de una posición (mismo mapa cada vez).
func _azar(p: Vector2, sal: int = 0) -> float:
	return float(absi(hash(Vector3i(roundi(p.x * 10.0), roundi(p.y * 10.0), sal))) % 100000) / 100000.0


## Pone un objeto si no hay otro muy cerca. `giro` = hacia dónde mira su frente (-Z).
## `y` es la altura local ya con el relieve (p. ej. _h(pos) + alto_banqueta).
func _poner(st: SurfaceTool, que: String, pos: Vector2, y: float, giro: float, colision: bool, sin_chequeo := false) -> bool:
	# nada en el arroyo de OTRA calle (cruces oblicuos, avenidas partidas, camellones
	# angostos): docs/props_arroyo.md. Los puestos se mueven a la orilla de la banqueta.
	if que == "arbol":
		if ArroyoCalles.en_arroyo(pos + _org):
			return false
	elif MobiliarioArroyo.HOLGURA.has(que):
		var dec: Variant = MobiliarioArroyo.decidir(que, pos + _org, _puestos_movidos)
		if dec is bool:
			return false
		if dec is Array:
			pos = (dec[0] as Vector2) - _org
			giro = float(dec[1])
			y = _h(pos) + alto_banqueta
	var celda := Vector2i(floori(pos.x / float(mob["separacion_min_m"])), floori(pos.y / float(mob["separacion_min_m"])))
	if not sin_chequeo:
		if _ocupado.has(celda):
			return false
		_ocupado[celda] = true
	var xf := Transform3D(Basis(Vector3.UP, giro), Vector3(pos.x, y, pos.y))
	if not _inst.has(que):
		_inst[que] = []
	_inst[que].append(xf)
	if colision:
		var r := 0.6 if que == "puesto" else 0.15
		var alto := 2.2 if que == "puesto" else 3.0
		var c := [Vector3(-r, 0, -r), Vector3(r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, r)]
		for k in 4:
			var a: Vector3 = xf * c[k]
			var b: Vector3 = xf * c[(k + 1) % 4]
			_paredes_actual.append_array([a, b, b + Vector3.UP * alto, a, b + Vector3.UP * alto, a + Vector3.UP * alto])
	return true


## Construye y guarda una vez la malla de cada objeto; los cuadros la referencian.
func _preparar_props(mat: Material) -> void:
	var dir := FINAL + "/props"  # ruta estable: los cuadros la referencian tal cual
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var cas: Vector2 = CASILLAS["liso"]
	for que in TIPOS_PROPS:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var xf := Transform3D.IDENTITY
		match que:
			"poste": PROPS.poste_luz(st, xf, cas)
			"semaforo": PROPS.semaforo(st, xf, cas)
			"banca": PROPS.banca(st, xf, cas)
			"tinaco": PROPS.tinaco(st, xf, cas)
			"puesto": PROPS.puesto_tacos(st, xf, cas)
			"bote": PROPS.bote_basura(st, xf, cas)
			"arbol": PROPS.arbol_banqueta(st, xf, cas)
		var malla := st.commit()
		malla.surface_set_material(0, mat)
		var ruta := "%s/%s.res" % [dir, que]
		ResourceSaver.save(malla, ruta)
		_mallas_props[que] = ResourceLoader.load(ruta, "", ResourceLoader.CACHE_MODE_REPLACE)


## Ángulo de giro para que el frente (-Z) mire hacia `hacia` (en X/Z).
func _mirando(hacia: Vector2) -> float:
	return atan2(-hacia.x, -hacia.y)


## Postes, árboles y botes a lo largo de una franja de banqueta.
func _mobiliario_banqueta(st: SurfaceTool, inicio: Vector2, dir: Vector2, n: Vector2, largo: float, ancho_calle: float) -> void:
	var y := alto_banqueta
	var junto_guarnicion := ancho_calle * 0.5 + 0.45
	var hacia_calle := _mirando(-n)
	# postes: el desfase sale de la posición para que la densidad sea pareja aunque los tramos sean cortos
	var cada: float = mob["poste_cada_m"]
	var t := _azar(inicio, 1) * cada
	while t < largo:
		var pp := inicio + dir * t + n * junto_guarnicion
		_poner(st, "poste", pp, _h(pp) + y, hacia_calle, true)
		t += cada
	cada = mob["arbol_banqueta_cada_m"]
	t = _azar(inicio, 2) * cada
	while t < largo:
		var p := inicio + dir * t + n * (junto_guarnicion + 0.35)
		if _azar(p, 3) < float(mob["arbol_banqueta_prob"]):
			_poner(st, "arbol", p, _h(p) + y, _azar(p, 4) * TAU, false)
		t += cada
	if largo > 8.0 and _azar(inicio, 5) < float(mob["bote_prob"]):
		var pb := inicio + dir * (largo - 3.0) + n * junto_guarnicion
		_poner(st, "bote", pb, _h(pb) + y, hacia_calle, false)


## Semáforos (en avenidas) y algún puesto de tacos en las esquinas de un crucero.
func _mobiliario_esquinas(st: SurfaceTool, centro: Vector2, radio: float, ang: float, origen: Vector2) -> void:
	var avenida := radio * 2.0 - 1.0 >= float(mob["semaforo_ancho_min_m"])
	for k in 4:
		var diag := Vector2.from_angle(ang + PI * 0.25 + k * PI * 0.5)
		var esquina := centro + diag * (radio + banqueta * 0.5) * 1.414
		if avenida and k % 2 == 0:
			_poner(st, "semaforo", esquina, _h(esquina) + alto_banqueta, _mirando(-diag), true)
		elif _azar(esquina + origen, 6) < float(mob["puesto_prob_esquina"]):
			var pp := esquina - diag * 0.3
			_poner(st, "puesto", pp, _h(pp) + alto_banqueta, _mirando(-diag), true)


## ---------- Relieve (docs/relieve.md) ----------

## Cuadros sin nada de OSM (la Barranca, cerros) dentro de la zona del mapa: con
## relieve también llevan su piso y colisión, si no habría hoyos donde caminar.
## Zona = círculos "zonas" [[x, z, r_m], ...] del indice de mapa/intermedio, o si
## no, el círculo de "radio_km" alrededor de la Catedral.
func _cuadros_solo_terreno(indice: Dictionary) -> Array:
	var res := []
	if not _hay_relieve or not FileAccess.file_exists("res://mapa/relieve/indice.json"):
		return res
	var zonas: Array = indice.get("zonas", [])
	if zonas.is_empty() and indice.get("radio_km") != null and float(indice["radio_km"]) > 0.0:
		zonas = [[0.0, 0.0, float(indice["radio_km"]) * 1000.0]]
	# Por polígono (toda la ZMG) sin radio: todo lo que trae el relieve, que ya
	# se hizo con el mismo límite (mapa/importar_relieve.py --limite).
	var todo_el_relieve: bool = zonas.is_empty() and indice.get("poligono") != null
	if zonas.is_empty() and not todo_el_relieve:
		return res
	var hay := {}
	for par in indice["cuadros"]:
		hay[Vector2i(int(par[0]), int(par[1]))] = true
	var rel_ind: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/relieve/indice.json"))
	for c in rel_ind.get("cuadros", []):
		var k := Vector2i(int(c[0]), int(c[1]))
		if hay.has(k):
			continue
		if todo_el_relieve:
			res.append([k.x, k.y])
			continue
		var centro := (Vector2(k) + Vector2(0.5, 0.5)) * tam
		for z in zonas:
			if centro.distance_to(Vector2(float(z[0]), float(z[1]))) <= float(z[2]):
				res.append([k.x, k.y])
				break
	return res

## Altura del terreno en un punto LOCAL del cuadro en construcción (0 sin relieve).
func _h(p: Vector2) -> float:
	if not _hay_relieve:
		return 0.0
	return Relieve.altura(p.x + _org.x, p.y + _org.y)


func _nrm(p: Vector2) -> Vector3:
	if not _hay_relieve:
		return Vector3.UP
	return Relieve.normal(p.x + _org.x, p.y + _org.y)


## Transformación afín p -> uv que manda p0,p1,p2 a uv0,uv1,uv2.
func _afin(p0: Vector2, p1: Vector2, p2: Vector2, uv0: Vector2, uv1: Vector2, uv2: Vector2) -> Transform2D:
	var e := Transform2D(p1 - p0, p2 - p0, Vector2.ZERO)
	var f := Transform2D(uv1 - uv0, uv2 - uv0, Vector2.ZERO)
	var m := f * e.affine_inverse()
	m.origin = uv0 - m.basis_xform(p0)
	return m


## Piso del cuadro: rejilla de N×N alturas partida en triángulos por la diagonal
## noreste–suroeste (la misma superficie que Relieve.altura y que el
## HeightMapShape3D de la colisión). Sin relieve, o si el cuadro es plano, un
## solo cuadrado (y su colisión, dos triángulos en `terreno`).
func _suelo(st: SurfaceTool, k: Vector2i, origen: Vector2, terreno: PackedVector3Array, natural := false) -> int:
	if _pd.hay_huecos():
		return _pd.suelo(st, k, origen, natural)
	var cas: Vector2 = CASILLAS["pasto" if natural else "patio"]
	var cas_monte: Vector2 = CASILLAS["pasto"]
	var m: float = float(tex.get("monte_m", 12.0)) if natural else float(tex["patio_m"])
	var a := Relieve.cuadro(k) if _hay_relieve else PackedFloat32Array()
	var n := Relieve.muestras_por_lado()
	var lo := INF
	var hi := -INF
	for v in a:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	if a.is_empty() or hi - lo <= _tol:
		var esquinas := PackedVector2Array([Vector2(0, 0), Vector2(tam, 0), Vector2(tam, tam), Vector2(0, tam)])
		_poligono_plano(st, esquinas, Y_SUELO, "pasto" if natural else "patio", m, origen)
		return 2
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	pts.resize(n * n)
	nrm.resize(n * n)
	uvs.resize(n * n)
	for f in n:
		for c in n:
			var q := Vector2(c * _paso, f * _paso)
			pts[f * n + c] = Vector3(q.x, a[f * n + c] + Y_SUELO, q.y)
			nrm[f * n + c] = _nrm(q)
			uvs[f * n + c] = (q + origen) / m
	# Por bloques de B×B celdas: si el bloque es (casi) un plano, va como abanico
	# desde su centro con TODOS los nodos de su orilla (sin uniones en T con los
	# vecinos, que dejarían rendijas); si no, celda por celda.
	var tris := 0
	var bl := BLOQUE_PISO
	for bf in range(0, n - 1, bl):
		for bc in range(0, n - 1, bl):
			var f1 := mini(bf + bl, n - 1)
			var c1 := mini(bc + bl, n - 1)
			if _bloque_plano(a, n, bc, bf, c1, f1):
				var orilla: Array[int] = []
				for c in range(bc, c1):
					orilla.append(bf * n + c)
				for f in range(bf, f1):
					orilla.append(f * n + c1)
				for c in range(c1, bc, -1):
					orilla.append(f1 * n + c)
				for f in range(f1, bf, -1):
					orilla.append(f * n + bc)
				var q := Vector2((bc + c1) * 0.5 * _paso, (bf + f1) * 0.5 * _paso)
				var centro := Vector3(q.x, (a[bf * n + bc] + a[bf * n + c1] + a[f1 * n + bc] + a[f1 * n + c1]) * 0.25 + Y_SUELO, q.y)
				var n_c := _nrm(q)
				var uv_c := (q + origen) / m
				for o in orilla.size():
					var i0: int = orilla[o]
					var i1: int = orilla[(o + 1) % orilla.size()]
					_tri_suave(st, [centro, pts[i0], pts[i1]], [n_c, nrm[i0], nrm[i1]], [uv_c, uvs[i0], uvs[i1]], Color.WHITE, cas)
					tris += 1
				continue
			for f in range(bf, f1):
				for c in range(bc, c1):
					var i00 := f * n + c
					var i10 := i00 + 1
					var i01 := i00 + n
					var i11 := i01 + 1
					for t in [[i00, i10, i01], [i10, i11, i01]]:
						# muy empinado (> ~30 %) = ladera con pasto, aunque sea de la ciudad
						var p3 := [pts[t[0]], pts[t[1]], pts[t[2]]]
						var cara := absf((p3[1] - p3[0]).cross(p3[2] - p3[0]).normalized().y)
						_tri_suave(st, p3, [nrm[t[0]], nrm[t[1]], nrm[t[2]]],
							[uvs[t[0]], uvs[t[1]], uvs[t[2]]], Color.WHITE, cas_monte if cara < PENDIENTE_MONTE else cas)
						tris += 1
	return tris


## ¿Los nodos del bloque [c0..c1]×[f0..f1] están a menos de tolerancia_piso_m del plano de sus esquinas?
## (Solo cambia el dibujo: la colisión y Relieve.altura usan la rejilla completa.)
func _bloque_plano(a: PackedFloat32Array, n: int, c0: int, f0: int, c1: int, f1: int) -> bool:
	var h00 := a[f0 * n + c0]
	var dx := (a[f0 * n + c1] - h00) / float(c1 - c0)
	var dz := (a[f1 * n + c0] - h00) / float(f1 - f0)
	for f in range(f0, f1 + 1):
		for c in range(c0, c1 + 1):
			if absf(a[f * n + c] - (h00 + dx * (c - c0) + dz * (f - f0))) > _tol_piso:
				return false
	return true


## Colisión del piso con relieve: HeightMapShape3D de N×N (4 KB en vez de miles
## de caras), escalado parejo al paso de la rejilla, a +alto_colision_piso_m.
func _colision_suelo(k: Vector2i) -> CollisionShape3D:
	if _pd.hay_huecos():
		return _pd.colision_suelo(k)
	var a := Relieve.cuadro(k)
	var n := Relieve.muestras_por_lado()
	if a.is_empty():  # fuera de la capa: Relieve.altura da 0 ahí, piso plano
		a = PackedFloat32Array()
		a.resize(n * n)
		a.fill(0.0)
	var dy := float(rel.get("alto_colision_piso_m", 0.1))
	var datos := PackedFloat32Array()
	datos.resize(n * n)
	for m in n * n:
		datos[m] = (a[m] + dy) / _paso  # la escala del nodo también multiplica la altura
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = datos
	var cs := CollisionShape3D.new()
	cs.name = "Terreno"
	cs.shape = hm
	cs.scale = Vector3.ONE * _paso
	cs.position = Vector3(tam * 0.5, 0.0, tam * 0.5)  # el heightmap va centrado
	return cs


## Triángulo con normal por vértice, cara frontal hacia arriba.
func _tri_suave(st: SurfaceTool, p: Array, n: Array, uv: Array, col: Color, casilla: Vector2) -> void:
	var orden := [0, 1, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(Vector3.UP) < 0.0 else [0, 2, 1]
	for k in orden:
		_v(st, p[k], n[k], col, uv[k], casilla)


## Polígono CONVEXO plano (local) puesto sobre el terreno a +dy, uv = xf_uv * p.
## Si el terreno bajo él se aparta de su plano más de la tolerancia, se corta con
## la rejilla del relieve (cada pedazo en una sola cara del terreno: queda pegado
## exacto). Devuelve los triángulos (de 3 en 3) por si hacen falta de colisión.
func _plano_relieve(st: SurfaceTool, pol: PackedVector2Array, dy: float, xf_uv: Transform2D, col: Color,
		cas: Vector2, tol: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	if not _hay_relieve or _poligono_ok(pol, tol):
		_emitir(st, pol, dy, xf_uv, col, cas, tris)
	else:
		for pz in _cortar_con_rejilla(pol):
			_emitir(st, pz, dy, xf_uv, col, cas, tris)
	return tris


## Franja (calle, banqueta) = cuadrilátero [lado1 inicio, lado1 fin, lado2 fin,
## lado2 inicio] sobre el terreno a +dy. Con relieve se parte a lo largo (a la
## mitad, mientras no se pegue al terreno): sale mucho más barato que cortarla con
## toda la rejilla, que solo se usa si un pedazo corto todavía no se pega.
## Si `n_guarnicion` no es cero, también pone la guarnición (cara vertical del
## terreno a +dy) en la arista lado1 (q[0]-q[1]), partida igual que la franja.
## Devuelve los triángulos de arriba y de la guarnición (para la colisión).
func _franja_relieve(st: SurfaceTool, q: PackedVector2Array, dy: float, xf_uv: Transform2D, col: Color,
		cas: Vector2, tol: float, n_guarnicion := Vector3.ZERO, cas_g := Vector2.ZERO) -> PackedVector3Array:
	var tris := PackedVector3Array()
	var con_g := n_guarnicion != Vector3.ZERO
	var pila: Array[PackedVector2Array] = [q]
	while not pila.is_empty():
		var c: PackedVector2Array = pila.pop_back()
		if not _hay_relieve or _poligono_ok(c, tol):
			_emitir(st, c, dy, xf_uv, col, cas, tris)
			if con_g:
				_cara_tramo(st, c[0], c[1], dy, n_guarnicion, cas_g, tris)
		elif c[0].distance_to(c[1]) > _paso * 0.75:
			var m1 := (c[0] + c[1]) * 0.5
			var m2 := (c[3] + c[2]) * 0.5
			pila.append(PackedVector2Array([c[0], m1, m2, c[3]]))
			pila.append(PackedVector2Array([m1, c[1], c[2], m2]))
		else:
			for pz in _cortar_con_rejilla(c):
				_emitir(st, pz, dy, xf_uv, col, cas, tris)
			if con_g:
				var ts := [0.0] + _cortes(c[0], c[1]) + [1.0]
				for k in ts.size() - 1:
					_cara_tramo(st, c[0].lerp(c[1], ts[k]), c[0].lerp(c[1], ts[k + 1]), dy, n_guarnicion, cas_g, tris)
	return tris


## Un polígono convexo como abanico de triángulos, cada vértice a la altura del terreno + dy.
func _emitir(st: SurfaceTool, pz: PackedVector2Array, dy: float, xf_uv: Transform2D, col: Color, cas: Vector2,
		tris: PackedVector3Array) -> void:
	var vs := []
	var ns := []
	var uv := []
	for q in pz:
		vs.append(Vector3(q.x, _h(q) + dy, q.y))
		ns.append(_nrm(q))
		uv.append(xf_uv * q)
	for k in range(1, pz.size() - 1):
		_tri_suave(st, [vs[0], vs[k], vs[k + 1]], [ns[0], ns[k], ns[k + 1]], [uv[0], uv[k], uv[k + 1]], col, cas)
		tris.append_array([vs[0], vs[k], vs[k + 1]])


## ¿El terreno bajo el polígono convexo es (casi) el plano de sus esquinas? Se
## revisan los nodos de la rejilla adentro y puntos sobre las aristas.
func _poligono_ok(pol: PackedVector2Array, tol: float) -> bool:
	var hs := PackedFloat32Array()
	for q in pol:
		hs.append(_h(q))
	for k in range(1, pol.size() - 1):
		var a := pol[0]
		var b := pol[k]
		var c := pol[k + 1]
		var e1 := b - a
		var e2 := c - a
		var det := e1.x * e2.y - e1.y * e2.x
		if absf(det) < 1e-6:
			continue
		var bb := Rect2(a, Vector2.ZERO).expand(b).expand(c)
		# nodos de la rejilla adentro del triángulo
		for gz in range(ceili(bb.position.y / _paso), floori(bb.end.y / _paso) + 1):
			for gx in range(ceili(bb.position.x / _paso), floori(bb.end.x / _paso) + 1):
				var q := Vector2(gx * _paso, gz * _paso)
				var d := q - a
				var u := (d.x * e2.y - d.y * e2.x) / det
				var v := (e1.x * d.y - e1.y * d.x) / det
				if u < -1e-4 or v < -1e-4 or u + v > 1.0001:
					continue
				var plano := hs[0] + (hs[k] - hs[0]) * u + (hs[k + 1] - hs[0]) * v
				if absf(_h(q) - plano) > tol:
					return false
		# puntos sobre las aristas (donde cruzan la rejilla)
		for par in [[0, k], [k, k + 1], [k + 1, 0]]:
			var p0 := pol[par[0]]
			var p1 := pol[par[1]]
			var h0 := hs[par[0]]
			var h1 := hs[par[1]]
			for t in _cortes(p0, p1):
				if absf(_h(p0.lerp(p1, t)) - lerpf(h0, h1, t)) > tol:
					return false
	return true


## ¿El terreno a lo largo del segmento a-b es (casi) la recta entre sus puntas?
func _linea_ok(a: Vector2, b: Vector2, tol: float) -> bool:
	var ha := _h(a)
	var hb := _h(b)
	for t in _cortes(a, b):
		if absf(_h(a.lerp(b, t)) - lerpf(ha, hb, t)) > tol:
			return false
	return true


## Fracciones t (0..1, en orden) donde el segmento a-b cruza las líneas de la
## rejilla del relieve: x = k·paso, z = k·paso y las diagonales x + z = k·paso.
func _cortes(a: Vector2, b: Vector2) -> Array:
	var ts := []
	for fam in 3:
		var va: float
		var vb: float
		if fam == 0:
			va = a.x
			vb = b.x
		elif fam == 1:
			va = a.y
			vb = b.y
		else:
			va = a.x + a.y
			vb = b.x + b.y
		if absf(vb - va) < 1e-6:
			continue
		var k0 := ceili(minf(va, vb) / _paso)
		var k1 := floori(maxf(va, vb) / _paso)
		for kk in range(k0, k1 + 1):
			var t := (kk * _paso - va) / (vb - va)
			if t > 1e-4 and t < 1.0 - 1e-4:
				ts.append(t)
	ts.sort()
	return ts


## Deja la parte del polígono convexo con  n·p >= d.
func _recortar(pol: PackedVector2Array, n: Vector2, d: float) -> PackedVector2Array:
	var res := PackedVector2Array()
	var m := pol.size()
	for k in m:
		var p := pol[k]
		var q := pol[(k + 1) % m]
		var dp := n.dot(p) - d
		var dq := n.dot(q) - d
		if dp >= 0.0:
			res.append(p)
		if (dp >= 0.0) != (dq >= 0.0):
			res.append(p.lerp(q, dp / (dp - dq)))
	return res


## Corta un polígono convexo en pedazos que caen cada uno en una sola cara
## (triángulo) de la rejilla del relieve.
func _cortar_con_rejilla(pol: PackedVector2Array) -> Array[PackedVector2Array]:
	var res: Array[PackedVector2Array] = []
	var bb := Rect2(pol[0], Vector2.ZERO)
	for q in pol:
		bb = bb.expand(q)
	for f in range(floori(bb.position.y / _paso), floori(bb.end.y / _paso) + 1):
		var banda := _recortar(pol, Vector2(0, 1), f * _paso)
		banda = _recortar(banda, Vector2(0, -1), -(f + 1) * _paso)
		if banda.size() < 3:
			continue
		var bx := Rect2(banda[0], Vector2.ZERO)
		for q in banda:
			bx = bx.expand(q)
		for c in range(floori(bx.position.x / _paso), floori(bx.end.x / _paso) + 1):
			var celda := _recortar(banda, Vector2(1, 0), c * _paso)
			celda = _recortar(celda, Vector2(-1, 0), -(c + 1) * _paso)
			if celda.size() < 3:
				continue
			# diagonal de la celda: x + z = (c + f + 1)·paso
			var dd := (c + f + 1) * _paso
			for lado in [1.0, -1.0]:
				var tri := _recortar(celda, Vector2(lado, lado), lado * dd)
				if tri.size() >= 3 and _area(tri) > 1e-4:
					res.append(tri)
	return res


func _area(pol: PackedVector2Array) -> float:
	var a := 0.0
	for k in pol.size():
		var p := pol[k]
		var q := pol[(k + 1) % pol.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


## Calles (arroyo) del cuadro k y de sus 8 vecinos para ArroyoCalles: los tramos
## van en el cuadro de su punto medio, así que el mobiliario de un cuadro puede
## caer en una calle del vecino. Se leen una vez; cada tanto se suelta todo.
func _registrar_arroyo(k: Vector2i, d: Dictionary) -> void:
	if ArroyoCalles.cuantos() > 3000:
		for n: Vector2i in ArroyoCalles.registrados():
			ArroyoCalles.olvidar(n)
	ArroyoCalles.tam = tam
	if not ArroyoCalles.tiene(k):
		ArroyoCalles.registrar(k, ArroyoCalles.preparar(d.get("calles", []), d.get("cruces", [])))
	for n: Vector2i in ArroyoCalles.faltantes(k):
		var r := "res://mapa/intermedio/c_%d_%d.json" % [n.x, n.y]
		var dv: Variant = JSON.parse_string(FileAccess.get_file_as_string(r)) if FileAccess.file_exists(r) else null
		ArroyoCalles.registrar(n, ArroyoCalles.preparar(dv.get("calles", []), dv.get("cruces", [])) if dv is Dictionary else {})
