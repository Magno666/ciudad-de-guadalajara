extends SceneTree
## Silueta lejana de TODA la ciudad (estilo LOD lejano): lee mapa/intermedio/c_I_J.json
## y genera mallas muy simplificadas agrupadas en bloques grandes, en
## mapa/silueta/b_X_Z.res (detalle, bloques de 1 km), s_X_Z.res (lejano, más simple,
## superbloques de 4 km = 16× menos draw calls) + indice.json. Las carga scripts/vista/silueta.gd.
## Uso (después de importar_osm.py; no necesita pantalla):
##   godot --headless --path . --script res://scripts/herramientas/generar_silueta.gd
##
## Qué lleva cada bloque (una malla, colores planos por vértice, sin textura):
## - Suelo: un cuadro plano por cada cuadro de 250 m.
## - Lo bajo: rejilla de celdas por cuadro (cobertura y altura de los edificios),
##   unida en rectángulos grandes de igual altura («greedy») = pocas cajas.
## - Torres (altura >= alto_torre_m): una caja orientada por edificio.
## - Parques grandes y avenidas principales, planos.
## UV de cada vértice = (i, j) del cuadro de donde sale: el shader de la silueta
## esconde lo que ya está cubierto por cuadros reales cargados.
## Parámetros: recursos/config_silueta.tres. Colores: mapa/config_mapa.json.
##
## RELIEVE (docs/relieve.md): si hay mapa/relieve/, el suelo de cada cuadro es una
## rejilla gruesa con alturas (cada 62.5 m en el detalle, 125 m en el lejano), las
## cajas se asientan en el terreno (las bajas no se juntan entre alturas distintas)
## y se agregan superbloques de puro terreno donde no hay ciudad (cerros, La
## Primavera, la Barranca), hasta `terreno_radio_km` de la Catedral.

const CONFIG := "res://recursos/config_silueta.tres"
const SIN_CUADRO := Vector2(-100000.0, -100000.0)  # UV que nunca se esconde

var cs: ConfigSilueta
var cfg: Dictionary
var tam: float
var paleta: Array = []
var azoteas: Array = []
var col_suelo: Color
var col_parque: Color
var col_avenida: Color
var col_monte: Color
var st: SurfaceTool
var _uv := SIN_CUADRO
var _base := Vector2.ZERO   # esquina del bloque (coordenadas reales)
var stats := {"torres": 0, "cajas": 0, "triangulos": 0, "triangulos_lejano": 0, "fallidos": 0}
var _celda_m: float        # lado de celda del nivel que se está generando
var _lejano := false
var _rel := false          # hay capa de relieve
var _reales := {}          # Vector2i -> true: cuadros reales (mapa/cuadros/indice.json), también los de puro terreno
const BANDA_TERRENO := 3.0 # m: las cajas bajas solo se juntan si su terreno cae en la misma banda
const SOBRE_PARQUE := 0.6  # m extra de parques y avenidas sobre el suelo grueso (solo con relieve)
const SOBRE_AVENIDA := 0.8
const FALDA_DETALLE := 6.0  # m de falda bajo la orilla de cada cuadro (detalle / lejano)
const FALDA_LEJANO := 15.0


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	cs = load(CONFIG)
	cfg = _leer_json("res://mapa/config_mapa.json")
	tam = float(cfg["tamano_cuadro_m"])
	_leer_atlas()
	for c in cfg["edificios"]["colores_fachada"]:
		paleta.append(_tono("ventana", _color(c)) * cs.tono_muro)
	for c in cfg["edificios"]["colores_azotea"]:
		azoteas.append(_tono("azotea", _color(c)) * cs.tono_azotea)
	# los planos de la ciudad van en blanco: solo la textura
	col_suelo = _tono("patio", Color.WHITE) * cs.tono_suelo
	col_parque = _tono("pasto", Color.WHITE) * cs.tono_suelo
	col_avenida = _tono("avenida", Color.WHITE) * cs.tono_suelo
	# monte (terreno sin ciudad): el verde del pasto promediado sale casi negro a lo
	# lejos; se aclara hacia el suelo de la ciudad para que se lea como ladera
	col_monte = col_parque.lerp(col_suelo, 0.4).lightened(0.2)
	_rel = Relieve.activo()
	var indice := _leer_json("res://mapa/intermedio/indice.json")
	if indice.is_empty():
		push_error("Silueta: falta mapa/intermedio/indice.json (corre antes importar_osm.py)")
		quit(1)
		return
	var por_cuadro := int(round(cs.bloque_m / tam))
	var por_super := int(round(cs.superbloque_m / tam))
	var bloques := {}   # Vector2i -> Array[Vector2i]
	var supers := {}    # Vector2i -> Array[Vector2i]
	var ind_cuadros := _leer_json("res://mapa/cuadros/indice.json")
	for par in ind_cuadros.get("cuadros", indice["cuadros"]):
		_reales[Vector2i(int(par[0]), int(par[1]))] = true
	var kmin := Vector2i(1 << 30, 1 << 30)
	var kmax := -kmin
	for par in indice["cuadros"]:
		var k := Vector2i(int(par[0]), int(par[1]))
		kmin = kmin.min(k)
		kmax = kmax.max(k)
		var b := Vector2i(floori(float(k.x) / por_cuadro), floori(float(k.y) / por_cuadro))
		if not bloques.has(b):
			bloques[b] = []
		bloques[b].append(k)
		var sb := Vector2i(floori(float(k.x) / por_super), floori(float(k.y) / por_super))
		if not supers.has(sb):
			supers[sb] = []
		supers[sb].append(k)

	for k: Vector2i in _reales:  # la máscara también cubre los cuadros de puro terreno
		kmin = kmin.min(k)
		kmax = kmax.max(k)
	var carpeta: String = cs.carpeta_salida
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(carpeta))
	for viejo in DirAccess.get_files_at(carpeta):
		if (viejo.begins_with("b_") or viejo.begins_with("l_") or viejo.begins_with("s_")) and viejo.ends_with(".res"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(carpeta.path_join(viejo)))

	var lista := []
	_lejano = false
	_celda_m = cs.celda_m
	for b in bloques:
		var cuadros: Array = bloques[b]
		var claves := []
		for k in cuadros:
			claves.append([k.x, k.y])
		var nombre := "b_%d_%d.res" % [b.x, b.y]
		var tris := _guardar(_bloque(b, cuadros, por_cuadro, cs.bloque_m), carpeta, nombre)
		stats["triangulos"] += tris
		lista.append({"b": [b.x, b.y], "cuadros": claves, "archivo": nombre, "triangulos": tris})

	var lista_s := []
	_lejano = true
	_celda_m = cs.celda_lejana_m
	for sb in supers:
		var nombre := "s_%d_%d.res" % [sb.x, sb.y]
		var tris := _guardar(_bloque(sb, supers[sb], por_super, cs.superbloque_m), carpeta, nombre)
		stats["triangulos_lejano"] += tris
		lista_s.append({"s": [sb.x, sb.y], "archivo": nombre, "triangulos": tris})

	# Superbloques de puro terreno (sin ciudad): cerros y barrancas a lo lejos.
	var solo_terreno := 0
	if _rel and cs.terreno_radio_km > 0.0:
		var ind_rel := _leer_json("res://mapa/relieve/indice.json")
		var por_s := {}
		var r2 := pow(cs.terreno_radio_km * 1000.0, 2.0)
		for c in ind_rel.get("cuadros", []):
			var k := Vector2i(int(c[0]), int(c[1]))
			if ((Vector2(k) + Vector2(0.5, 0.5)) * tam).length_squared() > r2:
				continue
			var sb := Vector2i(floori(float(k.x) / por_super), floori(float(k.y) / por_super))
			if supers.has(sb):
				continue
			if not por_s.has(sb):
				por_s[sb] = []
			por_s[sb].append(k)
		for sb in por_s:
			var nombre := "s_%d_%d.res" % [sb.x, sb.y]
			var tris := _guardar(_bloque_terreno(sb, por_s[sb], cs.superbloque_m), carpeta, nombre)
			stats["triangulos_lejano"] += tris
			lista_s.append({"s": [sb.x, sb.y], "archivo": nombre, "triangulos": tris, "solo_terreno": true})
			solo_terreno += 1

	var salida := {"bloque_m": cs.bloque_m, "superbloque_m": cs.superbloque_m, "tamano_cuadro_m": tam,
		"cuadros_min": [kmin.x, kmin.y], "cuadros_max": [kmax.x, kmax.y],
		"triangulos": stats["triangulos"], "triangulos_lejano": stats["triangulos_lejano"], "bloques": lista, "superbloques": lista_s}
	var f := FileAccess.open(carpeta.path_join("indice.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(salida))
	f.close()
	if _rel:
		print("Silueta con relieve: %d superbloques de puro terreno" % solo_terreno)
	print("Silueta: %d bloques, %d superbloques, %d cuadros, %d torres, %d cajas bajas | triángulos: %d detalle, %d lejano | %d cuadros sin leer, %.1f s" % [
		bloques.size(), supers.size(), indice["cuadros"].size(), stats["torres"] / 2, stats["cajas"], stats["triangulos"],
		stats["triangulos_lejano"], stats["fallidos"] / 2, (Time.get_ticks_msec() - t0) / 1000.0])
	quit()


func _guardar(malla: ArrayMesh, carpeta: String, nombre: String) -> int:
	var err := ResourceSaver.save(malla, carpeta.path_join(nombre), ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("Silueta: no se pudo guardar %s (%d)" % [nombre, err])
	var tris := 0
	for i in malla.get_surface_count():
		tris += malla.surface_get_array_index_len(i) / 3
	return tris


## Casillas del atlas (mismo orden que NOMBRES_BASE de generar_cuadros.gd).
const CASILLAS := {"ventana": 0, "azotea": 4, "avenida": 6, "pasto": 8, "patio": 10}
var _promedios := {}   # casilla -> [A, B]: color medio = A + B × tinte (lineal)


func _leer_atlas() -> void:
	var mat := load(cs.material_ciudad) as ShaderMaterial
	var atlas := mat.get_shader_parameter("atlas") as Texture2D
	var casillas: Vector2 = mat.get_shader_parameter("casillas")
	var relleno := float(mat.get_shader_parameter("relleno"))
	var columnas := int(casillas.x)
	var img := Image.load_from_file(ProjectSettings.globalize_path(atlas.resource_path))
	var lado := img.get_width() / columnas
	if img.get_height() / int(casillas.y) != lado:
		push_warning("Silueta: el atlas %dx%d no cuadra con casillas %s" % [img.get_width(), img.get_height(), casillas])
	var borde := int(lado * relleno)
	for nombre in CASILLAS:
		var i: int = CASILLAS[nombre]
		var x0 := (i % columnas) * lado + borde
		var y0 := (i / columnas) * lado + borde
		var a := Vector3.ZERO
		var b := Vector3.ZERO
		var n := 0
		for y in range(y0, y0 + lado - 2 * borde, 2):
			for x in range(x0, x0 + lado - 2 * borde, 2):
				var t := img.get_pixel(x, y)
				var lin := t.srgb_to_linear()
				var rgb := Vector3(lin.r, lin.g, lin.b)
				a += rgb * (1.0 - t.a)
				b += rgb * t.a
				n += 1
		_promedios[nombre] = [a / n, b / n]


## Color medio (lineal, como lo usa el shader) de una casilla teñida con `tinte`.
func _tono(casilla: String, tinte: Color) -> Color:
	var ab: Array = _promedios[casilla]
	var v: Vector3 = ab[0] + ab[1] * Vector3(tinte.r, tinte.g, tinte.b)
	return Color(v.x, v.y, v.z)


## El mapa se puede estar regenerando: si un archivo falta o viene a medias, reintenta.
func _leer_json(ruta: String) -> Dictionary:
	for intento in 4:
		if FileAccess.file_exists(ruta):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
			if d is Dictionary:
				return d
		OS.delay_msec(400)
	return {}


func _color(lista: Array) -> Color:
	return Color(float(lista[0]), float(lista[1]), float(lista[2]))


## Malla de un bloque de `lado_m` (por_cuadro × por_cuadro cuadros).
func _bloque(b: Vector2i, cuadros: Array, por_cuadro: int, lado_m: float) -> ArrayMesh:
	_base = Vector2(b) * lado_m
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var existe := {}
	for k in cuadros:
		existe[k] = true
	# Suelo: un plano por cuadro (también donde no hay cuadro, para no ver hoyos).
	for ci in por_cuadro:
		for cj in por_cuadro:
			var k := b * por_cuadro + Vector2i(ci, cj)
			# En el lejano, también los que no existen llevan su (i, j): ahí lo
			# esconde el bloque de detalle que se dibuja encima (máscara, canal G).
			_uv = Vector2(k) if existe.has(k) or _reales.has(k) or _lejano else SIN_CUADRO
			var o := Vector2(k) * tam
			if _rel:  # donde no hay ciudad (barranca, cerro) va de pasto
				_suelo_relieve(o, 2 if _lejano else 4, col_suelo if existe.has(k) else col_monte)
			else:
				_plano([o, o + Vector2(tam, 0), o + Vector2(tam, tam), o + Vector2(0, tam)], cs.y_suelo, col_suelo)
	for k in cuadros:
		var d := _leer_json("res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y])
		if d.is_empty():
			stats["fallidos"] += 1
			continue
		_uv = Vector2(k)
		_cuadro(k, d)
	st.index()
	return st.commit()


func _cuadro(k: Vector2i, d: Dictionary) -> void:
	var origen := Vector2(k) * tam
	if cs.parques and not _lejano:
		for a in d.get("areas", []):
			if a["t"] != "parque":
				continue
			var pol := _pol(a["p"])
			if absf(_area(pol)) >= cs.parque_area_min_m2:
				_poligono(pol, cs.y_parque + (SOBRE_PARQUE if _rel else 0.0), col_parque)
	if cs.avenidas and not _lejano:
		for c in d.get("calles", []):
			if not cs.tipos_avenida.has(c["t"]):
				continue
			var s: Array = c["s"]
			var ancho := float(c["w"])
			for m in range(0, s.size() - 2, 2):
				_cinta(Vector2(s[m], s[m + 1]), Vector2(s[m + 2], s[m + 3]), ancho, cs.y_avenida + (SOBRE_AVENIDA if _rel else 0.0), col_avenida)

	# Rejilla de lo bajo: área cubierta, área·altura y altura máxima por celda.
	var n := maxi(1, roundi(tam / _celda_m))
	var celda := tam / n
	var area := PackedFloat32Array()
	area.resize(n * n)
	var area_h := PackedFloat32Array()
	area_h.resize(n * n)
	var h_max := PackedFloat32Array()
	h_max.resize(n * n)
	var semilla_celda := PackedInt64Array()
	semilla_celda.resize(n * n)
	var paso: float = cs.muestreo_m
	for e in d.get("edificios", []):
		var pol := _pol(e["p"])
		if pol.size() < 3:
			continue
		if ExclusionMonumentos.excluido_edificio(e):
			continue  # ahí va el monumento (su versión lejana la pone el nodo Monumentos)
		var h := float(e["h"])
		var semilla := absi(hash(str(e.get("id", pol[0]))))
		if h >= cs.alto_torre_m:
			_torre(pol, h, semilla)
			continue
		var caja := _caja_2d(pol)
		var a := absf(_area(pol))
		var c0 := _celda_de(caja.position - origen, celda, n)
		var c1 := _celda_de(caja.end - origen, celda, n)
		var puntos: Array[Vector2i] = []
		if c0 != c1:
			var x := caja.position.x + paso * 0.5
			while x < caja.end.x:
				var z := caja.position.y + paso * 0.5
				while z < caja.end.y:
					if Geometry2D.is_point_in_polygon(Vector2(x, z), pol):
						puntos.append(_celda_de(Vector2(x, z) - origen, celda, n))
					z += paso
				x += paso
		if puntos.is_empty():
			puntos.append(_celda_de(caja.get_center() - origen, celda, n))
		var parte := a / puntos.size()
		for p in puntos:
			var idx := p.y * n + p.x
			area[idx] += parte
			area_h[idx] += parte * h
			h_max[idx] = maxf(h_max[idx], h)
			if semilla_celda[idx] == 0:
				semilla_celda[idx] = semilla

	# Altura redondeada por celda (0 = vacía).
	var nivel := PackedInt32Array()
	nivel.resize(n * n)
	var minimo := celda * celda * cs.cobertura_min
	for idx in n * n:
		if area[idx] < minimo or area[idx] <= 0.0:
			continue
		var h := lerpf(area_h[idx] / area[idx], h_max[idx], cs.peso_altura_max)
		nivel[idx] = maxi(1, roundi(h / cs.paso_altura_m))
		if _rel:  # la banda del terreno entra en la llave: no se juntan cajas de alturas distintas
			var cx := origen + (Vector2(idx % n, idx / n) + Vector2(0.5, 0.5)) * celda
			nivel[idx] += roundi(Relieve.altura(cx.x, cx.y) / BANDA_TERRENO + 2000.0) * 1000

	# Greedy: rectángulos máximos de celdas con el mismo nivel.
	var usado := PackedByteArray()
	usado.resize(n * n)
	for z in n:
		for x in n:
			var idx := z * n + x
			var nv := nivel[idx]
			if nv == 0 or usado[idx] == 1:
				continue
			var ancho := 1
			while x + ancho < n and nivel[idx + ancho] == nv and usado[idx + ancho] == 0:
				ancho += 1
			var alto := 1
			var sigue := true
			while sigue and z + alto < n:
				for xx in range(x, x + ancho):
					var i2 := (z + alto) * n + xx
					if nivel[i2] != nv or usado[i2] == 1:
						sigue = false
						break
				if sigue:
					alto += 1
			for zz in range(z, z + alto):
				for xx in range(x, x + ancho):
					usado[zz * n + xx] = 1
			var m: float = cs.margen_m
			var p0 := origen + Vector2(x, z) * celda + Vector2(m, m)
			var p1 := origen + Vector2(x + ancho, z + alto) * celda - Vector2(m, m)
			var semilla := semilla_celda[idx]
			_caja([p0, Vector2(p1.x, p0.y), p1, Vector2(p0.x, p1.y)], (nv % 1000) * cs.paso_altura_m,
				paleta[semilla % paleta.size()], azoteas[(semilla / 7) % azoteas.size()])
			stats["cajas"] += 0 if _lejano else 1


func _celda_de(local: Vector2, celda: float, n: int) -> Vector2i:
	return Vector2i(clampi(floori(local.x / celda), 0, n - 1), clampi(floori(local.y / celda), 0, n - 1))


## Torre: caja orientada de área mínima alrededor de la planta.
func _torre(pol: PackedVector2Array, h: float, semilla: int) -> void:
	var casco := Geometry2D.convex_hull(pol)
	var mejor := INF
	var esquinas: Array = []
	for m in casco.size() - 1:
		var u := (casco[m + 1] - casco[m]).normalized()
		if u == Vector2.ZERO:
			continue
		var v := Vector2(-u.y, u.x)
		var a0 := INF
		var a1 := -INF
		var b0 := INF
		var b1 := -INF
		for p in casco:
			a0 = minf(a0, p.dot(u))
			a1 = maxf(a1, p.dot(u))
			b0 = minf(b0, p.dot(v))
			b1 = maxf(b1, p.dot(v))
		var area := (a1 - a0) * (b1 - b0)
		if area < mejor:
			mejor = area
			esquinas = [u * a0 + v * b0, u * a1 + v * b0, u * a1 + v * b1, u * a0 + v * b1]
	if esquinas.is_empty():
		return
	_caja(esquinas, h, paleta[semilla % paleta.size()], azoteas[(semilla / 7) % azoteas.size()])
	stats["torres"] += 1


## Caja: 4 muros + azotea (sin piso). `esquinas` en orden alrededor, coordenadas reales.
## Con relieve se asienta como en los cuadros: cerca de la altura mínima, con los
## muros bajando hasta abajo del punto más bajo.
func _caja(esquinas: Array, alto: float, col_muro: Color, col_azotea: Color) -> void:
	var centro := Vector2.ZERO
	for e in esquinas:
		centro += e
	centro /= esquinas.size()
	var y0 := 0.0
	var base := 0.0
	if _rel:
		var lo := Relieve.altura(centro.x, centro.y)
		var hi := lo
		for e in esquinas:
			var h := Relieve.altura(e.x, e.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		base = lo + minf((hi - lo) * 0.3, 1.2)
		y0 = lo - 1.0
	for m in esquinas.size():
		var a: Vector2 = esquinas[m]
		var b: Vector2 = esquinas[(m + 1) % esquinas.size()]
		var n2 := Vector2(b.y - a.y, a.x - b.x).normalized()
		if n2.dot((a + b) * 0.5 - centro) < 0.0:
			n2 = -n2
		var n := Vector3(n2.x, 0, n2.y)
		_quad([_v(a, y0), _v(b, y0), _v(b, base + alto), _v(a, base + alto)], n, col_muro)
	var top := base + alto
	_quad([_v(esquinas[0], top), _v(esquinas[1], top), _v(esquinas[2], top), _v(esquinas[3], top)], Vector3.UP, col_azotea)


func _plano(esquinas: Array, y: float, col: Color) -> void:
	_quad([_v(esquinas[0], y), _v(esquinas[1], y), _v(esquinas[2], y), _v(esquinas[3], y)], Vector3.UP, col)


func _cinta(p0: Vector2, p1: Vector2, ancho: float, y: float, col: Color) -> void:
	var dir := p1 - p0
	if dir.length() < 0.5:
		return
	var lado := Vector2(-dir.y, dir.x).normalized() * ancho * 0.5
	# con relieve se parte a lo largo para seguir el terreno
	var partes := maxi(1, ceili(dir.length() / 31.25)) if _rel else 1
	for k in partes:
		var a := p0.lerp(p1, float(k) / partes)
		var b := p0.lerp(p1, float(k + 1) / partes)
		_quad([_vr(a + lado, y), _vr(b + lado, y), _vr(b - lado, y), _vr(a - lado, y)], Vector3.UP, col)


func _poligono(pol: PackedVector2Array, y: float, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(pol)
	for m in range(0, idx.size(), 3):
		_tri_relieve(pol[idx[m]], pol[idx[m + 1]], pol[idx[m + 2]], y, col, 0)


## Triángulo plano a +y sobre el terreno: con relieve se parte en 4 hasta que sus
## lados midan menos de ~31 m, para seguir al suelo grueso.
func _tri_relieve(a: Vector2, b: Vector2, c: Vector2, y: float, col: Color, nivel: int) -> void:
	if _rel and nivel < 4 and maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) > 31.25:
		var ab := (a + b) * 0.5
		var bc := (b + c) * 0.5
		var ca := (c + a) * 0.5
		_tri_relieve(a, ab, ca, y, col, nivel + 1)
		_tri_relieve(ab, b, bc, y, col, nivel + 1)
		_tri_relieve(ca, bc, c, y, col, nivel + 1)
		_tri_relieve(ab, bc, ca, y, col, nivel + 1)
		return
	_tri(_vr(a, y), _vr(b, y), _vr(c, y), Vector3.UP, col)


## Como _v, pero `y` es sobre el terreno (relieve).
func _vr(p: Vector2, y: float) -> Vector3:
	return _v(p, y + (Relieve.altura(p.x, p.y) if _rel else 0.0))


## Suelo de un cuadro con relieve: rejilla de (sub+1)² alturas, normales suaves,
## con "faldas" (tiras verticales hacia abajo) en las orillas que caen en líneas de
## 1 km: ahí se tocan el detalle (62.5 m) y el lejano (125 m) y, sin falda, la
## diferencia de resolución deja rendijas por las que se ve el cielo.
func _suelo_relieve(o: Vector2, sub: int, col: Color) -> void:
	var paso := tam / sub
	var pts := []
	var nrm := []
	for f in sub + 1:
		for c in sub + 1:
			var p := o + Vector2(c, f) * paso
			pts.append(_v(p, Relieve.altura(p.x, p.y) + cs.y_suelo))
			var dx := Relieve.altura(p.x + paso, p.y) - Relieve.altura(p.x - paso, p.y)
			var dz := Relieve.altura(p.x, p.y + paso) - Relieve.altura(p.x, p.y - paso)
			nrm.append(Vector3(-dx, 2.0 * paso, -dz).normalized())
	for f in sub:
		for c in sub:
			var i00 := f * (sub + 1) + c
			var i10 := i00 + 1
			var i01 := i00 + sub + 1
			var i11 := i01 + 1
			for t in [[i00, i10, i01], [i10, i11, i01]]:
				_tri_n(pts[t[0]], pts[t[1]], pts[t[2]], nrm[t[0]], nrm[t[1]], nrm[t[2]], col)
	var falda := Vector3.DOWN * (FALDA_LEJANO if sub <= 2 else FALDA_DETALLE)
	var orillas := []
	var q := int(round(cs.bloque_m / tam))
	var k := Vector2i(roundi(o.x / tam), roundi(o.y / tam))
	for c in sub:
		if posmod(k.y, q) == 0:
			orillas.append([c, c + 1, Vector3.FORWARD])                                       # norte
		if posmod(k.y + 1, q) == 0:
			orillas.append([sub * (sub + 1) + c + 1, sub * (sub + 1) + c, Vector3.BACK])     # sur
	for f in sub:
		if posmod(k.x, q) == 0:
			orillas.append([(f + 1) * (sub + 1), f * (sub + 1), Vector3.LEFT])               # oeste
		if posmod(k.x + 1, q) == 0:
			orillas.append([f * (sub + 1) + sub, (f + 1) * (sub + 1) + sub, Vector3.RIGHT])  # este
	for e in orillas:
		var a: Vector3 = pts[e[0]]
		var b: Vector3 = pts[e[1]]
		_quad([a, b, b + falda, a + falda], e[2], col.darkened(0.2))


## Superbloque de puro terreno (donde no hay ciudad): solo el suelo con relieve.
func _bloque_terreno(sb: Vector2i, cuadros: Array, lado_m: float) -> ArrayMesh:
	_base = Vector2(sb) * lado_m
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in cuadros:
		# (si ahí hay un cuadro real de puro terreno, la máscara lo esconde al cargarse)
		_uv = Vector2(k)
		_suelo_relieve(Vector2(k) * tam, 2, col_monte)
	st.index()
	return st.commit()


## Triángulo con normal por vértice, cara de enfrente hacia arriba.
func _tri_n(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(Vector3.UP) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	for v in [[a, na], [b, nb], [c, nc]]:
		st.set_normal(v[1])
		st.set_color(col)
		st.set_uv(_uv)
		st.add_vertex(v[0])


## Coordenadas reales (mapa) → locales del bloque.
func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x - _base.x, y, p.y - _base.y)


func _quad(p: Array, n: Vector3, col: Color) -> void:
	_tri(p[0], p[1], p[2], n, col)
	_tri(p[0], p[2], p[3], n, col)


## Godot dibuja la cara de enfrente en sentido horario: se voltea si hace falta.
func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(_uv)
		st.add_vertex(p)


func _pol(puntos: Array) -> PackedVector2Array:
	var pol := PackedVector2Array()
	for p in puntos:
		pol.append(Vector2(p[0], p[1]))
	return pol


func _area(pol: PackedVector2Array) -> float:
	var s := 0.0
	for m in pol.size():
		var a := pol[m]
		var b := pol[(m + 1) % pol.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


func _caja_2d(pol: PackedVector2Array) -> Rect2:
	var r := Rect2(pol[0], Vector2.ZERO)
	for p in pol:
		r = r.expand(p)
	return r
