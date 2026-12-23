class_name PerfilCelular
extends RefCounted
## Perfil «celular»: detecta si el juego corre en un teléfono y recorta lo caro
## (recursos/config_celular.tres). En la web de Android/iOS Godot NO trae el
## feature "mobile" ni "android" (trae "web_android"/"web_ios"), así que antes
## el cel arrancaba con la vista «media» de la PC: 5×5 cuadros, sombras de 2
## divisiones, resolución nativa (~1 millón de triángulos, 5–10 FPS).
##
## Forzar en pruebas: `-- --celular` / `-- --sin-celular` (escritorio) o
## `?celular=1` / `?celular=0` en la URL (web). Controles táctiles: salen si hay
## pantalla táctil; `-- --tactil` / `?tactil=1` los fuerzan (para probar en PC).
##
## Ganchos: mundo.gd (antes_de_mundo / en_mundo), vista.gd (preset inicial),
## arranque.gd (radio de arranque), fuente_mapa.gd (caché y descargas).

const RUTA := "res://recursos/config_celular.tres"

static var _cfg: ConfigCelular
static var _activo := -1
static var _tactil := -1


static func config() -> ConfigCelular:
	if _cfg == null:
		_cfg = load(RUTA) as ConfigCelular
		if _cfg == null:
			_cfg = ConfigCelular.new()
	return _cfg


## ¿Corre en un celular (o se forzó)? Se calcula una vez.
static func activo() -> bool:
	if _activo < 0:
		_activo = 1 if _detectar() else 0
	return _activo == 1


## ¿Hay que poner los controles en pantalla? (pantalla táctil o forzado)
static func tactil() -> bool:
	if _tactil < 0:
		var forzado := _forzado("tactil")
		if forzado != 0:
			_tactil = 1 if forzado > 0 else 0
		else:
			_tactil = 1 if (DisplayServer.is_touchscreen_available() or activo()) else 0
	return _tactil == 1


static func _detectar() -> bool:
	var forzado := _forzado("celular")
	if forzado != 0:
		return forzado > 0
	for f in ["web_android", "web_ios", "android", "ios", "mobile"]:
		if OS.has_feature(f):
			return true
	# Tableta/teléfono raro (otro SO): navegador táctil con ventana chica.
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		var tam := Vector2(DisplayServer.window_get_size())
		var escala := maxf(1.0, DisplayServer.screen_get_scale())
		return minf(tam.x, tam.y) / escala <= config().lado_corto_max_px
	return false


## 1 = forzado sí, -1 = forzado no, 0 = sin forzar. Lee `--nombre` /
## `--sin-nombre` y, en la web, `?nombre=1|0` de la URL.
static func _forzado(nombre: String) -> int:
	var args := OS.get_cmdline_user_args()
	if args.has("--" + nombre):
		return 1
	if args.has("--sin-" + nombre):
		return -1
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var v: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s')" % nombre, true)
		if v is String:
			if v in ["1", "si", "true"]:
				return 1
			if v in ["0", "no", "false"]:
				return -1
	return 0


## Recién instanciado Mundo (antes de los _ready de sus hijos): menos gente y
## tránsito. Los configs se duplican: el .tres compartido no se toca.
static func antes_de_mundo(mundo: Node) -> void:
	if tactil():
		var titulo := mundo.get_node_or_null("Titulo")
		if titulo and "texto" in titulo:
			titulo.set("texto", config().tactil.texto_titulo)
	if not activo():
		return
	var c := config()
	var peatones := mundo.get_node_or_null("Peatones")
	if peatones and peatones.get("config") is ConfigPeatones:
		var cp := (peatones.get("config") as ConfigPeatones).duplicate() as ConfigPeatones
		cp.cantidad = mini(cp.cantidad, c.peatones)
		if cp.realistas:
			cp.realistas = cp.realistas.duplicate()
			cp.realistas.cuantos = mini(cp.realistas.cuantos, c.peatones_realistas)
			cp.realistas.precrear = mini(cp.realistas.precrear, c.peatones_realistas + 2)
			cp.realistas.radio_entrar = minf(cp.realistas.radio_entrar, c.peatones_realistas_radio_m)
			cp.realistas.radio_salir = cp.realistas.radio_entrar + 4.0
		peatones.set("config", cp)
	var transito := mundo.get_node_or_null("Transito")
	if transito and transito.get("config") is ConfigTransito:
		var ct := (transito.get("config") as ConfigTransito).duplicate() as ConfigTransito
		ct.cantidad = mini(ct.cantidad, c.transito)
		ct.radio_fisica = minf(ct.radio_fisica, c.transito_radio_fisica_m)
		transito.set("config", ct)


## Ya en el árbol (después de los _ready): tope de FPS, antialias, LOD y los
## controles táctiles con el aviso de «gira tu teléfono».
static func en_mundo(mundo: Node) -> void:
	if OS.has_feature("web") and config().pasos_fisica_max_web > 0:
		Engine.max_physics_steps_per_frame = config().pasos_fisica_max_web
	if activo():
		var c := config()
		Engine.max_fps = c.fps_max
		var vp := mundo.get_viewport()
		if c.sin_antialias:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.use_taa = false
		vp.mesh_lod_threshold = c.lod_umbral_px
		print("PerfilCelular: activo (vista %s, %d FPS máx., %d peatones, %d carros de tránsito)" % [
			c.vista.nombre, c.fps_max, c.peatones, c.transito])
	if tactil():
		var hud := ControlesTactiles.new()
		hud.name = "ControlesTactiles"
		hud.config = config().tactil
		hud.jugador = mundo.get_node_or_null("Jugador")
		mundo.add_child(hud)
	if OS.get_cmdline_user_args().has("--tactil-prueba"):
		var prueba := Node.new()
		prueba.name = "PruebaTactilWeb"
		prueba.set_script(load("res://scripts/celular/prueba_tactil_web.gd"))
		prueba.set("mundo", mundo)
		mundo.add_child(prueba)

