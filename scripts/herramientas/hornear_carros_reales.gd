extends SceneTree
## Convierte carros realistas descargados (GLB) al contrato de Carro.
##
##   godot --headless --path . --script res://scripts/herramientas/hornear_carros_reales.gd \
##     -- --fuentes=/carpeta/con/los/glb [--solo=taxi,sedan] \
##        [--config=res://recursos/vehiculos/reales/horneado_reales.tres]
##   godot --headless --path . --import   # para importar los atlas nuevos
##
## De dónde salen los GLB y cómo bajarlos: recursos/vehiculos/reales/LEEME.md.
## Por cada ConfigCarroReal de la config escribe:
##   - <dir_texturas>/<tipo>_atlas.png: las texturas del modelo (reducidas),
##     las calcas, la placa genérica y un cuadro blanco, en un atlas (+ .import
##     con mipmaps y compresión de VRAM).
##   - <dir_texturas>/<tipo>_material.tres: el material único "Pintura"
##     (recursos/vehiculos/carro_real.gdshader).
##   - <dir_destino>/<tipo>.tscn con el mismo contrato y HLOD que los horneados
##     low-poly (scripts/herramientas/hornear_carros.gd):
##       Carroceria (1 superficie) + Rueda_DI/DD/TI/TD hasta distancia_medio;
##       Medio (llantas fijas, reducida a ≤ tris_medio_max) hasta distancia_lejos;
##       Lejos (rebanadas + llantas de pocos lados, ~300 tri) hasta distancia_fin;
##       Sombra = Medio en modo solo sombra; Asiento; metas tipo/masa_kg/radio_rueda
##       y el crédito (autor, url, licencia).
## Nada del GLB se ejecuta: solo se leen mallas, materiales e imágenes.

const RUEDAS := ["Rueda_DI", "Rueda_DD", "Rueda_TI", "Rueda_TD"]
const ROL_OTRO := 0
const ROL_PINTURA := 1
const ROL_VIDRIO := 2

var cfg: ConfigHorneadoReales
var _imagenes: Array[Image] = []   # texturas que van al atlas (índice = clave)
var _por_textura := {}             # Texture2D / ruta → índice en _imagenes
var _promedio := {}                # índice → Color promedio (para triángulos que repiten la textura)


func _initialize() -> void:
	var ruta_cfg := "res://recursos/vehiculos/reales/horneado_reales.tres"
	var solo := PackedStringArray()
	var fuentes := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--config="):
			ruta_cfg = a.trim_prefix("--config=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a.begins_with("--fuentes="):
			fuentes = a.trim_prefix("--fuentes=")
	cfg = load(ruta_cfg)
	if fuentes == "":
		fuentes = cfg.dir_fuentes
	var errores := 0
	for m in cfg.modelos:
		if not solo.is_empty() and not solo.has(m.tipo):
			continue
		if not _hornear(m, fuentes.path_join(m.archivo)):
			errores += 1
	quit(1 if errores > 0 else 0)


# ---------------------------------------------------------------- sopa de triángulos
# Arreglos paralelos, 3 vértices por triángulo:
#   pos, nor; col (rgb sRGB, a = 1 pintura); uv (de la textura fuente; luego del
#   atlas); uv2 (rugosidad, modo); tex (índice en _imagenes o -1); rol.

func _sopa() -> Dictionary:
	return {"pos": PackedVector3Array(), "nor": PackedVector3Array(), "col": PackedColorArray(),
		"uv": PackedVector2Array(), "uv2": PackedVector2Array(), "tex": PackedInt32Array(), "rol": PackedInt32Array()}


func _vert(s: Dictionary, p: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2, tex: int, rol: int) -> void:
	s["pos"].append(p)
	s["nor"].append(n)
	s["col"].append(c)
	s["uv"].append(uv)
	s["uv2"].append(uv2)
	s["tex"].append(tex)
	s["rol"].append(rol)


func _copiar_vert(d: Dictionary, s: Dictionary, i: int, xf := Transform3D.IDENTITY) -> void:
	_vert(d, xf * (s["pos"][i] as Vector3), (xf.basis * (s["nor"][i] as Vector3)).normalized(), s["col"][i], s["uv"][i], s["uv2"][i], s["tex"][i], s["rol"][i])


func _tris(s: Dictionary) -> int:
	return s["pos"].size() / 3


# ---------------------------------------------------------------- un modelo

func _hornear(m: ConfigCarroReal, ruta_glb: String) -> bool:
	_imagenes.clear()
	_por_textura.clear()
	_promedio.clear()
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	var err := doc.append_from_file(ruta_glb, estado)
	if err != OK:
		push_error("hornear_carros_reales: no se pudo leer %s (%s)" % [ruta_glb, error_string(err)])
		return false
	var escena: Node = doc.generate_scene(estado)
	var cuerpo := _sopa()
	var llantas := _sopa()
	for mi in _mallas(escena):
		var nombre := _nombre_completo(mi, escena).to_lower()
		var omitir := false
		for o in m.omitir:
			if nombre.contains(o):
				omitir = true
		if omitir:
			continue
		var es_rueda := false
		for r in m.ruedas:
			if nombre.contains(r):
				es_rueda = true
		_agregar_malla(llantas if es_rueda else cuerpo, mi, _relativo(mi, escena), m)
	escena.free()
	if _tris(llantas) == 0 or _tris(cuerpo) == 0:
		push_error("hornear_carros_reales: %s sin llantas o sin carrocería" % m.tipo)
		return false

	# orientación (frente a -Z), escala al largo real, piso en y = 0
	var giro := Basis(Vector3.UP, deg_to_rad(m.giro_y))
	var caja := _caja(cuerpo, Transform3D(giro)).merge(_caja(llantas, Transform3D(giro)))
	var escala := m.largo_m / caja.size.z
	var xf := Transform3D(giro.scaled(Vector3.ONE * escala), Vector3.ZERO)
	var caja_ll := _caja(llantas, xf)
	caja = _caja(cuerpo, xf).merge(caja_ll)
	xf.origin = -Vector3(caja.get_center().x, caja_ll.position.y, caja.get_center().z)
	cuerpo = _transformar(cuerpo, xf)
	llantas = _transformar(llantas, xf)
	caja = _caja(cuerpo, Transform3D.IDENTITY)

	# llantas: 4 por cuadrante (D = delantera, -Z; I = izquierda, -X)
	var por_rueda := {}
	for r in RUEDAS:
		por_rueda[r] = _sopa()
	for t in _tris(llantas):
		var c: Vector3 = (llantas["pos"][3 * t] + llantas["pos"][3 * t + 1] + llantas["pos"][3 * t + 2]) / 3.0
		var r := "Rueda_" + ("D" if c.z < 0.0 else "T") + ("I" if c.x < 0.0 else "D")
		for k in 3:
			_copiar_vert(por_rueda[r], llantas, 3 * t + k)
	var centros := {}
	var radio := 0.0
	for r in RUEDAS:
		if _tris(por_rueda[r]) == 0:
			push_error("hornear_carros_reales: %s sin %s" % [m.tipo, r])
			return false
		var cr := _caja(por_rueda[r], Transform3D.IDENTITY)
		centros[r] = cr.get_center()
		radio += maxf(cr.size.y, cr.size.z) * 0.5
		por_rueda[r] = _transformar(por_rueda[r], Transform3D(Basis.IDENTITY, -cr.get_center()))

	# rótulos: calcas pegadas a la carrocería y piezas extra
	var extra := _sopa()
	for calca in m.calcas:
		_calca(extra, cuerpo, calca)
	var piezas := _sopa()
	for pieza in m.cajas:
		_pieza(piezas, pieza)
	# la versión lejana sale de la carrocería sin letrero ni torreta (si no,
	# sus rebanadas los vuelven un pico); las piezas se le pegan después
	var solo_cuerpo := _copia(cuerpo)
	_unir(cuerpo, extra)
	_unir(cuerpo, piezas)

	# atlas
	var atlas := _atlas(m)
	if atlas.is_empty():
		return false
	var rects: Array = atlas["rects"]
	for s in [cuerpo] + por_rueda.values():
		_a_atlas(s, rects, atlas["blanco"], float(cfg.tam_atlas))
	var ruta_png := cfg.dir_texturas.path_join(m.tipo + "_atlas.png")
	(atlas["imagen"] as Image).save_png(ProjectSettings.globalize_path(ruta_png))
	_escribir_import(ruta_png)
	var ruta_mat := cfg.dir_texturas.path_join(m.tipo + "_material.tres")
	_escribir_material(ruta_mat, ruta_png, m)
	var mat := ShaderMaterial.new()
	mat.resource_name = "Pintura"
	mat.take_over_path(ruta_mat)

	# medio: carrocería reducida + llantas fijas de pocos lados; lejos: rebanadas
	var medio := _reducir(cuerpo, cfg.tris_medio_max - 4 * 10 * cfg.lados_llanta_medio)
	var lejos := _rebanadas(solo_cuerpo, m)
	_unir(lejos, piezas)
	for r in RUEDAS:
		_unir(medio, _llanta_simple(por_rueda[r], cfg.lados_llanta_medio, true), Transform3D(Basis.IDENTITY, centros[r]))
		_unir(lejos, _llanta_simple(por_rueda[r], cfg.lados_llanta_lejos, false), Transform3D(Basis.IDENTITY, centros[r]))
	_a_atlas(lejos, rects, atlas["blanco"], float(cfg.tam_atlas))
	_a_atlas(medio, rects, atlas["blanco"], float(cfg.tam_atlas), true)
	# la sombra la proyecta la versión media (la lejana es más gorda que la
	# carrocería y se le veía la sombra encima)

	# escena
	var raiz := Node3D.new()
	raiz.name = m.tipo
	raiz.set_meta("radio_rueda", snappedf(radio / 4.0, 0.001))
	raiz.set_meta("masa_kg", m.masa_kg)
	raiz.set_meta("tipo", m.tipo)
	raiz.set_meta("modelo_original", m.nombre_original)
	raiz.set_meta("autor", m.autor)
	raiz.set_meta("url", m.url)
	raiz.set_meta("licencia", m.licencia)
	var sin_sombra := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var n_cuerpo := _instancia(raiz, "Carroceria", _a_malla(cuerpo, mat), sin_sombra)
	n_cuerpo.visibility_parent = NodePath("../Medio")
	var tris_ruedas := 0
	for r in RUEDAS:
		var nr := _instancia(raiz, r, _a_malla(por_rueda[r], mat), sin_sombra)
		nr.position = centros[r]
		nr.visibility_parent = NodePath("../Medio")
		tris_ruedas += _tris(por_rueda[r])
	var malla_medio := _a_malla(medio, mat)
	var n_medio := _instancia(raiz, "Medio", malla_medio, sin_sombra)
	n_medio.visibility_range_begin = cfg.distancia_medio
	n_medio.visibility_range_begin_margin = cfg.margen
	n_medio.visibility_parent = NodePath("../Lejos")
	var malla_lejos := _a_malla(lejos, mat)
	var n_lejos := _instancia(raiz, "Lejos", malla_lejos, sin_sombra)
	n_lejos.visibility_range_begin = cfg.distancia_lejos
	n_lejos.visibility_range_begin_margin = cfg.margen
	n_lejos.visibility_range_end = cfg.distancia_fin
	n_lejos.visibility_range_end_margin = cfg.margen
	var n_sombra := _instancia(raiz, "Sombra", malla_medio, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	n_sombra.visibility_range_end = cfg.distancia_fin
	n_sombra.visibility_range_end_margin = cfg.margen
	var asiento := Marker3D.new()
	asiento.name = "Asiento"
	asiento.position = _asiento(cuerpo, caja)
	raiz.add_child(asiento)
	asiento.owner = raiz

	var empacada := PackedScene.new()
	err = empacada.pack(raiz)
	var ruta := cfg.dir_destino.path_join(m.tipo + ".tscn")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cfg.dir_destino))
	if err == OK:
		err = ResourceSaver.save(empacada, ruta)
	var total := _tris(cuerpo) + tris_ruedas
	print("%-9s %5.2f×%4.2f×%4.2f m, radio llanta %.3f: cerca %d tri (carrocería %d + llantas %d), medio %d, lejos %d; atlas %d texturas  [%s]%s" % [
		m.tipo, caja.size.z, caja.size.x, caja.size.y, radio / 4.0, total, _tris(cuerpo), tris_ruedas,
		_tris(medio), _tris(lejos), _imagenes.size(), error_string(err),
		"  AVISO: pasa de %d" % cfg.tris_cerca_max if total > cfg.tris_cerca_max else ""])
	raiz.free()
	return err == OK


func _instancia(raiz: Node3D, nombre: String, malla: Mesh, sombra: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nombre
	mi.mesh = malla
	mi.cast_shadow = sombra as GeometryInstance3D.ShadowCastingSetting
	raiz.add_child(mi)
	mi.owner = raiz
	return mi


# ---------------------------------------------------------------- leer el GLB

func _mallas(n: Node) -> Array[MeshInstance3D]:
	var lista: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		lista.append(n)
	for h in n.get_children():
		lista.append_array(_mallas(h))
	return lista


func _nombre_completo(n: Node, raiz: Node) -> String:
	var s := ""
	while n != null and n != raiz:
		s = str(n.name) + "/" + s
		n = n.get_parent()
	return s


func _relativo(n: Node3D, hasta: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != hasta:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t


func _agregar_malla(s: Dictionary, mi: MeshInstance3D, xf: Transform3D, m: ConfigCarroReal) -> void:
	var nb := xf.basis.inverse().transposed()
	var espejo := xf.basis.determinant() < 0.0
	for k in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_primitive_type(k) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr := mi.mesh.surface_get_arrays(k)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if v.is_empty():
			continue
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var mat := mi.get_active_material(k) as BaseMaterial3D
		var nombre_mat := mat.resource_name if mat else ""
		var tex_fuente: Texture2D = mat.albedo_texture if mat else null
		var rol: String = m.materiales.get(nombre_mat, "textura" if tex_fuente != null else "color")
		if rol == "omitir":
			continue
		var color := Color.WHITE
		var rug := cfg.rugosidad_otro
		var modo := 1.0
		var tex := -1
		var rol_n := ROL_OTRO
		var placa := false
		match rol:
			"pintura":
				color.a = 1.0
				rug = cfg.rugosidad_pintura
				rol_n = ROL_PINTURA
			"vidrio":
				color = cfg.color_vidrio
				rug = cfg.rugosidad_vidrio
				rol_n = ROL_VIDRIO
			"cromo":
				color = cfg.color_cromo
				rug = cfg.rugosidad_cromo
			"oscuro":
				color = cfg.color_oscuro
			"color":
				color = mat.albedo_color if mat else Color.GRAY
			"textura":
				color = mat.albedo_color if mat else Color.WHITE
				if tex_fuente != null:
					tex = _clave_textura(tex_fuente)
			"placa":
				tex = _clave_textura(cfg.placa)
				placa = true
		color.a = 1.0 if rol == "pintura" else 0.0
		# placa: sus UV se estiran a toda la imagen de la placa genérica
		var uv_min := Vector2(INF, INF)
		var uv_max := -uv_min
		if placa and not uvs.is_empty():
			for p in uvs:
				uv_min = uv_min.min(p)
				uv_max = uv_max.max(p)
		for t in range(0, idx.size() - 2, 3):
			var tri := [idx[t], idx[t + 1], idx[t + 2]] if not espejo else [idx[t], idx[t + 2], idx[t + 1]]
			var uv_t: Array[Vector2] = [Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1)]
			var tex_t := tex
			var col_t := color
			if tex >= 0 and not uvs.is_empty():
				for o in 3:
					uv_t[o] = uvs[tri[o]]
				if placa:
					for o in 3:
						uv_t[o] = ((uv_t[o] - uv_min) / (uv_max - uv_min).max(Vector2(1e-5, 1e-5))).clamp(Vector2.ZERO, Vector2.ONE)
				else:
					# la textura se repite: se recorre a [0, 1]; si el triángulo
					# no cabe en una sola copia, va con el color promedio
					var lo := uv_t[0].min(uv_t[1]).min(uv_t[2])
					var corr := Vector2(floorf(lo.x), floorf(lo.y))
					var hi := Vector2.ZERO
					for o in 3:
						uv_t[o] -= corr
						hi = hi.max(uv_t[o])
					if hi.x > 1.001 or hi.y > 1.001:
						tex_t = -1
						var prom: Color = _promedio[tex]
						col_t = Color(color.r * prom.r, color.g * prom.g, color.b * prom.b, color.a)
			elif tex >= 0:
				tex_t = -1
			for o in 3:
				var i: int = tri[o]
				var n: Vector3 = (nb * nrm[i]).normalized() if not nrm.is_empty() else Vector3.UP
				_vert(s, xf * v[i], n, col_t, uv_t[o], Vector2(rug, modo), tex_t, rol_n)


func _clave_textura(fuente) -> int:
	if _por_textura.has(fuente):
		return _por_textura[fuente]
	var img: Image
	if fuente is Texture2D:
		img = (fuente as Texture2D).get_image()
	else:
		img = Image.load_from_file(ProjectSettings.globalize_path(str(fuente)))
	if img == null:
		push_error("hornear_carros_reales: no se pudo leer la imagen %s" % fuente)
		img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.MAGENTA)
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var chica := img.duplicate() as Image
	chica.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var i := _imagenes.size()
	_imagenes.append(img)
	_promedio[i] = chica.get_pixel(0, 0)
	_por_textura[fuente] = i
	return i


# ---------------------------------------------------------------- geometría

func _caja(s: Dictionary, xf: Transform3D) -> AABB:
	var pos: PackedVector3Array = s["pos"]
	var c := AABB(xf * pos[0], Vector3.ZERO)
	for p in pos:
		c = c.expand(xf * p)
	return c


func _transformar(s: Dictionary, xf: Transform3D) -> Dictionary:
	var d := _sopa()
	for i in s["pos"].size():
		_copiar_vert(d, s, i, xf)
	return d


func _copia(s: Dictionary) -> Dictionary:
	var d := {}
	for k in s:
		d[k] = s[k].duplicate()
	return d


func _unir(a: Dictionary, b: Dictionary, xf := Transform3D.IDENTITY) -> void:
	for i in b["pos"].size():
		_copiar_vert(a, b, i, xf)


## Distancia (por el eje `eje`, desde `desde` hacia el centro) a la que el rayo
## que sale de `origen` toca la carrocería; INF si no la toca.
func _rayo(s: Dictionary, origen: Vector3, dir: Vector3) -> float:
	var mejor := INF
	var pos: PackedVector3Array = s["pos"]
	for t in range(0, pos.size(), 3):
		var hit = Geometry3D.ray_intersects_triangle(origen, dir, pos[t], pos[t + 1], pos[t + 2])
		if hit != null:
			mejor = minf(mejor, origen.distance_to(hit))
	return mejor


## Un cuadro con la imagen de la calca, pegado por fuera de la carrocería.
func _calca(s: Dictionary, cuerpo: Dictionary, c: Dictionary) -> void:
	var lado: String = c.get("lado", "izq")
	var centro: Vector2 = c["centro"]
	var tam: Vector2 = c["tam"]
	var tex := _clave_textura(c["imagen"])
	# ejes: u (horizontal de la imagen), v (vertical), n (hacia afuera)
	var u: Vector3
	var v := Vector3.UP
	var n: Vector3
	var punto := func(a: float, b: float) -> Vector3: return Vector3.ZERO
	match lado:
		"izq":
			n = Vector3.LEFT
			u = Vector3.BACK
			punto = func(a: float, b: float) -> Vector3: return Vector3(0, b, a)
		"der":
			n = Vector3.RIGHT
			u = Vector3.FORWARD
			punto = func(a: float, b: float) -> Vector3: return Vector3(0, b, a)
		"atras":
			n = Vector3.BACK
			u = Vector3.RIGHT
			punto = func(a: float, b: float) -> Vector3: return Vector3(a, b, 0)
		"frente":
			n = Vector3.FORWARD
			u = Vector3.LEFT
			punto = func(a: float, b: float) -> Vector3: return Vector3(a, b, 0)
		"techo":
			n = Vector3.UP
			u = Vector3.RIGHT
			v = Vector3.FORWARD
			punto = func(a: float, b: float) -> Vector3: return Vector3(a, 0, b)
	# qué tan afuera está la carrocería en las esquinas y el centro de la calca
	var afuera := -INF
	for du in [-0.5, 0.0, 0.5]:
		for dv in [-0.5, 0.0, 0.5]:
			var p: Vector3 = punto.call(centro.x, centro.y) + u * du * tam.x + v * dv * tam.y
			var origen := p * (Vector3.ONE - n.abs()) + n * 20.0
			var d := _rayo(cuerpo, origen, -n)
			if d < INF:
				afuera = maxf(afuera, 20.0 - d)
	if afuera == -INF:
		push_warning("hornear_carros_reales: la calca %s no toca la carrocería" % c["imagen"])
		return
	var base: Vector3 = punto.call(centro.x, centro.y) * (Vector3.ONE - n.abs()) + n * (afuera + float(c.get("despegue", 0.006)))
	var col := Color(1, 1, 1, 1)  # sobre la pintura (y la franja)
	if c.has("color"):
		col = c["color"]
		col.a = 0.0
	var esq := [base - u * tam.x * 0.5 - v * tam.y * 0.5, base + u * tam.x * 0.5 - v * tam.y * 0.5,
		base + u * tam.x * 0.5 + v * tam.y * 0.5, base - u * tam.x * 0.5 + v * tam.y * 0.5]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	_cuadro(s, esq, uvs, n, col, Vector2(cfg.rugosidad_pintura, 0.0), tex)


## Triángulos de un cuadro (a, b, c, d en orden antihorario visto desde afuera = n).
func _cuadro(s: Dictionary, esq: Array, uvs: Array, n: Vector3, col: Color, uv2: Vector2, tex: int) -> void:
	# Godot: cara frontal = horaria vista desde la cámara
	var orden := [0, 2, 1, 0, 3, 2]
	if ((esq[1] - esq[0]) as Vector3).cross(esq[2] - esq[0]).dot(n) < 0.0:
		orden = [0, 1, 2, 0, 2, 3]
	for o in orden:
		_vert(s, esq[o], n, col, uvs[o], uv2, tex, ROL_OTRO)


## Caja extra (letrero de taxi, torreta). La imagen va en las caras ±Z.
func _pieza(s: Dictionary, p: Dictionary) -> void:
	var c: Vector3 = p["centro"]
	var h: Vector3 = (p["tam"] as Vector3) * 0.5
	var col: Color = p.get("color", Color.WHITE)
	col.a = 0.0
	var tex := _clave_textura(p["imagen"]) if p.has("imagen") else -1
	var rug := float(p.get("rugosidad", 0.4))
	# [normal, derecha, arriba] de cada cara vista desde afuera
	var caras := [
		[Vector3.FORWARD, Vector3.LEFT, Vector3.UP], [Vector3.BACK, Vector3.RIGHT, Vector3.UP],
		[Vector3.LEFT, Vector3.BACK, Vector3.UP], [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK]]
	for cara in caras:
		var n: Vector3 = cara[0]
		var u: Vector3 = cara[1]
		var v: Vector3 = cara[2]
		var hu: float = absf(u.dot(h))
		var hv: float = absf(v.dot(h))
		var centro_cara := c + n * absf(n.dot(h))
		var esq := [centro_cara - u * hu - v * hv, centro_cara + u * hu - v * hv,
			centro_cara + u * hu + v * hv, centro_cara - u * hu + v * hv]
		var con_imagen := tex >= 0 and absf(n.z) > 0.5
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)] if con_imagen else [Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1), Vector2(-1, -1)]
		_cuadro(s, esq, uvs, n, col, Vector2(rug, 1.0), tex if con_imagen else -1)


func _asiento(cuerpo: Dictionary, caja: AABB) -> Vector3:
	# detrás del parabrisas: el vidrio más adelantado + 1.1 m
	var z_vidrio := INF
	for i in cuerpo["pos"].size():
		if cuerpo["rol"][i] == ROL_VIDRIO:
			z_vidrio = minf(z_vidrio, (cuerpo["pos"][i] as Vector3).z)
	if z_vidrio == INF:
		z_vidrio = caja.position.z + caja.size.z * 0.3
	return Vector3(-caja.size.x * 0.2, caja.size.y * 0.55, z_vidrio + 1.1).snapped(Vector3.ONE * 0.001)


# ---------------------------------------------------------------- atlas

func _atlas(m: ConfigCarroReal) -> Dictionary:
	var lado := cfg.tam_atlas
	var b := cfg.borde_px
	var maximo := cfg.tam_textura
	for intento in 6:
		var tams: Array[Vector2i] = []
		for img in _imagenes:
			var w := img.get_width()
			var h := img.get_height()
			var f := minf(1.0, float(maximo) / maxf(w, h))
			tams.append(Vector2i(maxi(4, roundi(w * f)), maxi(4, roundi(h * f))))
		tams.append(Vector2i(8, 8))  # blanco
		var orden := range(tams.size())
		orden.sort_custom(func(a, c): return tams[a].y > tams[c].y)
		var rects := []
		rects.resize(tams.size())
		var x := 0
		var y := 0
		var alto_fila := 0
		var cabe := true
		for i: int in orden:
			var t := tams[i] + Vector2i(2 * b, 2 * b)
			if x + t.x > lado:
				x = 0
				y += alto_fila
				alto_fila = 0
			if y + t.y > lado or t.x > lado:
				cabe = false
				break
			rects[i] = Rect2i(x + b, y + b, tams[i].x, tams[i].y)
			x += t.x
			alto_fila = maxi(alto_fila, t.y)
		if not cabe:
			maximo /= 2
			continue
		var atlas := Image.create(lado, lado, false, Image.FORMAT_RGBA8)
		atlas.fill(Color(0.5, 0.5, 0.5, 1.0))
		for i in tams.size():
			var r: Rect2i = rects[i]
			var img: Image
			if i == _imagenes.size():
				img = Image.create(8, 8, false, Image.FORMAT_RGBA8)
				img.fill(Color.WHITE)
			else:
				img = _imagenes[i].duplicate()
				img.resize(r.size.x, r.size.y, Image.INTERPOLATE_LANCZOS)
			# borde: se estira la orilla para que los mipmaps no mezclen vecinos
			var con_borde := Image.create(r.size.x + 2 * b, r.size.y + 2 * b, false, Image.FORMAT_RGBA8)
			for yy in con_borde.get_height():
				for xx in con_borde.get_width():
					con_borde.set_pixel(xx, yy, img.get_pixel(clampi(xx - b, 0, r.size.x - 1), clampi(yy - b, 0, r.size.y - 1)))
			atlas.blit_rect(con_borde, Rect2i(Vector2i.ZERO, con_borde.get_size()), r.position - Vector2i(b, b))
		return {"imagen": atlas, "rects": rects, "blanco": rects[_imagenes.size()]}
	push_error("hornear_carros_reales: %s: las texturas no caben en el atlas" % m.tipo)
	return {}


## Pasa las UV de cada textura a su lugar en el atlas. `solo_sin_textura`: solo
## las piezas sin textura (las demás ya están en el atlas).
func _a_atlas(s: Dictionary, rects: Array, blanco: Rect2i, lado: float, solo_sin_textura := false) -> void:
	var centro_blanco := (Vector2(blanco.position) + Vector2(blanco.size) * 0.5) / lado
	for i in s["pos"].size():
		var t: int = s["tex"][i]
		if solo_sin_textura and t >= 0:
			continue
		if t < 0:
			s["uv"][i] = centro_blanco
		else:
			var r: Rect2i = rects[t]
			var uv: Vector2 = (s["uv"][i] as Vector2).clamp(Vector2.ZERO, Vector2.ONE)
			s["uv"][i] = (Vector2(r.position) + uv * Vector2(r.size)) / lado


func _escribir_import(ruta_png: String) -> void:
	# Se conserva el uid de la importación anterior (si no, cada horneado lo cambia).
	var uid := ""
	if FileAccess.file_exists(ruta_png + ".import"):
		for linea in FileAccess.get_file_as_string(ruta_png + ".import").split("\n"):
			if linea.begins_with("uid="):
				uid = linea + "\n"
				break
	var f := FileAccess.open(ruta_png + ".import", FileAccess.WRITE)
	f.store_string("""[remap]

importer="texture"
type="CompressedTexture2D"
""" + uid + """
[deps]

source_file="%s"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
""" % ruta_png)


func _escribir_material(ruta: String, ruta_png: String, m: ConfigCarroReal) -> void:
	var p := m.pintura
	var fc := m.franja_color
	var f := FileAccess.open(ruta, FileAccess.WRITE)
	f.store_string("""[gd_resource type="ShaderMaterial" load_steps=3 format=3]

[ext_resource type="Shader" path="%s" id="1"]
[ext_resource type="Texture2D" path="%s" id="2"]

[resource]
resource_name = "Pintura"
render_priority = 0
shader = ExtResource("1")
shader_parameter/pintura = Color(%f, %f, %f, 1)
shader_parameter/atlas = ExtResource("2")
shader_parameter/franja_color = Color(%f, %f, %f, 1)
shader_parameter/franja_y = Vector2(%f, %f)
""" % [cfg.shader.resource_path, ruta_png, p.r, p.g, p.b, fc.r, fc.g, fc.b, m.franja_y.x, m.franja_y.y])


# ---------------------------------------------------------------- LOD

func _arreglos(s: Dictionary) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in s["pos"].size():
		st.set_color(s["col"][i])
		st.set_normal(s["nor"][i])
		st.set_uv(s["uv"][i])
		st.set_uv2(s["uv2"][i])
		st.add_vertex(s["pos"][i])
	st.index()
	return st.commit_to_arrays()


func _a_malla(s: Dictionary, mat: Material) -> ArrayMesh:
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arreglos(s))
	malla.surface_set_material(0, mat)
	return malla


## La misma sopa reducida a ≤ objetivo triángulos (meshoptimizer vía
## SurfaceTool.generate_lod: quita vértices, no los mueve). Antes se sueldan
## los vértices de la misma posición y color (sin importar normal ni UV), si no
## cada costura de UV o de normal es una orilla que meshoptimizer no toca; las
## normales se recalculan suaves. Si no llega, quita las piezas más chicas.
func _reducir(s: Dictionary, objetivo: int, soldar_con_uv := false) -> Dictionary:
	var actual := s
	var area := 0.0
	for intento in 8:
		var pos := PackedVector3Array()
		var nor := PackedVector3Array()
		var col := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var idx := PackedInt32Array()
		var claves := {}
		var p_in: PackedVector3Array = actual["pos"]
		for i in p_in.size():
			var p := p_in[i]
			var c: Color = actual["col"][i]
			var k := [Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0)), c.to_rgba32(), actual["uv2"][i],
				actual["uv"][i] if soldar_con_uv else Vector2.ZERO]
			var n: int = claves.get(k, -1)
			if n < 0:
				n = pos.size()
				claves[k] = n
				pos.append(p)
				nor.append(actual["nor"][i])
				col.append(c)
				uv.append(actual["uv"][i])
				uv2.append(actual["uv2"][i])
			idx.append(n)
		if idx.size() / 3 > objetivo:
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = pos
			arr[Mesh.ARRAY_NORMAL] = nor
			arr[Mesh.ARRAY_COLOR] = col
			arr[Mesh.ARRAY_TEX_UV] = uv
			arr[Mesh.ARRAY_TEX_UV2] = uv2
			arr[Mesh.ARRAY_INDEX] = idx
			var st := SurfaceTool.new()
			st.create_from_arrays(arr)
			var reducido := st.generate_lod(cfg.error_medio, objetivo * 3)
			if not reducido.is_empty():
				idx = reducido
		if idx.size() / 3 <= objetivo or intento == 7:
			# normales suaves por vértice soldado (promedio de sus caras)
			var suave := PackedVector3Array()
			suave.resize(pos.size())
			for t in range(0, idx.size(), 3):
				var cara := (pos[idx[t + 2]] - pos[idx[t]]).cross(pos[idx[t + 1]] - pos[idx[t]])
				for j in 3:
					suave[idx[t + j]] += cara
			var d := _sopa()
			for i in idx:
				var n := suave[i].normalized() if suave[i].length() > 1e-9 else nor[i]
				_vert(d, pos[i], n, col[i], uv[i], uv2[i], 0, ROL_OTRO)
			return d
		area = 0.01 if area == 0.0 else area * 2.0
		actual = _piezas_grandes(s, area)
	return s


## Solo las piezas (triángulos conectados por posición) cuya caja tiene una cara
## de más de `area` m².
func _piezas_grandes(s: Dictionary, area: float) -> Dictionary:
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
	var d := _sopa()
	for t in range(0, pos.size(), 3):
		var tam: Vector3 = (cajas[_raiz(padre, claves[t])] as AABB).size
		var lados := [tam.x, tam.y, tam.z]
		lados.sort()
		if lados[1] * lados[2] < area:
			continue
		for j in 3:
			_copiar_vert(d, s, t + j)
	return d


func _raiz(padre: Dictionary, k: Vector3i) -> Vector3i:
	while padre[k] != k:
		padre[k] = padre[padre[k]]
		k = padre[k]
	return k


## Versión lejana: la carrocería como un tubo de rebanadas a lo largo (Z). En
## cada rebanada: bajo, cintura (donde empiezan los vidrios), orilla del techo
## y techo; lados de abajo con pintura, de arriba con vidrio si hay cabina.
func _rebanadas(cuerpo: Dictionary, m: ConfigCarroReal) -> Dictionary:
	var pos: PackedVector3Array = cuerpo["pos"]
	var caja := _caja(cuerpo, Transform3D.IDENTITY)
	var n := cfg.rebanadas_lejos
	var secciones := []
	for k in n:
		var z := lerpf(caja.position.z + cfg.orilla_lejos, caja.end.z - cfg.orilla_lejos, float(k) / (n - 1))
		var puntos: Array[Vector3] = []
		var vidrio: Array[Vector3] = []
		for t in range(0, pos.size(), 3):
			for j in 3:
				var a := pos[t + j]
				var b := pos[t + (j + 1) % 3]
				if (a.z - z) * (b.z - z) <= 0.0 and absf(a.z - b.z) > 1e-6:
					var p := a.lerp(b, (z - a.z) / (b.z - a.z))
					puntos.append(p)
					# vidrios de la cabina (no los de los faros)
					if cuerpo["rol"][t] == ROL_VIDRIO and p.y > caja.position.y + caja.size.y * 0.55:
						vidrio.append(p)
		if puntos.is_empty():
			continue
		var y_bajo := INF
		var y_alto := -INF
		for p in puntos:
			y_bajo = minf(y_bajo, p.y)
			y_alto = maxf(y_alto, p.y)
		var cintura := y_alto
		var vidrio_centro := false
		for p in vidrio:
			cintura = minf(cintura, p.y)
			if absf(p.x) < caja.size.x * 0.15:
				vidrio_centro = true
		var cabina := not vidrio.is_empty() and y_alto - cintura > 0.15
		if not cabina:
			cintura = y_alto - 0.06
		var x_bajo := 0.0
		var x_alto := 0.0
		var medio_alto := (cintura + y_alto) * 0.5
		for p in puntos:
			if p.y <= cintura + 0.02:
				x_bajo = maxf(x_bajo, absf(p.x))
			if p.y >= medio_alto:
				x_alto = maxf(x_alto, absf(p.x))
		if x_alto == 0.0:
			x_alto = x_bajo * 0.9
		secciones.append({"z": z, "bajo": maxf(y_bajo, 0.15), "cintura": cintura, "alto": y_alto,
			"xb": x_bajo, "xa": x_alto, "cabina": cabina, "vc": vidrio_centro})
	# un poste entre dos ventanas (sin vidrio en su rebanada) va como ventana
	for k in range(1, secciones.size() - 1):
		var sec: Dictionary = secciones[k]
		var antes: Dictionary = secciones[k - 1]
		var despues: Dictionary = secciones[k + 1]
		if not sec["cabina"] and antes["cabina"] and despues["cabina"]:
			sec["cabina"] = true
			sec["cintura"] = (float(antes["cintura"]) + float(despues["cintura"])) * 0.5
			sec["xa"] = (float(antes["xa"]) + float(despues["xa"])) * 0.5
	var s := _sopa()
	if secciones.size() < 2:
		push_error("hornear_carros_reales: %s: no salieron rebanadas para la versión lejana" % m.tipo)
		return s
	var pintura := Color(1, 1, 1, 1)
	var vidrio_c := cfg.color_vidrio
	vidrio_c.a = 0.0
	var oscuro := cfg.color_oscuro
	oscuro.a = 0.0
	var r_p := Vector2(cfg.rugosidad_pintura, 1.0)
	var r_v := Vector2(cfg.rugosidad_vidrio, 1.0)
	var blanco := Vector2(-1, -1)
	for k in secciones.size() - 1:
		var a: Dictionary = secciones[k]
		var b: Dictionary = secciones[k + 1]
		for signo in [-1.0, 1.0]:
			var pa := _perfil(a, signo)
			var pb := _perfil(b, signo)
			var vidrio_lado: bool = a["cabina"] and b["cabina"]
			_cuadro_ab(s, pa[0], pa[1], pb[1], pb[0], pintura, r_p, signo)
			_cuadro_ab(s, pa[1], pa[2], pb[2], pb[1], vidrio_c if vidrio_lado else pintura, r_v if vidrio_lado else r_p, signo)
			var techo_vidrio: bool = a["vc"] and b["vc"]
			_cuadro_ab(s, pa[2], pa[3], pb[3], pb[2], vidrio_c if techo_vidrio else pintura, r_v if techo_vidrio else r_p, signo)
		# panza
		var izq_a := _perfil(a, -1.0)
		var der_a := _perfil(a, 1.0)
		var izq_b := _perfil(b, -1.0)
		var der_b := _perfil(b, 1.0)
		_cuadro_ab(s, izq_a[0], der_a[0], der_b[0], izq_b[0], oscuro, r_p, 1.0, Vector3.DOWN)
	# tapas de enfrente y de atrás
	for k in [0, secciones.size() - 1]:
		var sec: Dictionary = secciones[k]
		var n_tapa := Vector3.FORWARD if k == 0 else Vector3.BACK
		var izq := _perfil(sec, -1.0)
		var der := _perfil(sec, 1.0)
		for j in 3:
			_cuadro_ab(s, izq[j], der[j], der[j + 1], izq[j + 1], pintura, r_p, 1.0, n_tapa)
	for i in s["pos"].size():
		s["uv"][i] = blanco
		s["tex"][i] = -1
	return s


func _perfil(sec: Dictionary, signo: float) -> Array[Vector3]:
	var z: float = sec["z"]
	return [Vector3(signo * sec["xb"] * 0.96, sec["bajo"], z), Vector3(signo * sec["xb"], sec["cintura"], z),
		Vector3(signo * sec["xa"], sec["alto"] - 0.04, z), Vector3(0.0, sec["alto"], z)]


## Cuadro a-b-c-d con la normal hacia afuera (lado `signo` en X, o `n` dada).
func _cuadro_ab(s: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv2: Vector2, signo: float, n := Vector3.ZERO) -> void:
	var cara := (b - a).cross(d - a)
	if cara.length() < 1e-8:
		cara = (c - b).cross(d - b)
	var normal := n
	if normal == Vector3.ZERO:
		# hacia afuera: lejos del eje del carro
		var centro := (a + b + c + d) / 4.0
		normal = cara.normalized()
		if normal.dot(Vector3(centro.x, centro.y - 0.7, 0.0)) < 0.0:
			normal = -normal
	_cuadro(s, [a, b, c, d], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], normal, col, uv2, -1)


## Cilindro de pocos lados del tamaño de la llanta (eje X) de hule; con `rin`,
## las tapas llevan un disco de color de rin (versión media).
func _llanta_simple(s: Dictionary, lados: int, rin: bool) -> Dictionary:
	var caja := _caja(s, Transform3D.IDENTITY)
	var radio := maxf(caja.size.y, caja.size.z) * 0.5
	var c := caja.get_center()
	var w := caja.size.x * 0.5
	var hule := Color(0.05, 0.05, 0.05, 0.0)
	var color_rin := Color(0.55, 0.56, 0.57, 0.0) if rin else hule
	var r_rin := radio * 0.62
	var d := _sopa()
	var uv := Vector2(-1, -1)
	var uv2 := Vector2(0.8, 1.0)
	for k in lados:
		var a0 := TAU * k / lados
		var a1 := TAU * (k + 1) / lados
		var e0 := Vector3(0, cos(a0), sin(a0))
		var e1 := Vector3(0, cos(a1), sin(a1))
		var n_lado := (e0 + e1).normalized()
		_cuadro(d, [c + Vector3(-w, 0, 0) + e0 * radio, c + Vector3(w, 0, 0) + e0 * radio,
			c + Vector3(w, 0, 0) + e1 * radio, c + Vector3(-w, 0, 0) + e1 * radio], [uv, uv, uv, uv], n_lado, hule, uv2, -1)
		for x in [-w, w]:
			var n := Vector3(signf(x), 0, 0)
			var o := c + Vector3(x, 0, 0)
			_cuadro(d, [o + e0 * r_rin, o + e0 * radio, o + e1 * radio, o + e1 * r_rin], [uv, uv, uv, uv], n, hule, uv2, -1)
			_cuadro(d, [o, o + e0 * r_rin, o + e1 * r_rin, o], [uv, uv, uv, uv], n, color_rin, uv2, -1)
	return d
