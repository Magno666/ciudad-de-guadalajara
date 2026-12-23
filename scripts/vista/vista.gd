class_name Vista
extends Node
## Calidad / distancia de vista (nodo «Vista» de Mundo.tscn). Aplica un preset
## ConfigVista (recursos/config_vista_*.tres) a: cuadros que se cargan (Ciudad),
## neblina (Ambiente), cámara (far), mobiliario (visibility_range de Mob_*),
## sombras (Sol), resolución 3D y silueta lejana.
## Al arrancar: lo guardado en user://opciones.cfg; si no hay, celular (también
## la web en Android/iOS, ver scripts/celular/perfil_celular.gd) → «celular», PC → media. Se cambia en caliente con aplicar_preset() (menú de opciones).
## Pruebas: godot res://escenas/Mundo.tscn -- --vista=alta  (fuerza un preset sin guardarlo)

signal preset_cambiado(preset: ConfigVista)

const RUTA_OPCIONES := "user://opciones.cfg"

@export var presets: Array[ConfigVista] = []
@export var preset_android: String = "baja"
@export var preset_pc: String = "media"
@export var ciudad: Ciudad
@export var silueta: Silueta
@export var ambiente: WorldEnvironment
@export var sol: DirectionalLight3D

var actual: ConfigVista
var _auto: CalidadAuto


func _ready() -> void:
	ciudad.cuadro_cargado.connect(_ajustar_mobiliario)
	# En el cel (también la web de Android/iOS) se agrega el preset «celular».
	if PerfilCelular.activo() and not presets.has(PerfilCelular.config().vista):
		presets.push_front(PerfilCelular.config().vista)
	var nombre := _nombre_inicial()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--vista="):
			nombre = arg.trim_prefix("--vista=")
	_aplicar(_buscar(nombre))
	# Sin calidad elegida por el jugador (ni pruebas): baja sola si va lento.
	if OS.get_cmdline_user_args().is_empty() and not _hay_eleccion_guardada() \
			and CalidadAuto.CONFIG.activa:
		_auto = CalidadAuto.new()
		_auto.name = "CalidadAuto"
		_auto.vista = self
		add_child(_auto)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--foto_vista="):
			var prueba := Node.new()
			prueba.set_script(load("res://scripts/vista/prueba_vista.gd"))
			prueba.set("ciudad", ciudad)
			prueba.set("silueta", silueta)
			prueba.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(prueba)


func _process(_delta: float) -> void:
	# La cámara activa cambia (a pie / en carro): se le pone el far del preset.
	var cam := get_viewport().get_camera_3d()
	if cam and actual and not is_equal_approx(cam.far, actual.camara_far_m):
		cam.far = actual.camara_far_m


## Cambia la calidad y la guarda en user://opciones.cfg.
func aplicar_preset(nombre: String) -> void:
	var p := _buscar(nombre)
	_aplicar(p)
	if _auto:  # lo que elige el jugador manda: ya no se baja sola
		_auto.queue_free()
		_auto = null
	var cfg := ConfigFile.new()
	cfg.load(RUTA_OPCIONES)
	cfg.set_value("vista", "calidad", p.nombre)
	cfg.save(RUTA_OPCIONES)


## La usa la calidad automática: aplica sin guardar en user://opciones.cfg.
func aplicar_sin_guardar(nombre: String) -> void:
	_aplicar(_buscar(nombre))


func _hay_eleccion_guardada() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(RUTA_OPCIONES) == OK and cfg.has_section_key("vista", "calidad")


func _nombre_inicial() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(RUTA_OPCIONES) == OK and cfg.has_section_key("vista", "calidad"):
		return str(cfg.get_value("vista", "calidad"))
	if PerfilCelular.activo():
		return PerfilCelular.config().vista.nombre
	return preset_android if OS.has_feature("android") or OS.has_feature("mobile") else preset_pc


func _buscar(nombre: String) -> ConfigVista:
	for p in presets:
		if p.nombre == nombre:
			return p
	for p in presets:
		if p.nombre == preset_pc:
			return p
	return presets[0]


func _aplicar(p: ConfigVista) -> void:
	actual = p
	ciudad.fijar_radios(p.radio_carga_cuadros, p.radio_descarga_cuadros)
	sol.shadow_enabled = p.sombras
	sol.directional_shadow_max_distance = p.sombras_distancia_m
	sol.directional_shadow_mode = p.sombras_modo
	if p.sombras_modo == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS:
		sol.directional_shadow_split_1 = p.sombras_division_1
	RenderingServer.directional_shadow_atlas_set_size(p.sombras_tamano,
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits", true))
	get_viewport().scaling_3d_scale = p.escala_3d
	var cam := get_viewport().get_camera_3d()
	if cam:
		cam.far = p.camara_far_m
	for k in ciudad.cuadros_actuales():
		_ajustar_mobiliario(k, ciudad.cuadros_actuales()[k])
	if silueta:
		silueta.configurar(p.silueta, p.silueta_radio_m, p.silueta_detalle_m)
	var con_silueta := silueta != null and silueta.activa
	var amb := ambiente.environment
	amb.fog_depth_begin = p.niebla_inicio_m
	amb.fog_depth_end = p.niebla_fin_m if con_silueta else p.niebla_fin_sin_silueta_m
	amb.fog_depth_curve = p.niebla_curva if con_silueta else 1.0
	amb.fog_density = p.niebla_densidad if con_silueta else 1.0
	preset_cambiado.emit(p)


## Mob_* traen su distancia de dibujo del generador; se guarda la original en
## una meta para poder cambiar el factor las veces que sea.
func _ajustar_mobiliario(_k: Vector2i, nodo: Node3D) -> void:
	if actual == null:
		return
	for hijo in nodo.get_children():
		if hijo is GeometryInstance3D and hijo.name.begins_with("Mob_"):
			var g := hijo as GeometryInstance3D
			if not g.has_meta("rango_base"):
				g.set_meta("rango_base", g.visibility_range_end)
			g.visibility_range_end = float(g.get_meta("rango_base")) * actual.factor_mobiliario
