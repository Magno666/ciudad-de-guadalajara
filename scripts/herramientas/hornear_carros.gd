extends SceneTree
## Hornea los modelos de carro para que pesen poco al dibujarse.
##
##   godot --headless --path . --script res://scripts/herramientas/hornear_carros.gd \
##     [-- --config=res://recursos/vehiculos/horneado_carros.tres] [--solo=taxi,sedan]
##
## Lee cada modelo editable de `dir_fuente` (escenas/vehiculos/modelos/fuente/,
## material) y escribe en `dir_destino` (escenas/vehiculos/modelos/) la versión
## que usa el juego, con el mismo contrato (Carroceria, Rueda_DI/DD/TI/TD,
## Asiento, metas radio_rueda/masa_kg/tipo):
##   - Un solo material por modelo (recursos/vehiculos/carro.gdshader, llamado
##     "Pintura"): el color de cada pieza va en el vértice, la pintura es un
##     uniforme (Carro._pintar lo cambia) y la textura de calcas ("Detalles")
##     se mezcla encima, ya sin transparencia.
##   - Carroceria: 1 superficie. Cada llanta: 1 superficie (malla compartida).
##   - Medio: carrocería con las llantas fijas pegadas, 1 superficie; se ve de
##     distancia_medio a distancia_lejos (HLOD de Godot: Carroceria y llantas
##     tienen visibility_parent = Medio, Medio tiene visibility_parent = Lejos).
##   - Lejos: sin piezas chicas ni calcas, llantas de pocos lados; de
##     distancia_lejos a distancia_fin.
##   - Sombra: la malla de Lejos en modo "solo sombra"; las demás no proyectan.
## Si cambia un modelo fuente, se vuelve a correr esto (y `godot --import`).

const RUEDAS := ["Rueda_DI", "Rueda_DD", "Rueda_TI", "Rueda_TD"]
const NOMBRES_HORNEADOS := ["Carroceria", "Medio", "Lejos", "Sombra"]

var cfg: ConfigHorneadoCarros


func _initialize() -> void:
	var ruta_cfg := "res://recursos/vehiculos/horneado_carros.tres"
	var solo := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--config="):
			ruta_cfg = a.trim_prefix("--config=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
	cfg = load(ruta_cfg)
	var errores := 0
	for nombre in cfg.modelos:
		if not solo.is_empty() and not solo.has(nombre):
			continue
		if not _hornear(nombre):
			errores += 1
	quit(1 if errores > 0 else 0)


# ---------------------------------------------------------------- un modelo

func _hornear(nombre: String) -> bool:
	var ruta_fuente := cfg.dir_fuente.path_join(nombre + ".tscn")
	var ruta_destino := cfg.dir_destino.path_join(nombre + ".tscn")
	var escena: PackedScene = load(ruta_fuente)
	if escena == null:
		push_error("hornear_carros: no se pudo abrir %s" % ruta_fuente)
		return false
	var fuente: Node3D = escena.instantiate()
	var info := {"textura": null, "pintura": Color.WHITE, "superficies": 0, "tris": 0}

	# carrocería: todas las mallas que no son llantas, en coordenadas del modelo
	var cuerpo := _sopa()
	for mi in _mallas(fuente):
		if _rueda_de(mi, fuente) == null:
			_agregar_malla(cuerpo, mi, _relativo(mi, fuente), info)
	# llantas: cada una en sus coordenadas locales; misma malla → misma sopa
	var ruedas := {}       # nombre → Node3D fuente
	var sopa_rueda := {}   # nombre → sopa local
	var por_malla := {}    # firma de mallas → sopa (comparte la malla horneada)
	# Las llantas que traiga el modelo: 4 (carros, camión), 2 (moto, bici:
	# Rueda_DI y Rueda_TI) o ninguna (Tren Ligero, solo visual).
	for r: String in RUEDAS:
		var nodo := fuente.get_node_or_null(r) as Node3D
		if nodo == null:
			continue
		ruedas[r] = nodo
		var firma := ""
		for mi in _mallas(nodo):
			firma += str(mi.mesh.get_rid().get_id()) + ";"
		if not por_malla.has(firma):
			var s := _sopa()
			for mi in _mallas(nodo):
				_agregar_malla(s, mi, _relativo(mi, nodo), info)
			por_malla[firma] = s
		sopa_rueda[r] = por_malla[firma]

	var mat := ShaderMaterial.new()
	mat.resource_name = "Pintura"
	mat.shader = cfg.shader
	mat.set_shader_parameter("pintura", info["pintura"])
	if info["textura"] != null:
		mat.set_shader_parameter("detalles", info["textura"])

	# medio: carrocería + llantas fijas
	var medio := _copia(cuerpo)
	for r: String in ruedas:
		_unir(medio, sopa_rueda[r], (ruedas[r] as Node3D).transform)
	# lejos: piezas grandes, sin calcas, llantas simples
	var lejos := _piezas_grandes(cuerpo)
	for r: String in ruedas:
		_unir(lejos, _llanta_simple(sopa_rueda[r]), (ruedas[r] as Node3D).transform)

	var raiz := Node3D.new()
	raiz.name = fuente.name
	for m in fuente.get_meta_list():
		raiz.set_meta(m, fuente.get_meta(m))
	raiz.set_meta("horneado_de", ruta_fuente)
	var sombra_aparte := cfg.sombra_aparte
	var sin_sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var con_sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var n_cuerpo := _instancia(raiz, "Carroceria", _a_malla(cuerpo, mat), sin_sombra if sombra_aparte else con_sombra)
	n_cuerpo.visibility_parent = NodePath("../Medio")
	var mallas_rueda := {}
	for r: String in ruedas:
		var s: Dictionary = sopa_rueda[r]
		if not mallas_rueda.has(s):
			mallas_rueda[s] = _a_malla(s, mat)
		var nr := _instancia(raiz, r, mallas_rueda[s], sin_sombra)
		nr.transform = (ruedas[r] as Node3D).transform
		nr.visibility_parent = NodePath("../Medio")
	var n_medio := _instancia(raiz, "Medio", _a_malla(medio, mat), sin_sombra if sombra_aparte else con_sombra)
	n_medio.visibility_range_begin = cfg.distancia_medio
	n_medio.visibility_range_begin_margin = cfg.margen
	n_medio.visibility_parent = NodePath("../Lejos")
	var malla_lejos := _a_malla(lejos, mat)
	var n_lejos := _instancia(raiz, "Lejos", malla_lejos, sin_sombra if sombra_aparte else con_sombra)
	n_lejos.visibility_range_begin = cfg.distancia_lejos
	n_lejos.visibility_range_begin_margin = cfg.margen
	n_lejos.visibility_range_end = cfg.distancia_fin
	n_lejos.visibility_range_end_margin = cfg.margen
	if sombra_aparte:
		var n_sombra := _instancia(raiz, "Sombra", malla_lejos, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		n_sombra.visibility_range_end = cfg.distancia_fin
		n_sombra.visibility_range_end_margin = cfg.margen
	# lo demás (Asiento y otros marcadores) se copia tal cual
	for h in fuente.get_children():
		if RUEDAS.has(str(h.name)) or not _mallas(h).is_empty():
			continue
		if NOMBRES_HORNEADOS.has(str(h.name)):
			push_warning("hornear_carros: %s: se ignora el nodo %s (nombre reservado)" % [nombre, h.name])
			continue
		var copia := h.duplicate()
		raiz.add_child(copia)
		_dueno(copia, raiz)

	var empacada := PackedScene.new()
	var err := empacada.pack(raiz)
	if err == OK:
		err = ResourceSaver.save(empacada, ruta_destino)
	var n_rueda: int = (sopa_rueda[ruedas.keys()[0]] as Dictionary)["pos"].size() / 3 if not ruedas.is_empty() else 0
	print("%-9s fuente: %d superficies, %d triángulos → carrocería %d tri + llanta %d tri (1 sup. c/u), medio %d tri, lejos %d tri  [%s]" % [
		nombre, info["superficies"], info["tris"], cuerpo["pos"].size() / 3, n_rueda,
		medio["pos"].size() / 3, lejos["pos"].size() / 3, error_string(err)])
	raiz.free()
	fuente.free()
	return err == OK


func _instancia(raiz: Node3D, nombre: String, malla: Mesh, sombra: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nombre
	mi.mesh = malla
	mi.cast_shadow = sombra as GeometryInstance3D.ShadowCastingSetting
	raiz.add_child(mi)
	mi.owner = raiz
	return mi


func _dueno(n: Node, raiz: Node) -> void:
	n.owner = raiz
	for h in n.get_children():
		_dueno(h, raiz)


# ---------------------------------------------------------------- recorrer la fuente

func _mallas(n: Node) -> Array[MeshInstance3D]:
	var lista: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		lista.append(n)
	for h in n.get_children():
		lista.append_array(_mallas(h))
	return lista


func _rueda_de(n: Node, raiz: Node) -> Node:
	while n != null and n != raiz:
		if RUEDAS.has(str(n.name)) and n.get_parent() == raiz:
			return n
		n = n.get_parent()
	return null


## Transform de `n` en coordenadas de `hasta` (fuera del árbol de escena).
func _relativo(n: Node3D, hasta: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != hasta:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t


# ---------------------------------------------------------------- sopa de triángulos
# Diccionario con arreglos paralelos, 3 vértices por triángulo:
#   pos, nor (Vector3), col (Color: rgb = color sRGB, a = 1 si es pintura), uv (−1 = sin calca)

func _sopa() -> Dictionary:
	return {"pos": PackedVector3Array(), "nor": PackedVector3Array(), "col": PackedColorArray(), "uv": PackedVector2Array()}


func _copia(s: Dictionary) -> Dictionary:
	return {"pos": s["pos"].duplicate(), "nor": s["nor"].duplicate(), "col": s["col"].duplicate(), "uv": s["uv"].duplicate()}


func _unir(a: Dictionary, b: Dictionary, xf: Transform3D) -> void:
	var nb := xf.basis.inverse().transposed()
	for i in b["pos"].size():
		a["pos"].append(xf * (b["pos"][i] as Vector3))
		a["nor"].append((nb * (b["nor"][i] as Vector3)).normalized())
		a["col"].append(b["col"][i])
		a["uv"].append(b["uv"][i])


func _agregar_malla(s: Dictionary, mi: MeshInstance3D, xf: Transform3D, info: Dictionary) -> void:
	var nb := xf.basis.inverse().transposed()
	for k in mi.mesh.get_surface_count():
		# PrimitiveMesh (CylinderMesh, BoxMesh…) siempre es de triángulos
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(k) != Mesh.PRIMITIVE_TRIANGLES:
			push_warning("hornear_carros: %s superficie %d no es de triángulos; se omite" % [mi.name, k])
			continue
		var arr := mi.mesh.surface_get_arrays(k)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if v.is_empty():
			continue
		info["superficies"] += 1
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var m := _material(mi.get_active_material(k), info)
		var color: Color = m["color"]
		var usa_uv: bool = m["calca"] and not uvs.is_empty()
		var doble: bool = m["doble"]
		var calca_encima: bool = usa_uv and color.a > 0.5
		for t in range(0, idx.size() - 2, 3):
			var tri := [idx[t], idx[t + 1], idx[t + 2]]
			var p := []
			for i: int in tri:
				p.append(xf * v[i])
			# Godot: cara frontal = horaria vista desde la cámara, o sea que se ve
			# desde el lado contrario a cross(p1 - p0, p2 - p0).
			var n_cara := -((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).normalized()
			for lado in (2 if doble else 1):
				var orden := [0, 1, 2] if lado == 0 else [0, 2, 1]
				var signo := 1.0 if lado == 0 else -1.0
				for o: int in orden:
					var i: int = tri[o]
					s["pos"].append(p[o])
					var n: Vector3 = (nb * nrm[i]).normalized() if not nrm.is_empty() else n_cara
					if calca_encima:
						# la calca se veía encima de la pintura iluminada: va con
						# la normal hacia el lado desde el que se ve cada copia
						n = n_cara
					s["nor"].append(n * signo)
					s["col"].append(color)
					s["uv"].append(uvs[i] if usa_uv else Vector2(-1, -1))
			info["tris"] += 1


## Qué se hornea de un material fuente: color base, si es pintura (alfa 1 del
## vértice), si trae textura de calcas y si es de doble cara.
func _material(mat: Material, info: Dictionary) -> Dictionary:
	var r := {"color": Color.WHITE, "calca": false, "doble": false}
	var bm := mat as BaseMaterial3D
	if bm == null:
		if mat != null:
			push_warning("hornear_carros: material %s no es BaseMaterial3D; se usa blanco" % mat)
		return r
	var color := bm.albedo_color
	color.a = 0.0
	r["doble"] = bm.cull_mode == BaseMaterial3D.CULL_DISABLED
	if bm.resource_name == "Pintura":
		info["pintura"] = Color(bm.albedo_color, 1.0)
		color.a = 1.0
	if bm.albedo_texture != null:
		if info["textura"] != null and info["textura"] != bm.albedo_texture:
			push_error("hornear_carros: más de una textura en el modelo (falta atlas); se usa solo la primera")
		else:
			info["textura"] = bm.albedo_texture
			r["calca"] = true
			# con mezcla alfa la calca va sobre la pintura que tiene detrás
			if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				color.a = 1.0
	r["color"] = color
	return r


## Solo las piezas (triángulos conectados) cuya cara más grande pasa de
## area_minima_pieza, y sin calcas.
func _piezas_grandes(s: Dictionary) -> Dictionary:
	var padre := {}
	var pos: PackedVector3Array = s["pos"]
	var claves: Array[Vector3i] = []
	for p in pos:
		var k := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
		claves.append(k)
		if not padre.has(k):
			padre[k] = k
	for t in range(0, pos.size(), 3):
		var a := _raiz(padre, claves[t])
		for j in [1, 2]:
			var b := _raiz(padre, claves[t + j])
			if a != b:
				padre[b] = a
	var cajas := {}
	for t in range(0, pos.size(), 3):
		var r := _raiz(padre, claves[t])
		var caja: AABB = cajas.get(r, AABB(pos[t], Vector3.ZERO))
		for j in 3:
			caja = caja.expand(pos[t + j])
		cajas[r] = caja
	var salida := _sopa()
	for t in range(0, pos.size(), 3):
		if (s["uv"][t] as Vector2).x >= 0.0:
			continue
		var tam: Vector3 = (cajas[_raiz(padre, claves[t])] as AABB).size
		var d := [tam.x, tam.y, tam.z]
		d.sort()
		if d[1] * d[2] < cfg.area_minima_pieza:
			continue
		for j in 3:
			salida["pos"].append(pos[t + j])
			salida["nor"].append(s["nor"][t + j])
			salida["col"].append(s["col"][t + j])
			salida["uv"].append(s["uv"][t + j])
	return salida


func _raiz(padre: Dictionary, k: Vector3i) -> Vector3i:
	while padre[k] != k:
		padre[k] = padre[padre[k]]
		k = padre[k]
	return k


## Cilindro de pocos lados del tamaño de la llanta (eje = su medida más chica),
## del color de lo más externo (el hule).
func _llanta_simple(s: Dictionary) -> Dictionary:
	var pos: PackedVector3Array = s["pos"]
	var caja := AABB(pos[0], Vector3.ZERO)
	for p in pos:
		caja = caja.expand(p)
	var c := caja.get_center()
	var tam := caja.size
	var eje := tam.min_axis_index()
	var radio := 0.0
	var color := Color.BLACK
	for i in pos.size():
		var d := pos[i] - c
		d[eje] = 0.0
		if d.length() > radio:
			radio = d.length()
			color = s["col"][i]
	var cil := CylinderMesh.new()
	cil.top_radius = radio
	cil.bottom_radius = radio
	cil.height = tam[eje]
	cil.radial_segments = cfg.lados_llanta_lejos
	cil.rings = 0
	var arr := cil.get_mesh_arrays()
	var base := Basis.IDENTITY
	if eje == Vector3.AXIS_X:
		base = Basis(Vector3.BACK, PI / 2)
	elif eje == Vector3.AXIS_Z:
		base = Basis(Vector3.RIGHT, PI / 2)
	var xf := Transform3D(base, c)
	var salida := _sopa()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in idx:
		salida["pos"].append(xf * v[i])
		salida["nor"].append(base * n[i])
		salida["col"].append(color)
		salida["uv"].append(Vector2(-1, -1))
	return salida


func _a_malla(s: Dictionary, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in s["pos"].size():
		st.set_color(s["col"][i])
		st.set_normal(s["nor"][i])
		st.set_uv(s["uv"][i])
		st.add_vertex(s["pos"][i])
	st.index()
	st.set_material(mat)
	return st.commit()
