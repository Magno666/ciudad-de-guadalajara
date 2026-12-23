class_name ViajeTren
extends CanvasLayer
## La "película" del viaje en Tren Ligero mientras la ciudad del destino carga:
## un mundo 3D aparte (SubViewport con world propio) con el modelo horneado de
## por la calle/viaducto, cámaras que cambian cada pocos segundos, y encima el
## letrero de la línea, la próxima estación y una barra de avance.
## El escenario es una "caminadora": el tren se queda quieto y el túnel/ciudad
## se recorre debajo (se repite cada PERIODO m), así no hay nada que crezca.
## Draw calls: ~8 (túnel/calle, lámparas o edificios, postes, tren, vías).
## Mientras se ve, el viewport principal apaga su 3D (no se dibuja la ciudad).

const PERIODO := 240.0   ## m que se repite el escenario
const COPIAS := 3        ## cuántos periodos se ven (hacia adelante)

var config: ConfigTren

var _vista: SubViewport
var _pantalla: TextureRect
var _negro: ColorRect
var _mundo: Node3D        ## lo que se mueve (escenario)
var _tren: Node3D
var _camara: Camera3D
var _caja_linea: PanelContainer
var _linea: Label
var _proxima: Label
var _cargando: Label
var _llegada: Label
var _barra_fondo: ColorRect
var _barra: ColorRect
var _puntos: Control
var _paradas: PackedStringArray = []
var _avance := 0.0
var _t := 0.0
var _toma := 0
var _activo := false
var _tipo := "tunel"
var _ui_raiz: Control


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui_raiz = Control.new()
	_ui_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui_raiz)
	_pantalla = TextureRect.new()
	_pantalla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pantalla.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pantalla.stretch_mode = TextureRect.STRETCH_SCALE
	_pantalla.visible = false
	_ui_raiz.add_child(_pantalla)
	_armar_textos()
	_negro = ColorRect.new()
	_negro.color = Color(0, 0, 0, 0)
	_negro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_negro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_raiz.add_child(_negro)
	_llegada = _etiqueta(_ui_raiz, Color(1, 1, 1))
	_llegada.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_llegada.visible = false
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func activo() -> bool:
	return _activo


## Fundido a negro (k 0→1) o desde negro (1→0).
func fundir(hacia: float, segundos: float) -> void:
	var tw := create_tween()
	tw.tween_property(_negro, "color:a", hacia, maxf(segundos, 0.01))
	await tw.finished


## Arma la escena y la muestra (ya con la pantalla en negro). `info`:
## {linea: String, color: Color, direccion: String, paradas: PackedStringArray,
##  tipo: "tunel" | "calle" | "viaducto"}
func empezar(info: Dictionary) -> void:
	_tipo = str(info.get("tipo", "tunel"))
	_paradas = info.get("paradas", PackedStringArray())
	_armar_mundo(info.get("color", Color(0.8, 0.1, 0.2)))
	_linea.text = "%s · dirección %s" % [info.get("linea", "Tren Ligero"), info.get("direccion", "")]
	var est := _caja_linea.get_theme_stylebox("panel") as StyleBoxFlat
	if est:
		est.border_color = info.get("color", Color.WHITE)
	_avance = 0.0
	_t = 0.0
	_toma = 0
	_cargando.text = ""
	_pantalla.texture = _vista.get_texture()
	_pantalla.visible = true
	for n in [_caja_linea, _proxima, _cargando, _barra_fondo, _puntos]:
		n.visible = true
	get_viewport().disable_3d = true
	_activo = true
	_poner_toma()
	_pintar_avance()


## 0..1 del recorrido (mueve la barra y la "próxima estación").
func avance(k: float) -> void:
	_avance = clampf(k, 0.0, 1.0)
	_pintar_avance()


func estado_carga(texto: String) -> void:
	if _cargando.text != texto:
		_cargando.text = texto
		_ajustar_textos()


## Quita la escena (la pantalla debe estar en negro) y regresa el 3D del juego.
func terminar() -> void:
	_activo = false
	get_viewport().disable_3d = false
	_pantalla.visible = false
	_pantalla.texture = null
	for n in [_caja_linea, _proxima, _cargando, _barra_fondo, _puntos]:
		n.visible = false
	if _vista:
		_vista.queue_free()
		_vista = null


## Letrero grande al llegar ("Estación Periférico Sur"), se desvanece solo.
func letrero_llegada(texto: String, segundos := 3.0) -> void:
	_llegada.text = texto
	_llegada.visible = true
	_llegada.modulate.a = 1.0
	_ajustar()
	var tw := create_tween()
	tw.tween_interval(segundos)
	tw.tween_property(_llegada, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func() -> void: _llegada.visible = false)


func _process(delta: float) -> void:
	if not _activo:
		return
	_t += delta
	var recorrido := _t * config.velocidad_escena
	_mundo.position.z = fmod(recorrido, PERIODO)
	# vaivén suave del tren
	_tren.rotation.z = sin(_t * 2.3) * 0.006
	_tren.position.y = sin(_t * 7.1) * 0.015
	if _tipo == "tunel":
		var k := fmod(recorrido, 12.0) / 12.0
		for luz in get_tree().get_nodes_in_group("luz_tunel"):
			(luz as OmniLight3D).light_energy = 1.0 + 0.6 * sin(k * TAU)
	var toma := int(_t / maxf(config.segundos_por_toma, 0.5))
	if toma != _toma:
		_toma = toma
		_poner_toma()
	_mover_camara()


# ---------------------------------------------------------------- escena 3D

func _armar_mundo(color: Color) -> void:
	if _vista:
		_vista.queue_free()
	_vista = SubViewport.new()
	_vista.own_world_3d = true
	_vista.world_3d = World3D.new()
	_vista.size = get_viewport().get_visible_rect().size
	_vista.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vista)
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	if _tipo == "tunel":
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.02, 0.02, 0.03)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.5, 0.48, 0.42)
		env.ambient_light_energy = 0.9
		env.fog_enabled = true
		env.fog_light_color = Color(0.03, 0.03, 0.04)
		env.fog_density = 0.02
	else:
		var cielo := Sky.new()
		var mat_cielo := ProceduralSkyMaterial.new()
		mat_cielo.sky_top_color = Color(0.32, 0.52, 0.82)
		mat_cielo.sky_horizon_color = Color(0.75, 0.8, 0.86)
		mat_cielo.ground_horizon_color = Color(0.6, 0.58, 0.52)
		cielo.sky_material = mat_cielo
		env.background_mode = Environment.BG_SKY
		env.sky = cielo
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.fog_enabled = true
		env.fog_light_color = Color(0.72, 0.76, 0.82)
		env.fog_density = 0.0022
	amb.environment = env
	_vista.add_child(amb)
	var sol := DirectionalLight3D.new()
	sol.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	sol.light_energy = 0.25 if _tipo == "tunel" else 1.1
	_vista.add_child(sol)
	# afuera, la misma hora y clima que la ciudad (scripts/cielo/cielo.gd)
	var cielo_juego := get_tree().get_first_node_in_group("cielo")
	if cielo_juego and _tipo != "tunel":
		cielo_juego.copiar_a(env, sol)
	_mundo = Node3D.new()
	_vista.add_child(_mundo)
	var alto := 8.0 if _tipo == "viaducto" else 0.0
	if _tipo == "tunel":
		_armar_tunel()
	else:
		_armar_calle(alto)
	_armar_vias(alto)
	_tren = (config.escena_tren.instantiate() if config.escena_tren else Node3D.new()) as Node3D
	var raiz_tren := Node3D.new()
	raiz_tren.position.y = alto
	_vista.add_child(raiz_tren)
	raiz_tren.add_child(_tren)
	_pintar_tren(_tren, color)
	_camara = Camera3D.new()
	_camara.fov = 62
	_camara.near = 0.1
	_camara.far = 600
	_vista.add_child(_camara)
	_camara.current = true
	_camara.set_meta("alto", alto)


## en un parámetro "pintura" (shader de carros); se deja tal cual y se pone una
## raya del color de la línea a los lados.
func _pintar_tren(tren: Node3D, color: Color) -> void:
	var raya := MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(2.64, 0.28, 16.6)
	raya.mesh = caja
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	raya.material_override = m
	raya.position = Vector3(0, 1.05, 0)
	tren.add_child(raya)


func _material(color: Color, emision := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emision > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emision
	return m


func _cara(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_color(color)
	st.set_normal(n)
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


## Túnel de concreto con lámparas a los lados (una malla + un MultiMesh).
func _armar_tunel() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -PERIODO * COPIAS
	var z1 := PERIODO
	var w := 4.6
	var h := 5.8
	var paso := 20.0
	var z := z0
	var i := 0
	while z < z1:
		var zb := z + paso
		var tono := 0.36 if i % 2 == 0 else 0.33
		var pared := Color(tono, tono * 0.98, tono * 0.94)
		_cara(st, Vector3(-w, 0, zb), Vector3(w, 0, zb), Vector3(w, 0, z), Vector3(-w, 0, z), Color(0.2, 0.19, 0.18))
		_cara(st, Vector3(-w, 0, z), Vector3(-w, h, z), Vector3(-w, h, zb), Vector3(-w, 0, zb), pared)
		_cara(st, Vector3(w, 0, zb), Vector3(w, h, zb), Vector3(w, h, z), Vector3(w, 0, z), pared)
		_cara(st, Vector3(-w, h, z), Vector3(w, h, z), Vector3(w, h, zb), Vector3(-w, h, zb), pared.darkened(0.25))
		z = zb
		i += 1
	var malla := MeshInstance3D.new()
	malla.mesh = st.commit()
	var m := _material(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	malla.material_override = m
	_mundo.add_child(malla)
	var lamparas := _multimesh(BoxMesh.new(), _material(Color(1.0, 0.86, 0.55), 3.0))
	(lamparas.multimesh.mesh as BoxMesh).size = Vector3(0.15, 0.25, 1.6)
	var pos: Array[Transform3D] = []
	z = z0
	while z < z1:
		for lado in [-1.0, 1.0]:
			pos.append(Transform3D(Basis(), Vector3(lado * (w - 0.1), 4.2, z)))
		z += 12.0
	_llenar(lamparas, pos)
	# luces de verdad: pocas (GL Compatibility) y fijas junto al tren; parpadean
	# como si pasaran las lámparas (ver _process)
	for k in 3:
		var luz := OmniLight3D.new()
		luz.light_color = Color(1.0, 0.85, 0.6)
		luz.omni_range = 30.0
		luz.light_energy = 1.4
		luz.position = Vector3(-2.5 + 2.5 * k, 4.4, 14.0 - 20.0 * k)
		luz.add_to_group("luz_tunel")
		_vista.add_child(luz)


## Calle/campo con edificios y postes de catenaria (repetidos cada PERIODO).
func _armar_calle(alto: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -PERIODO * COPIAS
	var z1 := PERIODO
	_cara(st, Vector3(-400, 0, z1), Vector3(400, 0, z1), Vector3(400, 0, z0), Vector3(-400, 0, z0), Color(0.5, 0.56, 0.34))
	# avenidas a los lados de la vía
	for lado in [-1.0, 1.0]:
		var a: float = lado * 4.0
		var b: float = lado * 16.0
		_cara(st, Vector3(minf(a, b), 0.03, z1), Vector3(maxf(a, b), 0.03, z1), Vector3(maxf(a, b), 0.03, z0), Vector3(minf(a, b), 0.03, z0), Color(0.34, 0.34, 0.36))
	if alto > 0.0:
		# trabe del viaducto
		_cara(st, Vector3(-3.2, alto - 0.05, z1), Vector3(3.2, alto - 0.05, z1), Vector3(3.2, alto - 0.05, z0), Vector3(-3.2, alto - 0.05, z0), Color(0.62, 0.6, 0.56))
		for lado in [-1.0, 1.0]:
			var x: float = lado * 3.2
			_cara(st, Vector3(x, alto - 1.6, z0), Vector3(x, alto + 0.9, z0), Vector3(x, alto + 0.9, z1), Vector3(x, alto - 1.6, z1), Color(0.7, 0.68, 0.64))
	var piso := MeshInstance3D.new()
	piso.mesh = st.commit()
	var m := _material(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	piso.material_override = m
	_mundo.add_child(piso)
	# edificios: un MultiMesh de cajas con color por instancia, patrón que se repite
	var caja := BoxMesh.new()
	var mat_ed := _material(Color.WHITE)
	mat_ed.vertex_color_use_as_albedo = true
	var edificios := _multimesh(caja, mat_ed, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var patron: Array = []
	var z := 0.0
	while z < PERIODO:
		var largo := rng.randf_range(9.0, 22.0)
		for lado in [-1.0, 1.0]:
			if rng.randf() < 0.85:
				var ancho := rng.randf_range(8.0, 16.0)
				var altura := rng.randf_range(4.0, 14.0) if rng.randf() < 0.85 else rng.randf_range(18.0, 40.0)
				var x: float = lado * (19.0 + ancho * 0.5 + rng.randf_range(0.0, 3.0))
				var col := Color.from_hsv(rng.randf_range(0.02, 0.12), rng.randf_range(0.15, 0.45), rng.randf_range(0.55, 0.9))
				patron.append([Vector3(x, altura * 0.5, -z - largo * 0.5), Vector3(ancho, altura, largo - 1.0), col])
		z += largo
	var xf: Array[Transform3D] = []
	var cols: Array[Color] = []
	for c in range(-COPIAS, 1):
		for p: Array in patron:
			var pos: Vector3 = p[0] + Vector3(0, 0, c * PERIODO)
			xf.append(Transform3D(Basis.from_scale(p[1]), pos))
			cols.append(p[2])
	_llenar(edificios, xf, cols)
	# postes de catenaria
	var poste := BoxMesh.new()
	poste.size = Vector3(0.22, 6.2, 0.22)
	var postes := _multimesh(poste, _material(Color(0.3, 0.32, 0.34)))
	var pos_p: Array[Transform3D] = []
	z = -PERIODO * COPIAS
	while z < PERIODO:
		for lado in [-1.0, 1.0]:
			pos_p.append(Transform3D(Basis(), Vector3(lado * 2.9, alto + 3.1, z)))
		z += 30.0
	_llenar(postes, pos_p)


func _armar_vias(alto: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -PERIODO * COPIAS
	var z1 := PERIODO
	var y := alto + 0.02
	# balasto / losa
	_cara(st, Vector3(-1.6, y, z1), Vector3(1.6, y, z1), Vector3(1.6, y, z0), Vector3(-1.6, y, z0), Color(0.3, 0.29, 0.28))
	for x in [-0.72, 0.72]:
		var a: float = x - 0.04
		var b: float = x + 0.04
		_cara(st, Vector3(a, y + 0.16, z1), Vector3(b, y + 0.16, z1), Vector3(b, y + 0.16, z0), Vector3(a, y + 0.16, z0), Color(0.62, 0.62, 0.64))
	var vias := MeshInstance3D.new()
	vias.mesh = st.commit()
	var m := _material(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.3
	vias.material_override = m
	_mundo.add_child(vias)


func _multimesh(malla: Mesh, mat: Material, con_color := false) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = con_color
	mm.mesh = malla
	mmi.multimesh = mm
	mmi.material_override = mat
	_mundo.add_child(mmi)
	return mmi


func _llenar(mmi: MultiMeshInstance3D, xf: Array[Transform3D], cols: Array[Color] = []) -> void:
	var mm := mmi.multimesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_colors and i < cols.size():
			mm.set_instance_color(i, cols[i])


# ---------------------------------------------------------------- cámaras

func _poner_toma() -> void:
	_camara.set_meta("toma", _toma % 4)


func _mover_camara() -> void:
	var alto: float = _camara.get_meta("alto", 0.0)
	var t := fmod(_t, maxf(config.segundos_por_toma, 0.5))
	var c := Vector3.ZERO
	var mira := Vector3(0, alto + 1.6, 0)
	match int(_camara.get_meta("toma", 0)):
		0:  # de lado, el tren pasa frente a la cámara
			c = Vector3(5.5 if _tipo != "tunel" else 3.4, alto + 2.2, -14.0 + t * 3.0)
			mira = Vector3(0, alto + 1.5, -2.0 + t * 2.0)
		1:  # de frente, el tren viene hacia la cámara
			c = Vector3(-1.4, alto + 2.4, -15.0 - t * 0.6)
			mira = Vector3(0, alto + 1.7, 0)
		2:  # cabina: viendo el túnel / la vía hacia adelante
			c = Vector3(0, alto + 2.4, -8.0)
			mira = Vector3(0, alto + 2.0, -40.0)
		3:  # de arriba, persiguiendo
			c = Vector3(-6.0 if _tipo != "tunel" else -2.6, alto + (9.0 if _tipo != "tunel" else 4.6), 18.0 - t)
			mira = Vector3(0, alto + 1.0, -6.0)
	_camara.position = c
	_camara.look_at(mira)


# ---------------------------------------------------------------- textos

func _etiqueta(padre: Node, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	padre.add_child(l)
	return l


func _armar_textos() -> void:
	_caja_linea = PanelContainer.new()
	var est := StyleBoxFlat.new()
	est.bg_color = Color(0.05, 0.06, 0.08, 0.78)
	est.set_corner_radius_all(8)
	est.content_margin_left = 16
	est.content_margin_right = 16
	est.content_margin_top = 6
	est.content_margin_bottom = 6
	est.border_width_left = 8
	_caja_linea.add_theme_stylebox_override("panel", est)
	_caja_linea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_linea = _etiqueta(_caja_linea, Color(1, 1, 1))
	_ui_raiz.add_child(_caja_linea)
	_proxima = _etiqueta(_ui_raiz, Color(0.98, 0.9, 0.55))
	_cargando = _etiqueta(_ui_raiz, Color(0.75, 0.78, 0.82))
	_barra_fondo = ColorRect.new()
	_barra_fondo.color = Color(0, 0, 0, 0.55)
	_barra_fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_raiz.add_child(_barra_fondo)
	_barra = ColorRect.new()
	_barra.color = Color(0.98, 0.85, 0.4)
	_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra_fondo.add_child(_barra)
	_puntos = Control.new()
	_puntos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_puntos.draw.connect(_dibujar_puntos)
	_ui_raiz.add_child(_puntos)
	for n in [_caja_linea, _proxima, _cargando, _barra_fondo, _puntos]:
		n.visible = false


func _pintar_avance() -> void:
	if _paradas.is_empty():
		_proxima.text = ""
	else:
		var n := _paradas.size() - 1
		var i := mini(n, int(floor(_avance * n)) + 1)
		_proxima.text = ("Próxima estación: %s" % _paradas[i]) if _avance < 0.999 else ("Llegando a %s" % _paradas[n])
	_barra.size = Vector2(_barra_fondo.size.x * _avance, _barra_fondo.size.y)
	_puntos.queue_redraw()
	_ajustar_textos()


func _dibujar_puntos() -> void:
	var n := _paradas.size()
	if n < 2:
		return
	var w := _barra_fondo.size.x
	var y := _barra_fondo.position.y + _barra_fondo.size.y * 0.5 - _puntos.position.y
	var x0 := _barra_fondo.position.x - _puntos.position.x
	var r := maxf(3.0, _barra_fondo.size.y * 0.9)
	for i in n:
		var k := float(i) / float(n - 1)
		var c := Color(0.98, 0.85, 0.4) if k <= _avance + 0.001 else Color(0.8, 0.82, 0.86)
		_puntos.draw_circle(Vector2(x0 + w * k, y), r, Color(0.05, 0.05, 0.06))
		_puntos.draw_circle(Vector2(x0 + w * k, y), r * 0.7, c)


func _ajustar() -> void:
	_ajustar_textos()
	if _vista:
		_vista.size = get_viewport().get_visible_rect().size


func _ajustar_textos() -> void:
	if config == null:
		return
	var tam := get_viewport().get_visible_rect().size
	var t := maxi(16, int(tam.y * config.letra_viaje))
	_linea.add_theme_font_size_override("font_size", t)
	_proxima.add_theme_font_size_override("font_size", int(t * 1.1))
	_cargando.add_theme_font_size_override("font_size", int(t * 0.7))
	_llegada.add_theme_font_size_override("font_size", int(t * 1.7))
	_caja_linea.reset_size()
	_caja_linea.position = Vector2(tam.y * 0.04, tam.y * 0.05)
	_barra_fondo.position = Vector2(tam.x * 0.12, tam.y * 0.9)
	_barra_fondo.size = Vector2(tam.x * 0.76, maxf(4.0, tam.y * 0.008))
	_barra.size = Vector2(_barra_fondo.size.x * _avance, _barra_fondo.size.y)
	_puntos.position = Vector2.ZERO
	_puntos.size = tam
	_proxima.reset_size()
	_proxima.position = Vector2((tam.x - _proxima.size.x) * 0.5, tam.y * 0.8)
	_cargando.reset_size()
	_cargando.position = Vector2(tam.x - _cargando.size.x - tam.y * 0.04, tam.y * 0.05)
	_llegada.reset_size()
	_llegada.position = Vector2((tam.x - _llegada.size.x) * 0.5, tam.y * 0.3)
