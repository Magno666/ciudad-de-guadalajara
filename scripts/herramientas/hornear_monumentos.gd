extends SceneTree
## Hornea los monumentos (modelados por código en scripts/monumentos/modelos/<id>.gd)
## a escenas listas para el juego: escenas/monumentos/<id>.scn + <id>_lejos.res.
##
##   godot --headless --path . --script res://scripts/herramientas/hornear_monumentos.gd \
##       [-- --atlas] [--solo=catedral,minerva]
##
## --atlas: además (re)genera recursos/texturas/atlas_monumentos.png (después hay
## que correr `godot --headless --import` antes de hornear, para que el material
## encuentre la textura importada).
##
## Cada escena (raíz Node3D, ancla en y = 0 = piso):
##   Detalle  MeshInstance3D, 1 superficie, visibility_range_end = lod_m
##   Lejos    MeshInstance3D (malla externa <id>_lejos.res, < ~2 mil triángulos),
##            visibility_range_begin = lod_m, sin sombra
##   Colision StaticBody3D con cajas y cilindros (capa 1, como las paredes del mapa)
##   <pieza>  MeshInstance3D por cada pieza móvil del modelo (opcional: si el
##            modelo trae `func piezas() -> Array` de {"nombre", "xf", "construir":
##            Callable(k: KitMonumento), "script": ruta}); malla propia con el
##            mismo material (1 draw call más), visibility_range_end = lod_m.
##            P. ej. el carrusel de los 12 apóstoles del Expiatorio. Una pieza
##            puede traer "lod_m" (rango propio; las estatuas de la Rotonda) y
##            "sombra": false y "material": ruta de un material propio (los
##            chorros animados de Las Danzarinas: recursos/fuente_danzante.tres).
##            Con "malla" (ruta) + "instancias" es una malla ya hecha repetida
##            (árboles realistas de las jardineras): ver _pieza_malla.
##   Texto<n> Label3D por cada inscripción del modelo (KitMonumento.texto), solo
##            de cerca (< 220 m o lod_m).
##   meta "asientos" (si hay): orillas donde sentarse (KitMonumento.asiento_*),
##            las usa Interacciones vía Monumentos.asientos_cerca()
##   Peatonal StaticBody3D (si hay) con las rampas de las escalinatas y basamentos
##            bajos, en la capa peatonal (ConfigInteracciones.capa_peatonal):
##            solo el jugador la pisa, los carros no la ven
## La malla lejana va aparte porque el nodo Monumentos la usa sola, siempre
## cargada, como silueta lejana del monumento (ver docs/monumentos.md).

const JSON_RUTA := "res://mapa/monumentos/monumentos.json"
const MATERIAL := "res://recursos/mat_monumentos.tres"
const ATLAS := "res://recursos/texturas/atlas_monumentos.png"
const DESTINO := "res://escenas/monumentos/"
const LOD_M := 350.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var solo := PackedStringArray()
	for a in args:
		if a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
	if args.has("--atlas"):
		var t0 := Time.get_ticks_msec()
		var img := AtlasMonumentos.generar()
		img.save_png(ProjectSettings.globalize_path(ATLAS))
		print("Atlas de monumentos: %s (%d ms). Corre godot --headless --import antes de hornear." % [ATLAS, Time.get_ticks_msec() - t0])
		quit()
		return
	var mat: Material = load(MATERIAL)
	if mat == null:
		push_error("No cargó %s (¿falta importar el atlas?)" % MATERIAL)
		quit(1)
		return
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JSON_RUTA))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DESTINO))
	var errores := 0
	print("%-18s %9s %8s %6s %s" % ["monumento", "detalle", "lejos", "colis.", "ms"])
	for m: Dictionary in datos["monumentos"]:
		var id: String = m["id"]
		if not solo.is_empty() and not solo.has(id):
			continue
		var ruta_modelo := "res://scripts/monumentos/modelos/%s.gd" % id
		if not ResourceLoader.exists(ruta_modelo):
			print("%-18s (sin modelo todavía)" % id)
			continue
		if not _hornear(m, load(ruta_modelo), mat):
			errores += 1
	quit(1 if errores > 0 else 0)


## Huellas OSM (metros reales) pasadas a coordenadas locales del monumento.
static func huellas_locales(m: Dictionary) -> Array:
	var r: Array = []
	var inv := Basis(Vector3.UP, deg_to_rad(-float(m.get("rot", 0.0))))
	var ancla := Vector3(float(m["x"]), 0, float(m["z"]))
	for pol in m.get("exclusion", []):
		var p := PackedVector2Array()
		for q in pol:
			var v := inv * (Vector3(float(q[0]), 0, float(q[1])) - ancla)
			p.append(Vector2(v.x, v.z))
		r.append(p)
	return r


func _armar(script: Script, m: Dictionary, lejos: bool) -> KitMonumento:
	var k := KitMonumento.new(lejos)
	k.datos = m.duplicate()
	k.datos["huellas_locales"] = huellas_locales(m)
	if not script.can_instantiate():
		push_error("No se pudo abrir el modelo %s" % m["id"])
		return k
	var modelo = script.new()
	modelo.construir(k)
	return k


func _hornear(m: Dictionary, script: Script, mat: Material) -> bool:
	var t0 := Time.get_ticks_msec()
	var id: String = m["id"]
	var lod := float(m.get("lod_m", LOD_M))
	var kd := _armar(script, m, false)
	var kl := _armar(script, m, true)
	var md := kd.terminar()
	var ml := kl.terminar()
	md.surface_set_material(0, mat)
	ml.surface_set_material(0, mat)
	var ruta_lejos := DESTINO + id + "_lejos.res"
	if ResourceSaver.save(ml, ruta_lejos, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("No se guardó %s" % ruta_lejos)
		return false
	ml.take_over_path(ruta_lejos)

	var raiz := Node3D.new()
	raiz.name = "Monumento_" + id
	raiz.set_meta("id", id)
	raiz.set_meta("nombre", m["nombre"])
	raiz.set_meta("triangulos_detalle", kd.tris)
	raiz.set_meta("triangulos_lejos", kl.tris)
	if not kd.asientos.is_empty():
		raiz.set_meta("asientos", kd.asientos)  # KitMonumento.asiento_*: «E · Sentarte»
	var det := MeshInstance3D.new()
	det.name = "Detalle"
	det.mesh = md
	det.visibility_range_end = lod
	det.visibility_range_end_margin = 20.0
	raiz.add_child(det)
	det.owner = raiz
	var lej := MeshInstance3D.new()
	lej.name = "Lejos"
	lej.mesh = ml
	lej.visibility_range_begin = lod
	lej.visibility_range_begin_margin = 20.0
	lej.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raiz.add_child(lej)
	lej.owner = raiz
	var piezas_tris := 0
	var modelo_p = script.new() if script.can_instantiate() else null
	if modelo_p != null and modelo_p.has_method("piezas"):
		for p: Dictionary in modelo_p.piezas():
			if p.has("malla"):
				_pieza_malla(raiz, p, lod)
				continue
			var kp := KitMonumento.new(false)
			kp.datos = m.duplicate()
			(p["construir"] as Callable).call(kp)
			var mp := kp.terminar()
			# una pieza puede traer su propio material (p. ej. chorros animados)
			mp.surface_set_material(0, load(str(p["material"])) if p.has("material") else mat)
			piezas_tris += kp.tris
			var mi := MeshInstance3D.new()
			mi.name = str(p["nombre"])
			mi.mesh = mp
			mi.transform = p.get("xf", Transform3D.IDENTITY)
			mi.visibility_range_end = float(p.get("lod_m", lod))
			mi.visibility_range_end_margin = 10.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if p.get("sombra", true) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if p.has("script"):
				mi.set_script(load(str(p["script"])))
			raiz.add_child(mi)
			mi.owner = raiz
	raiz.set_meta("triangulos_piezas", piezas_tris)
	# inscripciones legibles (KitMonumento.texto): Label3D opacos, solo de cerca
	var nt := 0
	for t: Dictionary in kd.textos:
		var lb := Label3D.new()
		lb.name = "Texto%d" % nt
		nt += 1
		lb.text = str(t["texto"])
		lb.font_size = 64
		lb.outline_size = 0
		# alto de las mayúsculas ≈ 0.72 del tamaño de letra
		lb.pixel_size = float(t["alto"]) / (64.0 * 0.72)
		lb.modulate = t["color"]
		lb.shaded = true
		lb.double_sided = false
		lb.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lb.visibility_range_end = minf(lod, float(t.get("lod_m", 220.0)))
		lb.transform = t["xf"]
		raiz.add_child(lb)
		lb.owner = raiz
	var cuerpos := {}
	var i := 0
	for c: Dictionary in kd.colisiones:
		var peatonal: bool = c.get("peatonal", false)
		if not cuerpos.has(peatonal):
			var cuerpo := StaticBody3D.new()
			cuerpo.name = "Peatonal" if peatonal else "Colision"
			if peatonal:
				# solo el jugador la pisa (scripts/interacciones/ le prende la capa)
				cuerpo.collision_layer = 1 << (_capa_peatonal() - 1)
				cuerpo.collision_mask = 0
			raiz.add_child(cuerpo)
			cuerpo.owner = raiz
			cuerpos[peatonal] = cuerpo
		var cuerpo: StaticBody3D = cuerpos[peatonal]
		var cs := CollisionShape3D.new()
		cs.name = "F%d" % i
		i += 1
		cs.transform = c["xf"]
		if c["tipo"] == "caja":
			var b := BoxShape3D.new()
			b.size = c["tam"]
			cs.shape = b
		else:
			var cil := CylinderShape3D.new()
			cil.radius = c["r"]
			cil.height = c["h"]
			cs.shape = cil
		cuerpo.add_child(cs)
		cs.owner = raiz
	var empaque := PackedScene.new()
	empaque.pack(raiz)
	var ruta := DESTINO + id + ".scn"
	var err := ResourceSaver.save(empaque, ruta, ResourceSaver.FLAG_COMPRESS)
	raiz.free()
	if err != OK:
		push_error("No se guardó %s: %s" % [ruta, err])
		return false
	print("%-18s %9d %8d %6d %d%s%s" % [id, kd.tris, kl.tris, kd.colisiones.size(), Time.get_ticks_msec() - t0,
		"  (+%d piezas)" % piezas_tris if piezas_tris > 0 else "", "  (+%d textos)" % nt if nt > 0 else ""])
	if kd.tris > 50000:
		push_warning("%s: %d triángulos de detalle (> 50 mil)" % [id, kd.tris])
	if kl.tris > 2000:
		push_warning("%s: %d triángulos de lejos (> 2 mil)" % [id, kl.tris])
	return true


## Capa de colisión peatonal (recursos/interacciones/config_interacciones.tres).
## Pieza con una malla ya hecha repetida (los árboles realistas de las
## jardineras): {"nombre", "malla": ruta, "instancias": [Transform3D], "script",
## "lod_m"}. NO se hornea la MultiMesh (con --headless se guarda vacía, ver
## docs/colisiones.md): las transformaciones van como meta "instancias" y el
## script de la pieza (p. ej. scripts/monumentos/arboles_monumento.gd) la arma
## al cargar.
func _pieza_malla(raiz: Node3D, p: Dictionary, lod: float) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = str(p["nombre"])
	mmi.set_meta("malla", str(p["malla"]))
	mmi.set_meta("instancias", p["instancias"])
	mmi.set_meta("lod_m", float(p.get("lod_m", lod)))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if p.get("sombra", true) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if p.has("script"):
		mmi.set_script(load(str(p["script"])))
	raiz.add_child(mmi)
	mmi.owner = raiz


static func _capa_peatonal() -> int:
	var cfg := load("res://recursos/interacciones/config_interacciones.tres") as ConfigInteracciones
	return cfg.capa_peatonal if cfg else 10
