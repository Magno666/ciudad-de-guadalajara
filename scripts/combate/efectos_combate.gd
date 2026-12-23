class_name EfectosCombate
extends RefCounted
## Efectos visuales cortos del combate, baratos para GL Compatibility: trazador
## (caja estirada sin luz), fogonazo (esfera + OmniLight sin sombra unos
## cuadros), chispa del impacto y humo de carro (CPUParticles3D). Viven unas
## centésimas y se borran solos.

static var _mat_trazador: StandardMaterial3D
static var _mat_fuego: StandardMaterial3D
static var _mat_chispa: StandardMaterial3D
static var _caja: BoxMesh
static var _esfera: SphereMesh


## Suelta los materiales compartidos (al salir del juego, para no dejar
## recursos vivos).
static func limpiar() -> void:
	_mat_trazador = null
	_mat_fuego = null
	_mat_chispa = null
	_caja = null
	_esfera = null


static func _materiales() -> void:
	if _mat_trazador:
		return
	_mat_trazador = _sin_luz(Color(1.0, 0.92, 0.55, 0.85))
	_mat_fuego = _sin_luz(Color(1.0, 0.75, 0.3, 0.95))
	_mat_chispa = _sin_luz(Color(1.0, 0.95, 0.7, 1.0))
	_caja = BoxMesh.new()
	_caja.size = Vector3(1, 1, 1)
	_esfera = SphereMesh.new()
	_esfera.radius = 0.5
	_esfera.height = 1.0
	_esfera.radial_segments = 8
	_esfera.rings = 4


static func _sin_luz(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _borrar_en(n: Node, seg: float) -> void:
	n.get_tree().create_timer(seg, false).timeout.connect(n.queue_free)


## Línea de la bala de `a` a `b`.
static func trazador(padre: Node, a: Vector3, b: Vector3, grosor := 0.018, seg := 0.06) -> void:
	_materiales()
	var largo := a.distance_to(b)
	if largo < 0.05:
		return
	var m := MeshInstance3D.new()
	m.mesh = _caja
	m.material_override = _mat_trazador
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(m)
	var z := (b - a) / largo
	var x := z.cross(Vector3.UP)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := x.cross(z)
	m.global_transform = Transform3D(Basis(x * grosor, y * grosor, z * largo), (a + b) * 0.5)
	_borrar_en(m, seg)


## Fogonazo en la boca del cañón.
static func fogonazo(padre: Node, pos: Vector3, luz := true) -> void:
	_materiales()
	var m := MeshInstance3D.new()
	m.mesh = _esfera
	m.material_override = _mat_fuego
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * randf_range(0.12, 0.18)
	_borrar_en(m, 0.05)
	if luz:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.8, 0.45)
		l.light_energy = 2.5
		l.omni_range = 5.0
		l.shadow_enabled = false
		padre.add_child(l)
		l.global_position = pos
		_borrar_en(l, 0.05)


## Chispa/polvo donde pegó la bala.
static func impacto(padre: Node, pos: Vector3) -> void:
	_materiales()
	var m := MeshInstance3D.new()
	m.mesh = _esfera
	m.material_override = _mat_chispa
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * 0.09
	_borrar_en(m, 0.08)


## Humo del cofre de un carro dañado (`fuerza` 0..1: más y más oscuro).
## Uno por carro: si ya tiene, solo lo ajusta.
static func humo_carro(c: Node3D, cofre: Vector3, fuerza: float, particulas: int) -> CPUParticles3D:
	var h := c.get_node_or_null("HumoCombate") as CPUParticles3D
	if h == null:
		h = CPUParticles3D.new()
		h.name = "HumoCombate"
		h.amount = maxi(particulas, 4)
		h.lifetime = 1.8
		h.local_coords = false
		h.direction = Vector3.UP
		h.spread = 18.0
		h.gravity = Vector3(0, 0.6, 0)
		h.initial_velocity_min = 0.6
		h.initial_velocity_max = 1.2
		h.scale_amount_min = 0.5
		h.scale_amount_max = 0.9
		var curva := Curve.new()
		curva.add_point(Vector2(0, 0.4))
		curva.add_point(Vector2(1, 1.6))
		h.scale_amount_curve = curva
		var q := QuadMesh.new()
		q.size = Vector2(0.8, 0.8)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		# bolita difusa (degradado radial) en vez de cuadros
		var bola := GradientTexture2D.new()
		bola.width = 32
		bola.height = 32
		bola.fill = GradientTexture2D.FILL_RADIAL
		bola.fill_from = Vector2(0.5, 0.5)
		bola.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		bola.gradient = g
		mat.albedo_texture = bola
		q.material = mat
		h.mesh = q
		var rampa := Gradient.new()
		rampa.set_color(0, Color(0.5, 0.5, 0.5, 0.55))
		rampa.set_color(1, Color(0.6, 0.6, 0.6, 0.0))
		h.color_ramp = rampa
		c.add_child(h)
		h.position = cofre
	var gris := lerpf(0.55, 0.12, clampf(fuerza, 0.0, 1.0))
	h.color = Color(gris, gris, gris)
	h.speed_scale = lerpf(0.7, 1.4, fuerza)
	h.emitting = true
	return h
