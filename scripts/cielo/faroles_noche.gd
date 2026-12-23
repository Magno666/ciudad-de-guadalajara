class_name FarolesNoche
extends Node3D
## Faroles encendidos de noche (lo crea scripts/cielo/cielo.gd).
## - Brillo en la cabeza de cada farol (Mob_poste de los cuadros cargados; el
##   shader los desvanece hacia `farol_brillo_radio_m`) y un charco de luz en el
##   piso: dos MultiMesh aditivas (recursos/cielo/farol_brillo.gdshader) = 2 draw calls.
## - Unas cuantas OmniLight3D sin sombra en los faroles más cercanos a la cámara,
##   para que el jugador, los carros y las paredes de junto sí se iluminen.
## Se rearma solo al cargar/descargar cuadros y al recentrar el origen. De día
## todo está apagado (visible = false, 0 costo).

const SHADER := preload("res://recursos/cielo/farol_brillo.gdshader")

var ciudad: Ciudad
var config: ConfigCielo

var _cabezas: MultiMeshInstance3D
var _charcos: MultiMeshInstance3D
var _mat_cabeza: ShaderMaterial
var _mat_charco: ShaderMaterial
var _luces: Array[OmniLight3D] = []
var _sucio := true
var _puntos := PackedVector3Array()   ## bases de los faroles cercanos (coords. de escena)
var _reloj_luces := 0.0
var fuerza := 0.0
var instancias := 0   ## medición


func _ready() -> void:
	top_level = true
	_mat_cabeza = ShaderMaterial.new()
	_mat_cabeza.shader = SHADER
	_mat_charco = ShaderMaterial.new()
	_mat_charco.shader = SHADER
	_mat_charco.set_shader_parameter("piso", true)
	for m in [_mat_cabeza, _mat_charco]:
		m.set_shader_parameter("color", config.farol_color)
		m.set_shader_parameter("lejos_m", config.farol_brillo_radio_m)
	_mat_cabeza.set_shader_parameter("tam", config.farol_brillo_tam_m)
	_mat_charco.set_shader_parameter("tam", config.luz_farol_rango_m * 0.5)
	_cabezas = _multimesh("Cabezas", _mat_cabeza)
	_charcos = _multimesh("Charcos", _mat_charco)
	for i in config.luces_farol:
		var l := OmniLight3D.new()
		l.name = "Luz%d" % i
		l.light_color = config.farol_color
		l.omni_range = config.luz_farol_rango_m
		l.light_energy = config.luz_farol_energia
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		l.light_specular = 0.3
		l.visible = false
		add_child(l)
		_luces.append(l)
	ciudad.cuadro_cargado.connect(func(_k: Vector2i, _n: Node3D) -> void: _sucio = true)
	ciudad.cuadro_descargado.connect(func(_k: Vector2i) -> void: _sucio = true)
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _sucio = true)
	add_to_group("mobiliario_cambiado")   # ArbolesOsm esconde postes que caen en la calle
	visible = false


func _multimesh(nombre: String, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nombre
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# el shader mueve los vértices: que nunca se recorte por la caja
	mmi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(mmi)
	return mmi


## n = 0 (día) .. 1 (noche). neblina = 0..1 (lluvia: halos más grandes).
func fijar(n: float, neblina: float) -> void:
	fuerza = n
	var prendido := n > 0.02
	if prendido != visible:
		visible = prendido
		_sucio = true
	if not prendido:
		return
	_mat_cabeza.set_shader_parameter("fuerza", n)
	_mat_charco.set_shader_parameter("fuerza", n)
	_mat_cabeza.set_shader_parameter("neblina", neblina)
	for l in _luces:
		l.light_energy = config.luz_farol_energia * n


func _process(delta: float) -> void:
	if not visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	if _sucio:
		_rearmar(p)
	_reloj_luces -= delta
	if _reloj_luces <= 0.0:
		_reloj_luces = 0.4
		_acomodar_luces(p)


func _rearmar(cam: Vector3) -> void:
	_sucio = false
	_puntos = PackedVector3Array()
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		var nodo: Node3D = actuales[k]
		if not is_instance_valid(nodo) or not nodo.is_inside_tree():
			continue
		var mmi := nodo.get_node_or_null("Mob_poste") as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var xf := mmi.global_transform
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			if absf(t.basis.determinant()) < 1e-6:
				continue  # escondido (en la calle: MobiliarioArroyo)
			_puntos.append(xf * t.origin)
	instancias = _puntos.size()
	for par in [[_cabezas, config.farol_altura_m], [_charcos, 0.06]]:
		var mm := (par[0] as MultiMeshInstance3D).multimesh
		mm.instance_count = _puntos.size()
		for i in _puntos.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _puntos[i] + Vector3.UP * float(par[1])))
	_acomodar_luces(cam)


## Las OmniLight van a los faroles más cercanos a la cámara.
func _acomodar_luces(cam: Vector3) -> void:
	if _luces.is_empty():
		return
	var cerca: Array = []
	var lim := config.luz_farol_rango_m * 4.0
	for b in _puntos:
		var d := Vector2(b.x - cam.x, b.z - cam.z).length_squared()
		if d < lim * lim:
			cerca.append([d, b])
	cerca.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _luces.size():
		var l := _luces[i]
		l.visible = i < cerca.size()
		if l.visible:
			l.global_position = (cerca[i][1] as Vector3) + Vector3.UP * (config.farol_altura_m - 0.3)


## ArbolesOsm escondió postes del cuadro k (caían en el arroyo): rehacer.
func mobiliario_cambiado(_k: Vector2i) -> void:
	_sucio = true
