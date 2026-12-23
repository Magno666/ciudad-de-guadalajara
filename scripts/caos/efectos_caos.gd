class_name EfectosCaos
extends RefCounted
## Efectos del caos, baratos para GL Compatibility: fuego de carro
## (CPUParticles3D), explosión (bola que crece y se apaga, ráfaga de fuego,
## humo, esquirlas y una OmniLight sin sombra de unas décimas) y el cascarón
## chamuscado (material negro encima de todo el carro). Las partículas son
## CPUParticles3D con tope fijo (config), sin sombras, mezcla aditiva el fuego.

static var _bolita: GradientTexture2D
static var _mat_fuego: StandardMaterial3D
static var _mat_humo: StandardMaterial3D
static var _mat_esquirla: StandardMaterial3D
static var _mat_cascaron: StandardMaterial3D
static var _quad: QuadMesh
static var _quad_humo: QuadMesh
static var _caja: BoxMesh
static var _esfera: SphereMesh
static var _rampa_fuego: Gradient
static var _luces := 0  ## flashes vivos (tope: config.max_luces)
static var _rampa_bola: Gradient
static var _rampa_humo: Gradient
static var _curva_crece: Curve


static func limpiar() -> void:
	_bolita = null
	_mat_fuego = null
	_mat_humo = null
	_mat_esquirla = null
	_mat_cascaron = null
	_quad = null
	_quad_humo = null
	_caja = null
	_esfera = null
	_rampa_fuego = null
	_rampa_bola = null
	_rampa_humo = null
	_curva_crece = null


static func _preparar() -> void:
	if _mat_fuego:
		return
	_bolita = GradientTexture2D.new()
	_bolita.width = 32
	_bolita.height = 32
	_bolita.fill = GradientTexture2D.FILL_RADIAL
	_bolita.fill_from = Vector2(0.5, 0.5)
	_bolita.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_bolita.gradient = g
	_mat_fuego = StandardMaterial3D.new()
	_mat_fuego.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fuego.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_fuego.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_fuego.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat_fuego.vertex_color_use_as_albedo = true
	_mat_fuego.albedo_texture = _bolita
	_mat_humo = _mat_fuego.duplicate()
	_mat_humo.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_mat_esquirla = StandardMaterial3D.new()
	_mat_esquirla.albedo_color = Color(0.09, 0.08, 0.07)
	_mat_esquirla.roughness = 1.0
	_mat_cascaron = StandardMaterial3D.new()
	_mat_cascaron.albedo_color = Color(0.07, 0.06, 0.055)
	_mat_cascaron.roughness = 1.0
	_quad = QuadMesh.new()
	_quad.size = Vector2(1.3, 1.3)
	_quad.material = _mat_fuego
	_quad_humo = QuadMesh.new()
	_quad_humo.size = Vector2(1.4, 1.4)
	_quad_humo.material = _mat_humo
	_caja = BoxMesh.new()
	_caja.size = Vector3(0.22, 0.06, 0.16)
	_caja.material = _mat_esquirla
	_esfera = SphereMesh.new()
	_esfera.radius = 0.5
	_esfera.height = 1.0
	_esfera.radial_segments = 14
	_esfera.rings = 7
	_rampa_fuego = Gradient.new()
	_rampa_fuego.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	_rampa_fuego.colors = PackedColorArray([Color(1.0, 0.85, 0.4, 0.9), Color(1.0, 0.5, 0.12, 0.8),
		Color(0.75, 0.18, 0.05, 0.45), Color(0.2, 0.05, 0.02, 0.0)])
	_rampa_bola = Gradient.new()
	_rampa_bola.offsets = PackedFloat32Array([0.0, 0.15, 0.45, 1.0])
	_rampa_bola.colors = PackedColorArray([Color(1.0, 0.97, 0.8, 1.0), Color(1.0, 0.7, 0.25, 0.95),
		Color(0.9, 0.3, 0.07, 0.6), Color(0.25, 0.08, 0.03, 0.0)])
	_rampa_humo = Gradient.new()
	_rampa_humo.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	_rampa_humo.colors = PackedColorArray([Color(0.1, 0.09, 0.08, 0.0), Color(0.12, 0.11, 0.1, 0.75),
		Color(0.25, 0.24, 0.23, 0.0)])
	_curva_crece = Curve.new()
	_curva_crece.add_point(Vector2(0, 0.35))
	_curva_crece.add_point(Vector2(1, 1.0))


static func _borrar_en(n: Node, seg: float) -> void:
	n.get_tree().create_timer(seg, false).timeout.connect(n.queue_free)


static func _particulas(cantidad: int, vida: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(cantidad, 1)
	p.lifetime = vida
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Fuego del cofre de un carro descompuesto (uno por carro).
static func fuego(c: Node3D, pos_local: Vector3, cantidad: int) -> CPUParticles3D:
	_preparar()
	var f := c.get_node_or_null("FuegoCaos") as CPUParticles3D
	if f:
		return f
	f = _particulas(cantidad, 0.9)
	f.name = "FuegoCaos"
	f.mesh = _quad
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = Vector3(0.45, 0.1, 0.35)
	f.direction = Vector3.UP
	f.spread = 12.0
	f.gravity = Vector3(0, 2.5, 0)
	f.initial_velocity_min = 0.6
	f.initial_velocity_max = 1.6
	f.scale_amount_min = 0.7
	f.scale_amount_max = 1.3
	var curva := Curve.new()
	curva.add_point(Vector2(0, 1.0))
	curva.add_point(Vector2(1, 0.3))
	f.scale_amount_curve = curva
	f.color_ramp = _rampa_fuego
	c.add_child(f)
	f.position = pos_local
	f.emitting = true
	return f


## Explosión en `pos` (global). `potencia` escala tamaños. Devuelve la raíz
## (se borra sola).
static func explosion(padre: Node, pos: Vector3, cfg: ConfigCaos, potencia := 1.0) -> Node3D:
	_preparar()
	var raiz := Node3D.new()
	raiz.name = "Explosion"
	padre.add_child(raiz)
	raiz.global_position = pos
	# bola de fuego: esfera aditiva que crece y se apaga
	var bola := MeshInstance3D.new()
	bola.mesh = _esfera
	bola.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mb.albedo_color = Color(1.0, 0.72, 0.3, 1.0)
	bola.material_override = mb
	raiz.add_child(bola)
	bola.scale = Vector3.ONE * 0.6
	var r := cfg.bola_radio * potencia * 2.0
	var tw := bola.create_tween().set_parallel(true)
	tw.tween_property(bola, "scale", Vector3(r, r * 0.8, r), cfg.bola_segundos).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(mb, "albedo_color", Color(0.6, 0.15, 0.03, 0.0), cfg.bola_segundos).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# ráfaga de fuego
	var f := _particulas(cfg.particulas_bola, 0.85)
	f.one_shot = true
	f.explosiveness = 0.92
	f.mesh = _quad
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.8 * potencia
	f.direction = Vector3.UP
	f.spread = 180.0
	f.gravity = Vector3(0, 3.0, 0)
	f.initial_velocity_min = 4.0 * potencia
	f.initial_velocity_max = 11.0 * potencia
	f.damping_min = 6.0
	f.damping_max = 10.0
	f.scale_amount_min = 2.0 * potencia
	f.scale_amount_max = 3.6 * potencia
	f.scale_amount_curve = _curva_crece
	f.color_ramp = _rampa_bola
	raiz.add_child(f)
	f.emitting = true
	# humo negro que sube
	var h := _particulas(cfg.particulas_humo_explosion, 3.2)
	h.one_shot = true
	h.explosiveness = 0.55
	h.mesh = _quad_humo
	h.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	h.emission_sphere_radius = 1.2 * potencia
	h.direction = Vector3.UP
	h.spread = 40.0
	h.gravity = Vector3(0, 1.6, 0)
	h.initial_velocity_min = 1.5
	h.initial_velocity_max = 4.0
	h.damping_min = 0.5
	h.damping_max = 1.0
	h.scale_amount_min = 2.4 * potencia
	h.scale_amount_max = 4.0 * potencia
	h.scale_amount_curve = _curva_crece
	h.color_ramp = _rampa_humo
	raiz.add_child(h)
	h.emitting = true
	# esquirlas negras que caen
	if cfg.particulas_esquirlas > 0:
		var e := _particulas(cfg.particulas_esquirlas, 1.5)
		e.one_shot = true
		e.explosiveness = 1.0
		e.mesh = _caja
		e.direction = Vector3.UP
		e.spread = 70.0
		e.gravity = Vector3(0, -14.0, 0)
		e.initial_velocity_min = 6.0
		e.initial_velocity_max = 13.0
		e.angular_velocity_min = -400.0
		e.angular_velocity_max = 400.0
		e.particle_flag_align_y = false
		e.scale_amount_min = 0.6
		e.scale_amount_max = 1.6
		raiz.add_child(e)
		e.emitting = true
	# flash: OmniLight sin sombra unas décimas
	if cfg.luz_segundos > 0.0 and _luces < cfg.max_luces:
		_luces += 1
		var l := OmniLight3D.new()
		l.tree_exiting.connect(func(): _luces -= 1)
		l.light_color = Color(1.0, 0.62, 0.28)
		l.light_energy = cfg.luz_energia * potencia
		l.omni_range = cfg.luz_rango * potencia
		l.shadow_enabled = false
		raiz.add_child(l)
		l.position = Vector3.UP * 1.5
		var tl := l.create_tween()
		tl.tween_property(l, "light_energy", 0.0, cfg.luz_segundos).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tl.tween_callback(l.queue_free)
	_borrar_en(raiz, 3.6)
	return raiz


## Cascarón chamuscado: todo el carro (carrocería, llantas, vidrios) en negro
## mate. Un solo material compartido.
static func chamuscar(c: Node, color: Color) -> void:
	_preparar()
	_mat_cascaron.albedo_color = color
	_chamuscar(c)


static func _chamuscar(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = _mat_cascaron
	for h in n.get_children():
		_chamuscar(h)
