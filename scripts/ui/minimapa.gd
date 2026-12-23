extends CanvasLayer
## (recursos/ui/marco_minimapa.png). Parámetros en ConfigMinimapa
## (recursos/ui/config_minimapa.tres).
##
## Barato a propósito:
## - Cada cuadro de 250 m cercano se vuelve UNA malla 2D (parques, edificios y
##   calles con color por vértice) leída de su `mapa/intermedio/c_I_J.json`,
##   en coordenadas REALES (el recentrado del origen no la toca). Se arman de a
##   uno por redibujo, se sueltan los que quedan lejos y todos se juntan en UNA
##   sola malla (1 draw call).
## - Se dibuja en un SubViewport chico (`resolucion` px) que solo se actualiza
##   cada `intervalo` s; en pantalla es un TextureRect con máscara redonda y el
##   marco encima. Draw calls: fondo, malla, íconos (un atlas: 1) y flecha en
##   el SubViewport cuando se redibuja; mapa y marco en pantalla.
## - Íconos de la economía (recursos/ui/iconos/) cerca del jugador, y de quien
##   esté en el grupo "lugares_minimapa" con lugares_cerca() (Tren Ligero).

const RUTA := "res://mapa/intermedio/c_%d_%d.json"
const MASCARA := """
shader_type canvas_item;
uniform float radio = 0.43;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = distance(UV, vec2(0.5));
	c.a *= 1.0 - smoothstep(radio - 0.006, radio, d);
	COLOR = c;
}
"""

@export var config: ConfigMinimapa
@export var ciudad: Ciudad
@export var jugador: Node3D

var _vista: SubViewport
var _mundo2d: Node2D
var _encima: Control       ## flecha e íconos (dentro del SubViewport, sin girar)
var _pantalla: TextureRect
var _marco: TextureRect
var _mallas := {}          ## Vector2i -> [PackedVector2Array, PackedColorArray]
var _malla: MeshInstance2D ## todos los cuadros juntos
var _cambio := false
var _atlas: ImageTexture   ## los íconos en una sola textura (se dibujan en 1 draw call)
var _en_atlas := {}        ## nombre -> Rect2 en el atlas
var _sin_datos := {}       ## Vector2i -> true (cuadro sin JSON: no reintentar a cada rato)
var _reloj := 0.0
var _metros := 160.0
var _giro := 0.0
var _economia: Node
var _lugares: Array[Dictionary] = []


func _ready() -> void:
	layer = 3
	if config == null:
		config = load("res://recursos/ui/config_minimapa.tres")
	if ciudad == null:
		ciudad = get_parent().get_node_or_null("Ciudad") as Ciudad
	if jugador == null:
		jugador = get_parent().get_node_or_null("Jugador") as Node3D
	_economia = get_parent().get_node_or_null("Economia")
	_metros = config.metros_a_pie
	_vista = SubViewport.new()
	_vista.size = Vector2i.ONE * config.resolucion
	_vista.disable_3d = true
	_vista.transparent_bg = false
	_vista.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vista)
	var fondo := ColorRect.new()
	fondo.color = config.color_fondo
	fondo.size = Vector2.ONE * config.resolucion
	_vista.add_child(fondo)
	_mundo2d = Node2D.new()
	_vista.add_child(_mundo2d)
	_malla = MeshInstance2D.new()
	_mundo2d.add_child(_malla)
	_encima = Control.new()
	_encima.size = Vector2.ONE * config.resolucion
	_encima.draw.connect(_dibujar_encima)
	_vista.add_child(_encima)
	_pantalla = TextureRect.new()
	_pantalla.texture = _vista.get_texture()
	_pantalla.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pantalla.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = MASCARA
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("radio", config.radio_mascara)
	_pantalla.material = mat
	add_child(_pantalla)
	_marco = TextureRect.new()
	_marco.texture = config.marco
	_marco.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_marco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marco)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var lado := alto * config.tam
	var pos := Vector2(alto * config.margen_izq, alto - lado - alto * config.margen_abajo)
	for c: Control in [_pantalla, _marco]:
		c.position = pos
		c.size = Vector2.ONE * lado
		c.pivot_offset = Vector2.ONE * lado * 0.5


func _process(delta: float) -> void:
	if ciudad == null or jugador == null:
		return
	var en_carro: bool = jugador.get("carro") != null
	var meta := config.metros_en_carro if en_carro else config.metros_a_pie
	_metros = lerpf(_metros, meta, clampf(delta * config.suavizado_zoom, 0.0, 1.0))
	_reloj -= delta
	if _reloj > 0.0:
		return
	_reloj = config.intervalo
	var real3 := ciudad.a_real(jugador.global_position)
	var real := Vector2(real3.x, real3.z)
	_giro = 0.0
	if config.gira_con_camara:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var f := -cam.global_basis.z
			if Vector2(f.x, f.z).length_squared() > 0.0001:
				_giro = atan2(f.x, -f.z)
	_cuadros_cerca(real)
	var px := config.resolucion * config.radio_mascara / maxf(_metros, 1.0)
	var centro := Vector2.ONE * config.resolucion * 0.5
	_mundo2d.transform = Transform2D(-_giro, Vector2(px, px), 0.0, centro) * Transform2D(0.0, -real)
	_marco.rotation = -_giro
	var lugares: Array[Dictionary] = []
	if config.iconos_economia and _economia and _economia.has_method("lugares_cerca"):
		lugares.append_array(_economia.lugares_cerca(real, _metros * 1.1))
	# otros sistemas con lugares (estaciones del Tren Ligero…): grupo "lugares_minimapa"
	for fuente in get_tree().get_nodes_in_group("lugares_minimapa"):
		if fuente != _economia and fuente.has_method("lugares_cerca"):
			lugares.append_array(fuente.lugares_cerca(real, _metros * 1.1))
	_lugares = _filtrar(lugares, real)
	_encima.set_meta("real", real)
	_encima.queue_redraw()
	_vista.render_target_update_mode = SubViewport.UPDATE_ONCE


## Punto real (x, z) del mapa bajo un punto de la pantalla, o null si cae
## fuera del círculo del minimapa (teletransporte del modo dios).
func real_en_pantalla(p: Vector2) -> Variant:
	if _pantalla == null:
		return null
	var r := Rect2(_pantalla.global_position, _pantalla.size)
	if not r.has_point(p):
		return null
	var lado := float(config.resolucion)
	var u := (p - r.position) / r.size * lado
	var centro := Vector2.ONE * lado * 0.5
	if u.distance_to(centro) > lado * config.radio_mascara:
		return null
	var px := lado * config.radio_mascara / maxf(_metros, 1.0)
	var real: Vector2 = _encima.get_meta("real", Vector2.ZERO)
	return real + Transform2D(_giro, Vector2.ZERO) * ((u - centro) / px)


## Solo los tipos que van en el mapa, los más cercanos primero, hasta max_iconos.
func _filtrar(lista: Array[Dictionary], real: Vector2) -> Array[Dictionary]:
	var pares: Array = []
	for l in lista:
		var tipo := str(l.get("tipo", ""))
		var d := (l["pos"] as Vector2).distance_to(real)
		if config.tipos_iconos.has(tipo) or (config.tipos_cercanos.has(tipo) and d < config.metros_cercanos):
			pares.append([d, l])
	pares.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var salida: Array[Dictionary] = []
	for p in pares.slice(0, config.max_iconos):
		salida.append(p[1])
	return salida


# ---------------------------------------------------------------- cuadros

func _cuadros_cerca(real: Vector2) -> void:
	var tam := ciudad.tamano_cuadro()
	var centro := Vector2i(floori(real.x / tam), floori(real.y / tam))
	var alcance := ceili(_metros * 1.45 / tam)  # la diagonal del cuadro visible
	for k: Vector2i in _mallas.keys():
		if absi(k.x - centro.x) > alcance + 1 or absi(k.y - centro.y) > alcance + 1:
			_mallas.erase(k)
			_cambio = true
	# arma el que falte más cerca (uno por redibujo: no traba el cuadro)
	var mejor := Vector2i.MAX
	var mejor_d := INF
	for dx in range(-alcance, alcance + 1):
		for dz in range(-alcance, alcance + 1):
			var k := centro + Vector2i(dx, dz)
			if _mallas.has(k) or _sin_datos.has(k):
				continue
			var d := Vector2(dx, dz).length()
			if d < mejor_d:
				mejor_d = d
				mejor = k
	if mejor != Vector2i.MAX:
		_armar_cuadro(mejor)
	if _cambio:
		_juntar()


func _juntar() -> void:
	_cambio = false
	var pos := PackedVector2Array()
	var col := PackedColorArray()
	for k in _mallas:
		pos.append_array(_mallas[k][0])
		col.append_array(_mallas[k][1])
	if pos.is_empty():
		_malla.mesh = null
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = col
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_malla.mesh = malla


func _armar_cuadro(k: Vector2i) -> void:
	var ruta := FuenteMapa.ruta(RUTA % [k.x, k.y])
	if ruta.is_empty():
		return  # web: se está bajando; se reintenta en el próximo redibujo
	if not FileAccess.file_exists(ruta):
		_sin_datos[k] = true
		return
	var datos = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if not datos is Dictionary:
		_sin_datos[k] = true
		return
	var pos := PackedVector2Array()
	var col := PackedColorArray()
	for a: Dictionary in datos.get("areas", []):
		var c: Variant = config.colores_area.get(a.get("t", ""))
		if c is Color:
			_poligono(pos, col, a.get("p", []), c)
	for e: Dictionary in datos.get("edificios", []):
		_poligono(pos, col, e.get("p", []), config.color_edificio)
	for c: Dictionary in datos.get("calles", []):
		var s: Array = c.get("s", [])
		if s.size() < 4:
			continue
		var t := str(c.get("t", ""))
		var color := config.color_calle
		if config.tipos_avenida.has(t):
			color = config.color_avenida
		elif config.tipos_peatonal.has(t):
			color = config.color_peatonal
		_tramo(pos, col, Vector2(s[0], s[1]), Vector2(s[2], s[3]), float(c.get("w", 6.0)) + config.ancho_extra_calle, color)
	_mallas[k] = [pos, col]
	_cambio = true


func _poligono(pos: PackedVector2Array, col: PackedColorArray, puntos: Array, color: Color) -> void:
	if puntos.size() < 3:
		return
	var p := PackedVector2Array()
	for q: Array in puntos:
		p.append(Vector2(q[0], q[1]))
	var idx := Geometry2D.triangulate_polygon(p)
	for i in idx:
		pos.append(p[i])
		col.append(color)


func _tramo(pos: PackedVector2Array, col: PackedColorArray, a: Vector2, b: Vector2, ancho: float, color: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.01:
		return
	d = d.normalized() * ancho * 0.5
	var n := Vector2(-d.y, d.x)
	a -= d
	b += d
	for v in [a + n, b + n, b - n, a + n, b - n, a - n]:
		pos.append(v)
		col.append(color)


# ---------------------------------------------------------------- flecha e íconos

func _dibujar_encima() -> void:
	var lado := float(config.resolucion)
	var centro := Vector2.ONE * lado * 0.5
	var real: Vector2 = _encima.get_meta("real", Vector2.ZERO)
	var px := lado * config.radio_mascara / maxf(_metros, 1.0)
	var radio_vis := lado * config.radio_mascara * 0.92
	var ti := lado * config.tam_icono
	var rot := Transform2D(-_giro, Vector2.ZERO)
	for l in _lugares:
		var region := _region_icono(_icono_de(str(l.get("tipo", ""))))
		if region.size.x <= 0.0:
			continue
		var p: Vector2 = centro + rot * (((l["pos"] as Vector2) - real) * px)
		if p.distance_to(centro) > radio_vis:
			continue
		_encima.draw_texture_rect_region(_atlas, Rect2(p - Vector2.ONE * ti * 0.5, Vector2.ONE * ti), region)
	# el jugador: flecha hacia arriba (o hacia donde mira, si el mapa no gira)
	var giro_flecha := 0.0
	if not config.gira_con_camara and jugador:
		var f := -jugador.global_basis.z
		giro_flecha = atan2(f.x, -f.z)
	var tf := lado * config.tam_flecha
	var r := Transform2D(giro_flecha, Vector2.ZERO)
	var punta := PackedVector2Array([
		centro + r * Vector2(0, -tf), centro + r * Vector2(tf * 0.7, tf * 0.75),
		centro + r * Vector2(0, tf * 0.35), centro + r * Vector2(-tf * 0.7, tf * 0.75)])
	_encima.draw_colored_polygon(punta, config.color_jugador)
	punta.append(punta[0])
	_encima.draw_polyline(punta, Color(0.08, 0.08, 0.1), 1.5, true)


## Lugar del ícono en el atlas (lo arma la primera vez; Rect2() si no hay).
func _region_icono(nombre: String) -> Rect2:
	if nombre.is_empty():
		return Rect2()
	if _en_atlas.has(nombre):
		return _en_atlas[nombre]
	var region := Rect2()
	var tex: Texture2D = AvisoAccion.icono(nombre)
	if tex:
		var img := tex.get_image()
		if img:
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(64, 64)
			var completo: Image = _atlas.get_image() if _atlas else null
			var n := _en_atlas.size()
			var ancho := (n + 1) * 64
			var nuevo := Image.create(ancho, 64, false, Image.FORMAT_RGBA8)
			if completo:
				nuevo.blit_rect(completo, Rect2i(0, 0, completo.get_width(), 64), Vector2i.ZERO)
			nuevo.blit_rect(img, Rect2i(0, 0, 64, 64), Vector2i(n * 64, 0))
			_atlas = ImageTexture.create_from_image(nuevo)
			region = Rect2(n * 64, 0, 64, 64)
	_en_atlas[nombre] = region
	return region


func _icono_de(tipo: String) -> String:
	if _economia and _economia.has_method("icono_de"):
		return _economia.icono_de(tipo)
	return tipo


## Para pruebas: cuántos cuadros tienen malla y cuántos triángulos suman.
func estadisticas() -> Dictionary:
	var tris := 0
	for k in _mallas:
		tris += (_mallas[k][0] as PackedVector2Array).size() / 3
	return {"cuadros": _mallas.size(), "triangulos": tris, "lugares": _lugares.size(), "metros": _metros}
