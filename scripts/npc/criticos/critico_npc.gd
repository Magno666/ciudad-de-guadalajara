class_name CriticoNPC
extends Node3D
## CRÍTICO, MOLESTO o CRÍTICO MAYOR realista (propuesta de la fase 1, ver
## docs/criticos.md): cuerpo de MakeHuman (CC0) con prendas propias
## (herramientas/makehuman/extras_criticos.py) y animaciones de la UAL de
## Quaternius (CC0) retocadas por código (preparar_criticos.gd).
## Solo es visual: no tiene física ni IA. Con `seguir_movimiento` (lo usan las
## misiones) ella sola ve hacia donde se mueve, escoge parada/caminar/correr y
## ajusta la velocidad de la animación a la de su nodo. Si no, quien la
## controle pone `caminando`.
## Crear por nombre (ConfigMisiones.critico_nombres): CriticoNPC.crear("MOLESTO").

const ESCENAS := {
	"CRÍTICO": "res://escenas/npc/criticos/critico.tscn",
	"MOLESTO": "res://escenas/npc/criticos/molesto.tscn",
	"CRÍTICO MAYOR": "res://escenas/npc/criticos/critico_mayor.tscn",
}
## Costo: 1 malla con piel (1 draw call + sombra cerca), AnimationPlayer con
## LOD (cada cuadro cerca, cada N lejos, congelada más lejos).

@export var config: ConfigCritico
@export var caminando := true:
	set(v):
		caminando = v
		if is_node_ready():
			_poner_anim()
## 0..1: de noche sube la luz del celular / del aro (y prende la luz chica).
@export_range(0, 1) var noche: float = 0.0:
	set(v):
		noche = v
		if _mat:
			_mat.set_shader_parameter("noche", noche)
		_revisar_luz()
## Fase inicial de la animación (s); < 0 = al azar.
@export var fase: float = -1.0
## Seguir el movimiento del nodo (orientación y animación).
@export var seguir_movimiento := false
## Tomar `noche` del Cielo del mundo (si hay).
@export var seguir_cielo := true

var esqueleto: Skeleton3D
var malla: MeshInstance3D
var anim: AnimationPlayer
var _mat: ShaderMaterial
var _luz: OmniLight3D
var _lod_t := 0.0
var _cada := 1
var _cuenta := 0
var _acum := 0.0
var _congelado := false
var _dist := 0.0
var _antes := Vector3.INF
var _vel := 0.0
var _anim_ahora := ""
var _cielo: Node


## La critico del nombre (mayúsculas, como en el letrero) o null si no hay.
static func crear(nombre: String) -> CriticoNPC:
	var args := OS.get_cmdline_user_args()
	if args.has("--criticos-medir"):
		_medidor()
	if args.has("--sin-criticos"):
		return null
	var ruta: String = ESCENAS.get(nombre.strip_edges().to_upper(), "")
	if ruta == "" or not ResourceLoader.exists(ruta):
		return null
	var l: CriticoNPC = (load(ruta) as PackedScene).instantiate()
	l.seguir_movimiento = true
	return l


static func _medidor() -> void:
	var raiz := (Engine.get_main_loop() as SceneTree).root
	if raiz.get_node_or_null("MedidorCríticos") == null:
		var m := Node.new()
		m.name = "MedidorCríticos"
		m.set_script(load("res://scripts/npc/criticos/medidor_criticos.gd"))
		raiz.add_child.call_deferred(m)


## Estatura en el juego (m).
func alto() -> float:
	var base: Node3D = get_node_or_null("CuerpoBase")
	if base == null or not base.has_meta("altura"):
		return config.altura if config.altura > 0.0 else 1.75
	return float(base.get_meta("altura")) * base.scale.y


func _ready() -> void:
	add_to_group("criticos")
	var base: Node3D = (load("res://recursos/personajes/cuerpo_%s.scn" % config.variante) as PackedScene).instantiate()
	base.name = "CuerpoBase"
	add_child(base)
	esqueleto = base.get_node("Esqueleto")
	malla = esqueleto.get_node("Malla")
	if config.altura > 0.0 and base.has_meta("altura"):
		base.scale = Vector3.ONE * (config.altura / float(base.get_meta("altura")))
	_mat = ShaderMaterial.new()
	_mat.shader = config.shader
	_mat.set_shader_parameter("atlas", load("res://recursos/personajes/cuerpo_%s_atlas.png" % config.variante))
	_mat.set_shader_parameter("ruido", config.ruido)
	for k in ["lum_piel", "lum_pelo", "lum_arriba", "ojos"]:
		if base.has_meta(k):
			_mat.set_shader_parameter(k, base.get_meta(k))
	for k in config.parametros:
		_mat.set_shader_parameter(k, config.parametros[k])
	_mat.set_shader_parameter("noche", noche)
	malla.material_override = _mat
	malla.visibility_range_end = config.fin_visible
	anim = AnimationPlayer.new()
	anim.name = "Anim"
	add_child(anim)
	anim.root_node = anim.get_path_to(base)
	anim.add_animation_library("", config.animaciones)
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_poner_anim()
	var largo := anim.current_animation_length
	anim.seek(randf() * largo if fase < 0.0 else fmod(fase, maxf(largo, 0.01)), true)
	if config.luz_energia > 0.0:
		var ba := BoneAttachment3D.new()
		ba.bone_name = config.luz_hueso
		esqueleto.add_child(ba)
		_luz = OmniLight3D.new()
		_luz.position = config.luz_posicion
		_luz.light_color = config.luz_color
		_luz.omni_range = config.luz_rango
		_luz.shadow_enabled = false
		ba.add_child(_luz)
		_revisar_luz()
	_lod_t = randf() * config.revisar_lod
	_cuenta = randi() % 4
	if seguir_cielo and get_tree().current_scene:
		_cielo = get_tree().current_scene.get_node_or_null("Cielo")


func _poner_anim() -> void:
	_cambiar(config.anim_caminar if caminando else config.anim_parada, config.vel_caminar if caminando else config.vel_parada)


func _cambiar(nombre: String, escala: float) -> void:
	if nombre != _anim_ahora:
		_anim_ahora = nombre
		anim.play(nombre, 0.25)
	anim.speed_scale = escala


## Orientación y animación según cómo se mueve el nodo.
func _seguir(delta: float) -> void:
	var p := global_position
	if _antes != Vector3.INF and delta > 0.0:
		var d := Vector3(p.x - _antes.x, 0.0, p.z - _antes.z)
		_vel = lerpf(_vel, d.length() / delta, minf(1.0, delta * 8.0))
		if d.length() > 0.0005:
			global_rotation.y = lerp_angle(global_rotation.y, atan2(d.x, d.z), minf(1.0, delta * 10.0))
	_antes = p
	if _vel < 0.15:
		_cambiar(config.anim_parada, config.vel_parada)
	elif config.anim_correr != "" and _vel > config.umbral_correr:
		_cambiar(config.anim_correr, clampf(_vel / config.paso_correr, config.escala_min, config.escala_max))
	else:
		_cambiar(config.anim_caminar, clampf(_vel / config.paso, config.escala_min, config.escala_max))


func _revisar_luz() -> void:
	if _luz:
		_luz.light_energy = config.luz_energia * noche
		_luz.visible = noche > 0.05 and _dist < config.luz_hasta


func _process(delta: float) -> void:
	_lod_t -= delta
	if _lod_t <= 0.0:
		_lod_t = config.revisar_lod
		_lod()
		if _cielo and _cielo.has_method("noche"):
			var n: float = _cielo.noche()
			if absf(n - noche) > 0.01:
				noche = n
	if seguir_movimiento:
		_seguir(delta)
	if _congelado:
		return
	_acum += delta
	_cuenta += 1
	if _cuenta % _cada == 0:
		anim.advance(_acum)
		_acum = 0.0


func _lod() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_dist = cam.global_position.distance_to(global_position)
	_cada = 1 if _dist < config.lod_cerca else (config.cuadros_medio if _dist < config.lod_medio else config.cuadros_lejos)
	_congelado = _dist > config.lod_lejos
	malla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _dist < config.fin_sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_revisar_luz()
