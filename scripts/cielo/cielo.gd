class_name Cielo
extends Node
## Hora del día, cielo y clima (nodo «Cielo» de Mundo.tscn). Ver docs/cielo.md.
## - Mueve el Sol (de noche la misma luz es la luna), colores del cielo, ambiente
##   y neblina por hora (curvas en recursos/cielo/config_cielo.tres).
## - Clima: soleado, nublado o lluvia, con transición suave; lluvia barata
##   alrededor de la cámara (recursos/cielo/lluvia.gdshader), piso mojado,
##   sonido y algún relámpago.
## - Noche: faroles (FarolesNoche), ventanas encendidas y monumentos iluminados
##   (globales de shader `karavun_*`, ver project.godot [shader_globals]).
## - Reloj del juego (HH:MM) arriba a la derecha, en la fila de la barra de vida.
##
## Pruebas: si el juego corre con argumentos (-- --captura=…, --economia-prueba=…)
## la hora se queda fija a `hora_pruebas` (12:00) y el clima soleado, para que
## las capturas salgan iguales. Se cambia con:
##   -- --hora=18.75   --clima=soleado|nublado|lluvia   --hora-corre   --dia-min=24
## Teclas de depuración (config): F7 adelanta una hora, F8 cambia el clima.

signal hora_cambiada(hora: float)
signal clima_cambiado(clima: String)

const CLIMAS := ["soleado", "nublado", "lluvia"]

@export var config: ConfigCielo
@export var ambiente: WorldEnvironment
@export var sol: DirectionalLight3D
@export var ciudad: Ciudad
@export var vista: Vista
## Material del cielo (ShaderMaterial con recursos/cielo/cielo.gdshader).
@export var material_cielo: ShaderMaterial

var hora := 9.0                 ## 0..24
var corre := true               ## el reloj avanza
var clima := "soleado"
var mojado := 0.0               ## 0..1 (piso)
## Valores del clima actual, que se acercan poco a poco a los del clima elegido.
var _actual := {}
var _meta := {}
var _horas_clima := 4.0
var _desp_nubes := Vector2.ZERO
var _titileo := 0.0
var _tiempo_lluvia := 0.0
var _relampago := 0.0
var _prox_relampago := 20.0
var _rng := RandomNumberGenerator.new()
var _sombras_vista := true
var _niebla_base := Vector2(250.0, 550.0)
var _lluvia: MultiMeshInstance3D
var _mat_lluvia: ShaderMaterial
var _sonido: AudioStreamPlayer
var _faroles: FarolesNoche
var _reloj: Label
var _capa: CanvasLayer
var _minuto_pintado := -1
var _globales := {}
var _primera_vez := true


func _ready() -> void:
	if config == null or ambiente == null or sol == null:
		set_process(false)
		return
	add_to_group("cielo")
	_rng.randomize()
	hora = config.hora_inicio
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		hora = config.hora_pruebas
		corre = false
		clima = "soleado"
		_rng.seed = 1
	for a in args:
		if a.begins_with("--hora="):
			hora = fposmod(a.trim_prefix("--hora=").to_float(), 24.0)
		elif a.begins_with("--clima="):
			var c := a.trim_prefix("--clima=")
			if c in CLIMAS:
				clima = c
		elif a == "--hora-corre":
			corre = true
		elif a.begins_with("--dia-min="):
			config = config.duplicate()
			config.duracion_dia_min = maxf(0.5, a.trim_prefix("--dia-min=").to_float())
	_horas_clima = _rng.randf_range(config.horas_clima_min, config.horas_clima_max)
	_meta = _valores_clima(clima)
	_actual = _meta.duplicate()
	mojado = 1.0 if clima == "lluvia" else 0.0
	var amb := ambiente.environment
	# Mundo.tscn ya trae el cielo con material_cielo; si no (otra escena), se arma
	if material_cielo and (amb.sky == null or amb.sky.sky_material != material_cielo):
		var cielo := Sky.new()
		cielo.sky_material = material_cielo
		cielo.radiance_size = Sky.RADIANCE_SIZE_32
		amb.background_mode = Environment.BG_SKY
		amb.sky = cielo
	amb.fog_sky_affect = 0.0
	if vista:
		vista.preset_cambiado.connect(_al_cambiar_preset)
		if vista.actual:
			_al_cambiar_preset(vista.actual)
	else:
		_niebla_base = Vector2(amb.fog_depth_begin, amb.fog_depth_end)
	_armar_lluvia()
	_armar_sonido()
	if ciudad and config.brillo_faroles:
		_faroles = FarolesNoche.new()
		_faroles.name = "Faroles"
		_faroles.ciudad = ciudad
		_faroles.config = config
		add_child(_faroles)
	if config.mostrar_reloj:
		_armar_reloj()
	_aplicar(0.0)


## Hora del juego como texto "HH:MM".
func texto_hora() -> String:
	var m := int(floor(hora * 60.0)) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


## Pone la hora (0..24) ya.
func fijar_hora(h: float) -> void:
	hora = fposmod(h, 24.0)
	_aplicar(0.0)
	hora_cambiada.emit(hora)


## Cambia el clima; `ya` = sin transición.
func fijar_clima(c: String, ya := false) -> void:
	if not c in CLIMAS:
		return
	clima = c
	_meta = _valores_clima(c)
	_horas_clima = _rng.randf_range(config.horas_clima_min, config.horas_clima_max)
	if ya:
		_actual = _meta.duplicate()
		mojado = 1.0 if c == "lluvia" else mojado
	clima_cambiado.emit(c)


## 0 = día, 1 = noche cerrada (para quien quiera saberlo: peatones, tránsito…).
func noche() -> float:
	return config.noche.sample(hora / 24.0) if config.noche else 0.0


## Copia la hora y el clima de ahora a otro mundo (viaje del Tren Ligero):
## el mismo cielo, ambiente, neblina y luz del sol/luna.
func copiar_a(env: Environment, luz: DirectionalLight3D) -> void:
	var amb := ambiente.environment
	env.background_mode = amb.background_mode
	env.sky = amb.sky
	env.ambient_light_source = amb.ambient_light_source
	env.ambient_light_color = amb.ambient_light_color
	env.ambient_light_energy = amb.ambient_light_energy
	env.reflected_light_source = amb.reflected_light_source
	env.tonemap_mode = amb.tonemap_mode
	env.fog_light_color = amb.fog_light_color
	env.fog_sky_affect = amb.fog_sky_affect
	if luz:
		luz.global_transform.basis = sol.global_transform.basis
		luz.light_color = sol.light_color
		luz.light_energy = sol.light_energy


func _al_cambiar_preset(p: ConfigVista) -> void:
	_sombras_vista = p.sombras
	var amb := ambiente.environment
	_niebla_base = Vector2(amb.fog_depth_begin, amb.fog_depth_end)


func _valores_clima(c: String) -> Dictionary:
	match c:
		"nublado":
			return {"nubes": config.nubes_nublado, "luz": config.luz_nublado, "gris": config.gris_nublado, "niebla": 0.75, "lluvia": 0.0}
		"lluvia":
			return {"nubes": config.nubes_lluvia, "luz": config.luz_lluvia, "gris": config.gris_lluvia, "niebla": config.niebla_lluvia, "lluvia": 1.0}
	return {"nubes": config.nubes_soleado, "luz": 1.0, "gris": 0.0, "niebla": 1.0, "lluvia": 0.0}


# Las teclas de hora y clima (config.tecla_hora / tecla_clima, F7/F8) son del
# MODO DIOS de la versión privada (scripts/modo_dios/modo_dios.gd), que llama a
# fijar_hora / fijar_clima. En la versión pública no existen.


func _process(delta: float) -> void:
	if corre:
		var antes := hora
		hora = fposmod(hora + delta * 24.0 / (config.duracion_dia_min * 60.0), 24.0)
		_horas_clima -= fposmod(hora - antes, 24.0)
		if _horas_clima <= 0.0:
			fijar_clima(_sortear_clima())
		_desp_nubes += config.viento * delta
		_titileo += delta * 3.0
	# transición del clima
	var t := clampf(delta / maxf(config.transicion_s, 0.01), 0.0, 1.0)
	for k in _meta:
		_actual[k] = move_toward(_actual[k], _meta[k], t * maxf(absf(_meta[k] - _actual[k]), 0.05))
	var lloviendo: float = _actual["lluvia"]
	if lloviendo > 0.05:
		mojado = minf(1.0, mojado + delta / config.mojarse_s * lloviendo)
	else:
		mojado = maxf(0.0, mojado - delta / config.secarse_s)
	_tiempo_lluvia += delta
	_relampagos(delta, lloviendo)
	_aplicar(delta)


func _sortear_clima() -> String:
	var total := config.prob_soleado + config.prob_nublado + config.prob_lluvia
	var r := _rng.randf() * total
	if r < config.prob_soleado:
		return "soleado"
	if r < config.prob_soleado + config.prob_nublado:
		return "nublado"
	return "lluvia"


func _relampagos(delta: float, lluvia: float) -> void:
	_relampago = maxf(0.0, _relampago - delta * 5.0)
	if lluvia < 0.8 or config.relampagos_por_min <= 0.0 or not corre:
		return
	_prox_relampago -= delta
	if _prox_relampago <= 0.0:
		_prox_relampago = _rng.randf_range(0.3, 1.7) * 60.0 / config.relampagos_por_min
		_relampago = 1.0
		_trueno()


## Dirección HACIA un astro: fase 0 = sale (rumbo_salida), PI = se mete; de PI a
## 2 PI va por debajo del horizonte.
func _direccion(fase: float, elev_max: float) -> Vector3:
	var el := deg_to_rad(elev_max) * sin(fase)
	var az := deg_to_rad(config.rumbo_salida + fase / PI * (360.0 - 2.0 * config.rumbo_salida))
	# rumbo desde el norte (-Z) hacia el este (+X)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)).normalized()


func _fase_sol() -> float:
	var dia := config.hora_anochecer - config.hora_amanecer
	var h := fposmod(hora - config.hora_amanecer, 24.0)
	if h <= dia:
		return h / dia * PI
	return PI + (h - dia) / (24.0 - dia) * PI


func _aplicar(_delta: float) -> void:
	var x := hora / 24.0
	var nubes: float = _actual["nubes"]
	var gris: float = _actual["gris"]
	var luz_clima: float = _actual["luz"]
	var lluvia: float = _actual["lluvia"]
	var n := config.noche.sample(x) if config.noche else 0.0

	# --- sol / luna ---
	var fase := _fase_sol()
	var d_sol := _direccion(fase, config.elevacion_max_sol)
	var d_luna := _direccion(fase + PI, config.elevacion_max_luna)
	var es_luna := rad_to_deg(asin(d_sol.y)) < config.elevacion_cambio_luna
	var d_luz := d_luna if es_luna else d_sol
	var energia := (config.energia_sol.sample(x) if config.energia_sol else 0.6) * lerpf(1.0, luz_clima, 1.0 if not es_luna else 0.7)
	var c_sol := config.color_sol.sample(x) if config.color_sol else Color.WHITE
	if d_luz.y > 0.02:
		sol.global_transform.basis = Basis.looking_at(-d_luz, Vector3.UP if absf(d_luz.y) < 0.99 else Vector3.FORWARD)
	sol.light_color = c_sol.lerp(Color(0.8, 0.82, 0.86), gris * 0.6)
	sol.light_energy = energia if d_luz.y > 0.0 else 0.0
	var sombras := _sombras_vista and sol.light_energy >= config.energia_min_sombras
	if sol.shadow_enabled != sombras:
		sol.shadow_enabled = sombras

	# --- ambiente y neblina ---
	var amb := ambiente.environment
	var c_amb := config.color_ambiente.sample(x) if config.color_ambiente else Color(0.55, 0.6, 0.7)
	var gris_amb := Color(0.6, 0.62, 0.66) * maxf(c_amb.get_luminance(), 0.05) / 0.62
	amb.ambient_light_color = c_amb.lerp(gris_amb, gris * 0.7)
	amb.ambient_light_energy = (config.energia_ambiente.sample(x) if config.energia_ambiente else 0.6) \
		* lerpf(1.0, 0.85, gris) + _relampago * 1.6
	var c_niebla := config.niebla.sample(x) if config.niebla else Color(0.75, 0.8, 0.85)
	c_niebla = c_niebla.lerp(Color(c_niebla.get_luminance(), c_niebla.get_luminance(), c_niebla.get_luminance() * 1.04), gris * 0.8)
	c_niebla = c_niebla.lerp(c_niebla * 0.78, lluvia)
	amb.fog_light_color = c_niebla
	var f_niebla: float = _actual["niebla"]
	amb.fog_depth_begin = _niebla_base.x * f_niebla
	amb.fog_depth_end = maxf(_niebla_base.y * f_niebla, amb.fog_depth_begin + 50.0)

	# --- cielo ---
	if material_cielo:
		var m := material_cielo
		m.set_shader_parameter("color_arriba", config.cielo_arriba.sample(x) if config.cielo_arriba else Color(0.3, 0.5, 0.85))
		m.set_shader_parameter("color_horizonte", config.cielo_horizonte.sample(x) if config.cielo_horizonte else Color(0.75, 0.8, 0.85))
		m.set_shader_parameter("color_niebla", c_niebla)
		m.set_shader_parameter("color_sol", c_sol)
		m.set_shader_parameter("dir_sol", d_sol)
		m.set_shader_parameter("dir_luna", d_luna)
		m.set_shader_parameter("noche", n)
		m.set_shader_parameter("gris", gris)
		m.set_shader_parameter("nubes", nubes)
		m.set_shader_parameter("nubes_desp", _desp_nubes * 0.00015)
		m.set_shader_parameter("titileo", _titileo)
		m.set_shader_parameter("relampago", _relampago)
		# nubes iluminadas por la luz del momento: el color del horizonte aclarado de
		# día (rosas al amanecer/atardecer, blancas al mediodía, oscuras de noche)
		var c_hor := config.cielo_horizonte.sample(x) if config.cielo_horizonte else Color(0.75, 0.8, 0.85)
		var claro := c_hor.lerp(Color.WHITE, 0.55 * (1.0 - n)) * (0.6 + 0.4 * clampf(energia / 0.55, 0.0, 1.0))
		claro = claro.lerp(Color(0.1, 0.11, 0.15), n * 0.7)
		m.set_shader_parameter("nubes_color", claro)
		m.set_shader_parameter("nubes_sombra", claro * 0.68)

	# --- globales de shader (ciudad, silueta, monumentos) ---
	var v := config.ventanas.sample(x) if config.ventanas else 0.0
	_global("karavun_noche", n)
	_global("karavun_ventanas", v)
	_global("karavun_mojado", mojado)
	_global("karavun_color_niebla", c_niebla)
	_global("karavun_luz", clampf(1.0 - n * 0.85, 0.0, 1.0) * lerpf(1.0, 0.7, gris))

	# --- lluvia ---
	if _lluvia:
		_lluvia.visible = lluvia > 0.02
		if _lluvia.visible:
			_mat_lluvia.set_shader_parameter("tiempo", _tiempo_lluvia)
			_mat_lluvia.set_shader_parameter("cantidad", lluvia)
			_mat_lluvia.set_shader_parameter("luz", lerpf(1.0, 0.35, n) + _relampago)
	if _sonido:
		var vol := lluvia
		if vol > 0.02:
			_sonido.volume_db = config.volumen_lluvia_db + linear_to_db(vol)
			if not _sonido.playing:
				_sonido.play()
		elif _sonido.playing:
			_sonido.stop()
	if _faroles:
		_faroles.fijar(n, lluvia)
	if _primera_vez:
		_primera_vez = false
		print("cielo: hora=%s clima=%s corre=%s noche=%.2f mojado=%.2f" % [texto_hora(), clima, corre, n, mojado])
	_pintar_reloj()


func _global(nombre: String, valor: Variant) -> void:
	if _globales.get(nombre) == valor:
		return
	_globales[nombre] = valor
	RenderingServer.global_shader_parameter_set(nombre, valor)


func _armar_lluvia() -> void:
	_mat_lluvia = ShaderMaterial.new()
	_mat_lluvia.shader = load("res://recursos/cielo/lluvia.gdshader")
	_mat_lluvia.set_shader_parameter("radio", config.lluvia_radio_m)
	_mat_lluvia.set_shader_parameter("alto", config.lluvia_alto_m)
	_mat_lluvia.set_shader_parameter("velocidad", config.lluvia_velocidad)
	_mat_lluvia.set_shader_parameter("color", config.gota_color)
	var q := QuadMesh.new()
	q.size = Vector2(config.gota_ancho_m, config.gota_largo_m)
	q.material = _mat_lluvia
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = config.gotas
	# las transformadas empiezan en cero (malla aplastada): identidad; el shader
	# pone cada gota en su lugar
	for i in config.gotas:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	_lluvia = MultiMeshInstance3D.new()
	_lluvia.name = "Lluvia"
	_lluvia.multimesh = mm
	_lluvia.top_level = true
	_lluvia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lluvia.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	_lluvia.visible = false
	add_child(_lluvia)


func _armar_sonido() -> void:
	if config.sonido_lluvia == null:
		return
	_sonido = AudioStreamPlayer.new()
	_sonido.name = "SonidoLluvia"
	_sonido.stream = config.sonido_lluvia
	var bus := "Master"
	var s := get_node_or_null("/root/Sonido")
	if s and s.get("config") and AudioServer.get_bus_index(s.config.bus_efectos) != -1:
		bus = s.config.bus_efectos
	_sonido.bus = bus
	add_child(_sonido)


func _trueno() -> void:
	var trueno: AudioStream = load("res://recursos/sonido/trueno.ogg") if ResourceLoader.exists("res://recursos/sonido/trueno.ogg") else null
	if trueno == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = trueno
	p.volume_db = config.volumen_lluvia_db + _rng.randf_range(-4.0, 2.0)
	p.pitch_scale = _rng.randf_range(0.8, 1.1)
	if _sonido:
		p.bus = _sonido.bus
	add_child(p)
	# el trueno llega después del relámpago
	get_tree().create_timer(_rng.randf_range(0.4, 2.5)).timeout.connect(p.play)
	p.finished.connect(p.queue_free)


# ---------------------------------------------------------------- reloj

func _armar_reloj() -> void:
	_capa = CanvasLayer.new()
	_capa.name = "Reloj"
	_capa.layer = 6
	add_child(_capa)
	_reloj = Label.new()
	_reloj.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reloj.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reloj.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	_reloj.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_reloj.add_theme_constant_override("outline_size", 6)
	_reloj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.add_child(_reloj)
	get_viewport().size_changed.connect(_colocar_reloj)
	_colocar_reloj()


## En la fila de la barra de vida (hud_combate.gd), a su izquierda: misma cuenta
## que Progreso._ajustar / HudCombate._ajustar para no encimarse.
func _colocar_reloj() -> void:
	if _reloj == null:
		return
	var tam := get_viewport().get_visible_rect().size
	var alto := tam.y
	var t := maxi(14, int(alto * 0.03))
	var arriba := alto * 0.02 + t * 1.6
	var rango: Variant = Progreso.get("rango") if get_node_or_null("/root/Progreso") else null
	if rango != null and is_instance_valid(rango):
		arriba += rango.alto_ocupado()
	arriba += t * 1.45
	var grueso := maxf(8.0, alto * 0.016)
	var derecha := alto * 0.03 + alto * 0.2 + grueso * 2.4 + alto * 0.025
	_reloj.add_theme_font_size_override("font_size", t)
	_reloj.size = Vector2(t * 5.0, t * 1.4)
	_reloj.position = Vector2(tam.x - derecha - _reloj.size.x, arriba + grueso * 0.5 - _reloj.size.y * 0.5)


func _pintar_reloj() -> void:
	if _reloj == null:
		return
	var m := int(floor(hora * 60.0)) % 1440
	if m == _minuto_pintado:
		return
	_minuto_pintado = m
	_reloj.text = texto_hora()
