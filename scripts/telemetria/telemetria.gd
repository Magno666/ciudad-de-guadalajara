extends Node
## Telemetría de pruebas (autoload "Telemetria"). Solo para ver qué tan bien corre
## el juego en la compu del dueño: FPS, tirones, memoria, draw calls, cuadros
## cargados, calidad de vista, posición y si va en carro. Nada personal.
## Activa en la versión web, o en escritorio con `-- --telemetria=URL`.
## En la versión PÚBLICA (feature "publico" + web) no usa nada de lo de arriba:
## manda pocos eventos anónimos a /t vía window.pcT (ver _ready_publica()).

const CONFIG := preload("res://recursos/config_telemetria.tres")

var _url := ""
var _sesion := ""
var _http: HTTPRequest
var _ocupado := false
var _t := 0.0
var _frames := PackedFloat32Array()
var _tirones := 0
var _arranque_ms := 0
var _primer_cuadro_ms := -1

# --- estado para el vigía de JS (window.__pcEstado)
var _web := false
var _ms_estado := 0
var _ultimo_cuadro := ""
var _ciudad_conectada: Node = null

# --- versión pública (/t)
var _publica := false
var _escritorio := false     ## demo de Windows: POST directo a /t (no hay window.pcT)
var _enviados := 0
var _n_frames := 0
var _trabados := 0
var _dlc_mandado := false
var _listo_mandado := false
var _us_frame := 0           ## reloj de pared del frame anterior
var _us_muestra := 0         ## inicio del intervalo de «rendimiento»


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_arranque_ms = Time.get_ticks_msec()
	_web = OS.has_feature("web") and CONFIG.estado_js_cada_s > 0.0
	if OS.has_feature("publico"):
		if OS.has_feature("web") and CONFIG.publica_activa:
			_ready_publica()
		elif not OS.has_feature("web") and CONFIG.escritorio_publica_activa and not OS.has_feature("editor"):
			_ready_publica_escritorio()
		else:
			set_process(false)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--telemetria="):
			_url = a.substr(len("--telemetria="))
	if _url.is_empty() and OS.has_feature("web") and CONFIG.activa_en_web:
		var origen = JavaScriptBridge.eval("window.location.origin", true)
		if origen is String and not origen.is_empty():
			_url = origen + CONFIG.ruta
	if _url.is_empty() and OS.has_feature("telemetria") and not OS.has_feature("web"):
		_url = CONFIG.url_escritorio
	if _url.is_empty():
		set_process(false)
		return
	_sesion = "%x%x" % [Time.get_unix_time_from_system() as int, randi()]
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_http.request_completed.connect(func(_r, _c, _h, _b): _ocupado = false)
	_enviar("inicio", _info_sistema())
	if OS.has_feature("web") and CONFIG.errores_navegador:
		_vigia_navegador()


func _process(delta: float) -> void:
	if _web:
		# reloj de pared: con el juego en cámara lenta o recién cargado, `delta` engaña
		var ahora := Time.get_ticks_msec()
		if ahora - _ms_estado >= int(CONFIG.estado_js_cada_s * 1000.0):
			_ms_estado = ahora
			_poner_estado_js()
	if _publica:
		_process_publica(delta)
		return
	var ms := delta * 1000.0
	_frames.append(ms)
	if ms > CONFIG.umbral_tiron_ms:
		_tirones += 1
	if _primer_cuadro_ms < 0:
		var ciudad := _ciudad()
		if ciudad and ciudad.cuadros_cargados() > 0:
			_primer_cuadro_ms = Time.get_ticks_msec() - _arranque_ms
	_t += delta
	if _t >= CONFIG.cada_s:
		_t = 0.0
		_enviar("muestra", _muestra())


func _ciudad() -> Node:
	var m := get_tree().current_scene
	return m.get_node_or_null("Ciudad") if m else null


func _info_sistema() -> Dictionary:
	var d := {
		"so": OS.get_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_fabricante": RenderingServer.get_video_adapter_vendor(),
		"api": RenderingServer.get_video_adapter_api_version(),
		"pantalla": DisplayServer.screen_get_size(),
		"ventana": DisplayServer.window_get_size(),
		"nucleos": OS.get_processor_count(),
		"version_godot": Engine.get_version_info().string,
	}
	if OS.has_feature("web"):
		d["navegador"] = JavaScriptBridge.eval("navigator.userAgent", true)
		d["memoria_aprox_gb"] = JavaScriptBridge.eval("navigator.deviceMemory || 0", true)
	return d


func _muestra() -> Dictionary:
	var f := _frames.duplicate()
	f.sort()
	var n := f.size()
	var d := {
		"fps": Engine.get_frames_per_second(),
		"ms_p50": snappedf(f[n / 2], 0.1) if n else 0.0,
		"ms_p95": snappedf(f[int(n * 0.95)], 0.1) if n else 0.0,
		"ms_max": snappedf(f[n - 1], 0.1) if n else 0.0,
		"tirones": _tirones,
		"mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"vram_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitivas": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"nodos": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"primer_cuadro_ms": _primer_cuadro_ms,
		"minutos": snappedf((Time.get_ticks_msec() - _arranque_ms) / 60000.0, 0.01),
	}
	_frames.clear()
	_tirones = 0
	var m := get_tree().current_scene
	var ciudad := _ciudad()
	if ciudad:
		d["cuadros"] = ciudad.cuadros_cargados()
		if ciudad.has_method("cuadros_pendientes"):
			d["pendientes"] = ciudad.cuadros_pendientes()
		var j: Node3D = m.get_node_or_null("Jugador")
		if j:
			var real: Vector3 = ciudad.a_real(j.global_position) if ciudad.has_method("a_real") else j.global_position
			d["pos"] = [roundi(real.x), roundi(real.z)]
			var carro = j.get("carro")
			if carro:
				d["en_carro"] = true
				d["kmh"] = roundi((carro as RigidBody3D).linear_velocity.length() * 3.6)
	var vista := m.get_node_or_null("Vista") if m else null
	if vista and vista.get("actual") != null:
		d["calidad"] = str(vista.get("actual").get("nombre"))
	return d


func _enviar(tipo: String, datos: Dictionary) -> void:
	if _ocupado:
		return
	_ocupado = true
	datos["tipo"] = tipo
	datos["sesion"] = _sesion
	var err := _http.request(_url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(datos))
	if err != OK:
		_ocupado = false


## Cada segundo deja en `window.__pcEstado` una línea corta de qué hacía el
## juego (escena, cuadro, carro, policías, peatones, estrellas, EN VIVO). Si el
## WASM muere, el vigía de JS (privada) o t.js (pública) la manda con el error.
func _poner_estado_js() -> void:
	var m := get_tree().current_scene
	if m == null:
		return
	var partes := PackedStringArray([m.name, "%.1f min" % ((Time.get_ticks_msec() - _arranque_ms) / 60000.0)])
	var ciudad := m.get_node_or_null("Ciudad")
	if ciudad and ciudad != _ciudad_conectada and ciudad.has_signal("cuadro_cargado"):
		_ciudad_conectada = ciudad
		ciudad.cuadro_cargado.connect(func(k: Vector2i, _n: Node3D) -> void: _ultimo_cuadro = "%d,%d" % [k.x, k.y])
	if ciudad:
		partes.append("cuadros %d" % ciudad.cuadros_cargados())
		if ciudad.has_method("cuadros_pendientes"):
			partes.append("pend %d" % ciudad.cuadros_pendientes())
		if not _ultimo_cuadro.is_empty():
			partes.append("último %s" % _ultimo_cuadro)
	var j := m.get_node_or_null("Jugador")
	if j:
		var carro = j.get("carro")
		partes.append("carro" if carro else "a pie")
		if ciudad and ciudad.has_method("a_real") and not _publica:   # la pública: sin posición
			var r: Vector3 = ciudad.a_real(j.global_position)
			partes.append("pos %d,%d" % [roundi(r.x / 100.0) * 100, roundi(r.z / 100.0) * 100])
	var b := m.get_node_or_null("Busqueda")
	if b and b.get("estrellas") != null:
		partes.append("★%d" % int(b.get("estrellas")))
	partes.append("pol %d" % get_tree().get_nodes_in_group("policias").size())
	var p := m.get_node_or_null("Peatones")
	if p and p.get("personas") != null:
		partes.append("peat %d" % (p.get("personas") as Array).size())
	var st := m.get_node_or_null("Streaming")
	if st and st.get("estado") != null:
		partes.append("envivo %s" % str(st.get("estado")))
	partes.append("nodos %d" % int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	partes.append("fps %d" % roundi(Engine.get_frames_per_second()))
	JavaScriptBridge.eval("window.__pcEstado=" + JSON.stringify(" · ".join(partes).left(300)), true)


## Web privada: el navegador avisa lo que Godot no alcanza a mandar (un error
## de JS, el contexto WebGL perdido, «Aborted» de Emscripten por memoria, una
## tarea larga del hilo principal = congelamiento). sendBeacon sale aunque la
## pestaña se esté cerrando. El receptor recorta a 200 caracteres y quita query.
func _vigia_navegador() -> void:
	var js := """(function(u, s, maxN, trabado) {
	if (window.__karavunVigia) return; window.__karavunVigia = 1;
	var n = 0, t0 = Date.now();
	function sinQuery(t) { return String(t || '').replace(/((?:https?|blob):\\/\\/[^\\s?#]*)[?#][^\\s)]*/gi, '$1'); }
	function pila(e) {
		var p = e && e.stack ? String(e.stack) : '';
		// solo el nombre del archivo (index.wasm, index.js), sin dominio ni query
		p = p.replace(/(?:https?|blob):\\/\\/[^\\s)]*\\/([^\\/\\s?#)]*)(?:[?#][^\\s)]*)?/gi, '$1');
		return p.replace(/\\s*\\n\\s*/g, ' | ').slice(0, 2000);
	}
	function m(t, e) {
		if (++n > maxN || !navigator.sendBeacon) return;
		var p = {tipo: 'error', sesion: s, msg: sinQuery(t).slice(0, 200), minutos: Math.round((Date.now() - t0) / 600) / 100};
		var pl = pila(e);
		if (pl) p.pila = pl;
		if (window.__pcEstado) p.estado = String(window.__pcEstado).slice(0, 300);
		try { navigator.sendBeacon(u, new Blob([JSON.stringify(p)], {type: 'application/json'})); } catch (x) {}
	}
	window.addEventListener('error', function(e) {
		var f = String(e.filename || '').split('?')[0].split('/').pop();
		m('js: ' + (e.message || '') + ' @' + f + ':' + (e.lineno | 0), e.error);
	});
	window.addEventListener('unhandledrejection', function(e) {
		var r = e.reason; m('promesa: ' + (r && r.message ? r.message : String(r)), r);
	});
	var ce = console.error;
	console.error = function() {
		var t = Array.prototype.join.call(arguments, ' ');
		if (/Aborted|out of memory|OOM|RangeError|RuntimeError|worker sent an error|null function|signature mismatch|unreachable/i.test(t)) m('abortado: ' + t, new Error('consola'));
		return ce.apply(console, arguments);
	};
	document.querySelectorAll('canvas').forEach(function(c) {
		c.addEventListener('webglcontextlost', function() { m('webgl: contexto perdido'); });
	});
	try {
		new PerformanceObserver(function(l) {
			l.getEntries().forEach(function(x) {
				if (x.duration >= trabado && document.visibilityState === 'visible')
					m('trabado: ' + Math.round(x.duration) + ' ms');
			});
		}).observe({type: 'longtask', buffered: false});
	} catch (e) {}
})(%s, %s, %d, %d);""" % [JSON.stringify(_url), JSON.stringify(_sesion), CONFIG.max_errores, roundi(CONFIG.trabado_navegador_ms)]
	JavaScriptBridge.eval(js, true)


# ------------------------------------------------------------------ versión pública
## Eventos (claves exactas; el receptor rechaza otras):
##   juego_listo {ms}            primer cuadro del mapa cargado (ya se puede jugar)
##   rendimiento {fps, mem_mb}   cada publica_cada_s
##   trabado {ms, escena, zona}  frame > umbral_trabado_ms (máx max_trabados)
##   dlc {nombre}                el DLC/modo con que se comenzó
func _ready_publica() -> void:
	_publica = true
	# Si la pestaña se oculta, el navegador congela los frames: al volver, el
	# primer frame sale larguísimo y NO es un trabado del juego.
	JavaScriptBridge.eval("window.__pcOculto=0;document.addEventListener('visibilitychange',function(){window.__pcOculto=performance.now()});", true)
	var modo := get_node_or_null("/root/Modo")
	if modo and modo.has_signal("modo_cambiado"):
		modo.modo_cambiado.connect(func(m): _mandar_dlc(m))


## Con reloj de pared (no `delta`: el motor lo puede recortar en frames muy largos).
func _process_publica(_delta: float) -> void:
	var ahora := Time.get_ticks_usec()
	var ms := (ahora - _us_frame) / 1000.0 if _us_frame > 0 else 0.0
	_us_frame = ahora
	_n_frames += 1
	if not _listo_mandado:
		var ciudad := _ciudad()
		if ciudad and ciudad.cuadros_cargados() > 0:
			_listo_mandado = true
			_pc("juego_listo", {"ms": Time.get_ticks_msec() - _arranque_ms})
			_us_muestra = ahora
			_n_frames = 0
		return
	if not _dlc_mandado:
		var modo := get_node_or_null("/root/Modo")
		if modo and (modo.get("comenzado") or modo.get("elegido_fuera")) and modo.get("actual"):
			_mandar_dlc(modo.actual)
	if ms > CONFIG.umbral_trabado_ms and _trabados < CONFIG.max_trabados and not _fue_oculto(ms):
		_trabados += 1
		_pc("trabado", {"ms": roundi(ms), "escena": _escena(), "zona": _zona()})
	var s := (ahora - _us_muestra) / 1000000.0
	if s >= CONFIG.publica_cada_s:
		var d := {"fps": snappedf(_n_frames / s, 0.1)}
		# MEMORY_STATIC da 0 en las plantillas release: entonces no se manda.
		var mem := snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)
		if mem > 0.0:
			d["mem_mb"] = mem
		_pc("rendimiento", d)
		_us_muestra = ahora
		_n_frames = 0


func _mandar_dlc(m) -> void:
	if m == null:
		return
	_dlc_mandado = true
	_pc("dlc", {"nombre": str(m.get("id")).left(60)})


func _fue_oculto(ms: float) -> bool:
	if _escritorio:
		return not get_window().has_focus()   # minimizada o atrás: el motor duerme
	var v: Variant = JavaScriptBridge.eval("performance.now()-(window.__pcOculto||-1e9)", true)
	return (v is float or v is int) and float(v) < ms + 500.0


func _escena() -> String:
	var m := get_tree().current_scene
	if m == null:
		return "?"
	var n := m.scene_file_path.get_file().get_basename()
	return (n if n != "" else str(m.name)).left(60)


## Zona aproximada: el cuadro del mapa (250 m) donde está el jugador. Nada más fino.
func _zona() -> String:
	var ciudad := _ciudad()
	var m := get_tree().current_scene
	var j: Node3D = m.get_node_or_null("Jugador") if m else null
	if ciudad == null or j == null or not ciudad.has_method("tamano_cuadro"):
		return "?"
	var real: Vector3 = ciudad.a_real(j.global_position) if ciudad.has_method("a_real") else j.global_position
	var tam: float = maxf(ciudad.tamano_cuadro(), 1.0)
	var zona := "cuadro %d,%d" % [floori(real.x / tam), floori(real.z / tam)]
	if j.get("carro"):
		zona += " (en carro)"
	return zona.left(60)


## Demo de Windows (feature «publico», sin web): los mismos eventos anónimos que la
## pública web, por POST directo a CONFIG.url_publica_escritorio (el /t de
## ciudad.produccioneschafas.com). La ruta lleva plataforma y versión
## («/windows/v3»); sin IP, nombre, ni nada de la compu (el receptor no guarda el UA).
func _ready_publica_escritorio() -> void:
	_publica = true
	_escritorio = true
	var c := Crypto.new()
	_sesion = c.generate_random_bytes(8).hex_encode()
	_pc("vista", {})


func _pc(evento: String, datos: Dictionary) -> void:
	if _escritorio:
		if _enviados >= CONFIG.escritorio_max_eventos:
			return
		_enviados += 1
		var p := {"s": _sesion, "e": evento, "r": "/windows/v%d" % VersionJuego.version()}
		if not datos.is_empty():
			p["d"] = datos
		var h := HTTPRequest.new()
		h.timeout = 10.0
		add_child(h)
		h.request_completed.connect(func(_r, _c, _hd, _b): h.queue_free())
		if h.request(CONFIG.url_publica_escritorio, PackedStringArray(["Content-Type: application/json",
				"User-Agent: CiudadDeGuadalajara/%d (Windows)" % VersionJuego.version()]),
				HTTPClient.METHOD_POST, JSON.stringify(p)) != OK:
			h.queue_free()
		return
	JavaScriptBridge.eval("window.pcT&&window.pcT(%s,%s)" % [JSON.stringify(evento), JSON.stringify(datos)], true)
