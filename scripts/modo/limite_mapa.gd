class_name LimiteMapa
extends CanvasLayer
## Límite suave del mapa en la VERSIÓN PÚBLICA (feature "publico" o
## --simular-publico): círculo de ConfigLimiteMapa.radio_m alrededor de la
## Catedral (recursos/modos/limite_publico.tres). Lo crea Mundo.
## - Cerca del borde: aviso en pantalla. Al pasarlo, regresa al jugador (o a
##   su carro, frenándolo) al borde y dice «FIN DEL MAPA PÚBLICO».
## - Ciudad no pide cuadros fuera (Ciudad.limitar_a_circulo) y el Tren Ligero
##   deshabilita las estaciones de afuera (grupo "limite_mapa": dentro()).

const RUTA := "res://recursos/modos/limite_publico.tres"

var config: ConfigLimiteMapa
var ciudad: Ciudad
var jugador: Jugador
## Veces que regresó al jugador (pruebas).
var rebotes := 0

var _aviso: Label
var _aviso_t := 0.0


static func es_publico() -> bool:
	if OS.has_feature("publico"):
		return true
	var arbol := Engine.get_main_loop() as SceneTree
	var modo := arbol.root.get_node_or_null("Modo") if arbol else null
	return modo != null and modo.es_publico()


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("limite_mapa")
	if config == null:
		config = load(RUTA)
	_aviso = Label.new()
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aviso.grow_vertical = Control.GROW_DIRECTION_BOTH
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_color_override("font_color", config.color)
	_aviso.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_aviso.visible = false
	add_child(_aviso)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limite-prueba="):
			var prueba := Node.new()
			prueba.name = "PruebaLimite"
			prueba.set_script(load("res://scripts/pruebas/prueba_limite_publico.gd"))
			add_child(prueba)


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := maxi(14, int(alto * config.letra))
	_aviso.add_theme_font_size_override("font_size", t)
	_aviso.add_theme_constant_override("outline_size", maxi(3, t / 5))
	_aviso.offset_top = -alto * 0.22
	_aviso.offset_bottom = -alto * 0.22


## ¿El punto real (x, z) está dentro del mapa público?
func dentro(xz: Vector2) -> bool:
	return xz.distance_to(config.centro_xz) <= config.radio_m


func _physics_process(delta: float) -> void:
	if ciudad == null or not is_instance_valid(jugador):
		return
	var cuerpo: Node3D = jugador.carro if is_instance_valid(jugador.carro) else jugador
	if not cuerpo.is_inside_tree():
		return
	var real := ciudad.a_real(cuerpo.global_position)
	var d := Vector2(real.x, real.z) - config.centro_xz
	var dist := d.length()
	# viajando en el Tren Ligero el jugador va apagado y sin carro: no se toca
	var en_tren := jugador.carro == null and jugador.process_mode == Node.PROCESS_MODE_DISABLED
	if dist > config.radio_m and not en_tren:
		var dir := d / dist
		var meta := config.centro_xz + dir * (config.radio_m - config.rebote_m)
		var mover := Vector3(meta.x - real.x, 0.0, meta.y - real.z)
		var nueva := cuerpo.global_position + mover
		nueva.y = maxf(nueva.y, ciudad.altura_escena(nueva) + 0.3)
		cuerpo.global_position = nueva
		var hacia_fuera := Vector3(dir.x, 0.0, dir.y)
		if cuerpo is RigidBody3D:
			var v := (cuerpo as RigidBody3D).linear_velocity
			(cuerpo as RigidBody3D).linear_velocity = v - hacia_fuera * maxf(v.dot(hacia_fuera), 0.0) * 1.5
		elif cuerpo is CharacterBody3D:
			var v2 := (cuerpo as CharacterBody3D).velocity
			(cuerpo as CharacterBody3D).velocity = v2 - hacia_fuera * maxf(v2.dot(hacia_fuera), 0.0)
		rebotes += 1
		_mostrar(config.texto_fin, 2.5)
	elif dist > config.radio_m - config.margen_aviso_m:
		_mostrar(config.texto_aviso, 0.5)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_aviso.modulate.a = clampf(_aviso_t * 2.0, 0.0, 1.0)
		if _aviso_t <= 0.0:
			_aviso.visible = false


func _mostrar(texto: String, segundos: float) -> void:
	if _aviso.text != texto or not _aviso.visible:
		_aviso.text = texto
	_aviso.visible = true
	_aviso_t = maxf(_aviso_t, segundos)
