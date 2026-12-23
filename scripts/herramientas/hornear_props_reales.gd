extends "res://scripts/herramientas/hornear_carros_reales.gd"
## Mobiliario realista: convierte los modelos de Poly Haven (glTF, CC0) y arma
## los que no tienen equivalente libre (semáforo, tinaco) en mallas de un solo
## material con un atlas compartido, para las MultiMesh de PropsCercanos
## (scripts/props/props_cercanos.gd).
##
##   godot --headless --path . --script res://scripts/herramientas/hornear_props_reales.gd \
##     -- --fuentes=/carpeta/con/los/gltf [--config=res://recursos/props/reales/props_reales.tres]
##   godot --headless --path . --import
##
## Antes, para el árbol: scripts/herramientas/hornear_arbol_impostor.gd (fotos).
## Escribe en dir_destino: <tipo>.res (de cerca) y <tipo>_lejos.res (reducida,
## para las MultiMesh de los cuadros), props_atlas.png (+ .import),
## props_material.tres, props_material_lejos.tres y, para el árbol, arbol.res
## (cuadros cruzados, igual de cerca y de lejos) con arbol_material.tres. Reusa la lectura, el atlas y la
## reducción de hornear_carros_reales.gd.

var pc: ConfigPropsReales


func _initialize() -> void:
	var ruta_cfg := "res://recursos/props/reales/props_reales.tres"
	var fuentes := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--config="):
			ruta_cfg = a.trim_prefix("--config=")
		elif a.begins_with("--fuentes="):
			fuentes = a.trim_prefix("--fuentes=")
	pc = load(ruta_cfg)
	if fuentes == "":
		fuentes = pc.dir_fuentes
	cfg = ConfigHorneadoReales.new()
	cfg.tam_atlas = pc.tam_atlas
	cfg.tam_textura = pc.tam_textura
	cfg.borde_px = pc.borde_px
	cfg.error_medio = pc.error_reduccion
	cfg.rugosidad_otro = pc.rugosidad
	cfg.rugosidad_cromo = pc.rugosidad_metal
	cfg.rugosidad_vidrio = 0.1
	cfg.color_vidrio = Color(0.75, 0.72, 0.6)
	quit(0 if _hornear_todo(fuentes) else 1)


func _hornear_todo(fuentes: String) -> bool:
	_imagenes.clear()
	_por_textura.clear()
	_promedio.clear()
	var sopas := {}
	var arbol: ConfigPropReal = null
	for p in pc.props:
		match p.procedural:
			"arbol":
				arbol = p
				continue
			"semaforo":
				sopas[p.tipo] = _semaforo()
			"tinaco":
				sopas[p.tipo] = _tinaco()
			_:
				var s := _leer(p, fuentes.path_join(p.archivo))
				if s.is_empty():
					return false
				sopas[p.tipo] = s
		var piezas := _sopa()
		for pieza in p.cajas:
			_pieza(piezas, pieza)
		_unir(sopas[p.tipo], piezas)
	var atlas := _atlas(null)
	if atlas.is_empty():
		return false
	var ruta_png := pc.dir_destino.path_join("props_atlas.png")
	(atlas["imagen"] as Image).save_png(ProjectSettings.globalize_path(ruta_png))
	_escribir_import(ruta_png)
	var ruta_mat := pc.dir_destino.path_join("props_material.tres")
	_escribir_material_props(ruta_mat, ruta_png)
	var mat := ShaderMaterial.new()
	mat.take_over_path(ruta_mat)
	var ruta_mat_lejos := pc.dir_destino.path_join("props_material_lejos.tres")
	_escribir_material_props(ruta_mat_lejos, ruta_png, true)
	var mat_lejos := ShaderMaterial.new()
	mat_lejos.take_over_path(ruta_mat_lejos)
	var ok := true
	for p in pc.props:
		if not sopas.has(p.tipo):
			continue
		var tipo := p.tipo
		var s: Dictionary = sopas[tipo]
		_a_atlas(s, atlas["rects"], atlas["blanco"], float(pc.tam_atlas))
		if _tris(s) > p.tris_max:
			s = _reducir(s, p.tris_max, true)
		var caja := _caja(s, Transform3D.IDENTITY)
		var err := ResourceSaver.save(_a_malla(s, mat), pc.dir_destino.path_join(tipo + ".res"))
		var lejos := _reducir(s, p.tris_lejos, true) if _tris(s) > p.tris_lejos else s
		# Si la reducción se come la pieza (pasa con piezas muy delgadas), se
		# reintenta sin soldar por uv y luego con el doble de presupuesto.
		var meta := p.tris_lejos
		while _tris(lejos) == 0 and meta < _tris(s):
			lejos = _reducir(s, meta, false)
			meta *= 2
		if _tris(lejos) == 0:
			lejos = s
		if err == OK:
			err = ResourceSaver.save(_a_malla(lejos, mat_lejos), pc.dir_destino.path_join(tipo + "_lejos.res"))
		ok = ok and err == OK
		print("%-9s %5d tri (lejos %d), %.2f × %.2f × %.2f m  [%s]" % [tipo, _tris(s), _tris(lejos), caja.size.x, caja.size.y, caja.size.z, error_string(err)])
	if arbol:
		ok = ok and _arbol(arbol)
	print("atlas: %d texturas en %d px" % [_imagenes.size(), pc.tam_atlas])
	return ok


## Lee un glTF: piezas no omitidas, giro, escala al alto, base en y=0 centrada,
## y reduce a tris_max.
func _leer(p: ConfigPropReal, ruta: String) -> Dictionary:
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	if doc.append_from_file(ruta, estado) != OK:
		push_error("hornear_props_reales: no se pudo leer %s" % ruta)
		return {}
	var escena: Node = doc.generate_scene(estado)
	var s := _sopa()
	for mi in _mallas(escena):
		var nombre := _nombre_completo(mi, escena).to_lower()
		var omitir := false
		for o in p.omitir:
			if nombre.contains(o):
				omitir = true
		if not omitir:
			_agregar_malla(s, mi, _relativo(mi, escena), p)
	escena.free()
	if _tris(s) == 0:
		push_error("hornear_props_reales: %s quedó vacío" % p.tipo)
		return {}
	var giro := Basis(Vector3.UP, deg_to_rad(p.giro_y))
	var caja := _caja(s, Transform3D(giro))
	var escala := p.alto_m / caja.size.y
	var base := giro.scaled(Vector3.ONE * escala)
	base = Basis.from_scale(p.estirar) * base
	var xf := Transform3D(base, Vector3.ZERO)
	caja = _caja(s, xf)
	xf.origin = -Vector3(caja.get_center().x, caja.position.y, caja.get_center().z) + p.corrimiento
	s = _transformar(s, xf)
	return s


func _escribir_material_props(ruta: String, ruta_png: String, invertir := false) -> void:
	var f := FileAccess.open(ruta, FileAccess.WRITE)
	f.store_string("""[gd_resource type="ShaderMaterial" load_steps=3 format=3]

[ext_resource type="Shader" path="%s" id="1"]
[ext_resource type="Texture2D" path="%s" id="2"]

[resource]
resource_name = "Mobiliario"
render_priority = 0
shader = ExtResource("1")
shader_parameter/atlas = ExtResource("2")
shader_parameter/centro = Vector3(0, 0, 0)
shader_parameter/radio = 60.0
shader_parameter/invertir = %s
""" % [pc.shader.resource_path, ruta_png, "true" if invertir else "false"])


# ---------------------------------------------------------------- árbol

func _arbol(p: ConfigPropReal) -> bool:
	var img := Image.load_from_file(ProjectSettings.globalize_path(pc.impostor_arbol))
	if img == null:
		push_error("hornear_props_reales: falta %s (corre hornear_arbol_impostor.gd)" % pc.impostor_arbol)
		return false
	var n := pc.vistas_arbol
	var ancho := p.alto_m * (float(img.get_width()) / n) / float(img.get_height())
	var s := _sopa()
	var c := Color(1, 1, 1, 0)
	for k in n:
		var ang := PI * k / n
		# la foto k se tomó desde dir = (sin, 0, cos): su derecha es (cos, 0, -sin)
		var u := Vector3(cos(ang), 0, -sin(ang))
		var esq := [-u * ancho * 0.5, u * ancho * 0.5, u * ancho * 0.5 + Vector3.UP * p.alto_m, -u * ancho * 0.5 + Vector3.UP * p.alto_m]
		var u0 := float(k) / n
		var u1 := float(k + 1) / n
		var uvs := [Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0)]
		_cuadro(s, esq, uvs, Vector3(sin(ang), 0, cos(ang)), c, Vector2(0.9, 1.0), -1)
	var ruta_mat := pc.dir_destino.path_join("arbol_material.tres")
	var f := FileAccess.open(ruta_mat, FileAccess.WRITE)
	f.store_string("""[gd_resource type="ShaderMaterial" load_steps=3 format=3]

[ext_resource type="Shader" path="%s" id="1"]
[ext_resource type="Texture2D" path="%s" id="2"]

[resource]
resource_name = "Arbol"
render_priority = 0
shader = ExtResource("1")
shader_parameter/fotos = ExtResource("2")
shader_parameter/centro = Vector3(0, 0, 0)
shader_parameter/radio = 1e+09
""" % [pc.shader_arbol.resource_path, pc.impostor_arbol])
	f.close()
	_escribir_import(pc.impostor_arbol)
	var mat := ShaderMaterial.new()
	mat.take_over_path(ruta_mat)
	var err := ResourceSaver.save(_a_malla(s, mat), pc.dir_destino.path_join(p.tipo + ".res"))
	print("%-9s %5d tri (impostor de %d vistas), %.1f × %.1f m  [%s]" % [p.tipo, _tris(s), n, ancho, p.alto_m, error_string(err)])
	return err == OK


# ---------------------------------------------------------------- armados aquí

func _tri3(s: Dictionary, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, rug: float) -> void:
	var orden := [a, c, b] if (b - a).cross(c - a).dot(n) > 0.0 else [a, b, c]
	for p in orden:
		_vert(s, p, n, col, Vector2(-1, -1), Vector2(rug, 1.0), -1, ROL_OTRO)


## Cilindro (o torno, con `perfil` = [Vector2(radio, altura), …]) alrededor del
## eje `eje` (vector unitario) desde `base`.
func _torno(s: Dictionary, base: Vector3, eje: Vector3, perfil: Array, lados: int, col: Color, rug: float) -> void:
	var a := eje.cross(Vector3.RIGHT if absf(eje.x) < 0.9 else Vector3.FORWARD).normalized()
	var b := eje.cross(a).normalized()
	for k in lados:
		var t0 := TAU * k / lados
		var t1 := TAU * (k + 1) / lados
		var r0 := a * cos(t0) + b * sin(t0)
		var r1 := a * cos(t1) + b * sin(t1)
		for j in perfil.size() - 1:
			var p0: Vector2 = perfil[j]
			var p1: Vector2 = perfil[j + 1]
			var v00 := base + eje * p0.y + r0 * p0.x
			var v01 := base + eje * p0.y + r1 * p0.x
			var v10 := base + eje * p1.y + r0 * p1.x
			var v11 := base + eje * p1.y + r1 * p1.x
			# normal del perfil: perpendicular al segmento, hacia afuera
			var d := p1 - p0
			var nrad := Vector2(d.y, -d.x).normalized()
			if nrad.x < 0.0 or (nrad.x == 0.0 and d.x > 0.0):
				nrad = -nrad
			var rm := (r0 + r1).normalized()
			var n := (rm * nrad.x + eje * nrad.y).normalized()
			if p0.x < 1e-4:
				_tri3(s, v00, v11, v10, n, col, rug)
			elif p1.x < 1e-4:
				_tri3(s, v00, v01, v10, n, col, rug)
			else:
				_tri3(s, v00, v01, v11, n, col, rug)
				_tri3(s, v00, v11, v10, n, col, rug)


func _caja_color(s: Dictionary, centro: Vector3, tam: Vector3, col: Color, rug := 0.6) -> void:
	_pieza(s, {"centro": centro, "tam": tam, "color": col, "rugosidad": rug})


## Semáforo de brazo (como los de las avenidas): poste redondo con base, brazo
## hacia la calle (-Z), caja con tres luces y viseras, y uno peatonal en el poste.
func _semaforo() -> Dictionary:
	var s := _sopa()
	var metal := Color(0.3, 0.32, 0.31, 0.0)
	var negro := Color(0.06, 0.065, 0.06, 0.0)
	_torno(s, Vector3.ZERO, Vector3.UP, [Vector2(0, 0), Vector2(0.17, 0), Vector2(0.17, 0.35), Vector2(0.1, 0.42), Vector2(0.09, 5.7), Vector2(0, 5.75)], 14, metal, 0.45)
	# brazo
	_torno(s, Vector3(0, 5.45, 0), Vector3.FORWARD, [Vector2(0, 0), Vector2(0.055, 0), Vector2(0.045, 2.0), Vector2(0, 2.0)], 8, metal, 0.45)
	for z in [-1.15, -1.9]:
		var luz_z: float = z
		_caja_color(s, Vector3(0, 4.95, luz_z), Vector3(0.36, 1.0, 0.26), negro, 0.5)
		_caja_color(s, Vector3(0, 5.4, luz_z), Vector3(0.06, 0.12, 0.06), metal)
		_caja_color(s, Vector3(0, 4.95, luz_z + 0.15), Vector3(0.5, 1.15, 0.03), negro, 0.7)
		var luces := [[5.27, Color(0.75, 0.12, 0.08, 0)], [4.95, Color(0.75, 0.5, 0.08, 0)], [4.63, Color(0.15, 0.6, 0.3, 0)]]
		for l in luces:
			var y: float = l[0]
			_torno(s, Vector3(0, y, luz_z - 0.13), Vector3.FORWARD, [Vector2(0, 0), Vector2(0.105, 0), Vector2(0.105, 0.012), Vector2(0, 0.02)], 12, l[1], 0.15)
			# visera
			_caja_color(s, Vector3(0, y + 0.12, luz_z - 0.22), Vector3(0.26, 0.015, 0.18), negro)
	# peatonal en el poste
	_caja_color(s, Vector3(0, 2.75, -0.2), Vector3(0.32, 0.32, 0.22), negro, 0.5)
	_caja_color(s, Vector3(0, 2.75, -0.315), Vector3(0.22, 0.22, 0.01), Color(0.85, 0.45, 0.12, 0), 0.2)
	_caja_color(s, Vector3(0, 2.75, -0.08), Vector3(0.1, 0.1, 0.1), metal)
	return s


## Tinaco de azotea (negro, con aros), sobre su base de block.
func _tinaco() -> Dictionary:
	var s := _sopa()
	_caja_color(s, Vector3(0, 0.1, 0), Vector3(1.25, 0.2, 1.25), Color(0.55, 0.54, 0.5, 0), 0.95)
	var perfil := [Vector2(0, 0.2), Vector2(0.5, 0.2), Vector2(0.55, 0.26)]
	var y := 0.3
	var anillo := true
	while y < 1.35:
		perfil.append(Vector2(0.56 if anillo else 0.54, y))
		perfil.append(Vector2(0.56 if anillo else 0.54, y + 0.12))
		y += 0.14
		anillo = not anillo
	perfil.append_array([Vector2(0.52, 1.45), Vector2(0.4, 1.53), Vector2(0.22, 1.57), Vector2(0.22, 1.63), Vector2(0, 1.65)])
	_torno(s, Vector3.ZERO, Vector3.UP, perfil, 20, Color(0.07, 0.07, 0.075, 0), 0.5)
	return s
