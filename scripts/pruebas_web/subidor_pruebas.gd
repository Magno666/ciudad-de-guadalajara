class_name SubidorPruebas
extends Node
## Pruebas web en la lap (docs/pruebas_web.md): SOLO en la web y SOLO si la
## página es de /pruebas/<token>/ (herramientas/pruebas_web/pruebas_web.js deja
## window.__kvRecibir). En la privada, la pública y el escritorio no hace nada.
## - Lo que el juego imprime llega a la consola del navegador; la página la
##   captura y la sube como consola.txt (un Logger de GDScript dejaba de recibir
##   mensajes a los ~15 s en la web con hilos: no se usa).
## - Vigila las carpetas de salida de la prueba (/tmp/salida y las de los
##   argumentos --xxx-prueba=/ruta, --captura=/ruta) y sube cada PNG/TXT/JSON/LOG.
## - Al salir (get_tree().quit()) sube lo que falte; la página pone FIN.txt.
## Todo se sube por JavaScript (window.__kvSubir), en fila, así sigue subiendo
## aunque el motor ya se haya cerrado.

const CARPETA := "/tmp/salida"
const EXTENSIONES := ["png", "txt", "json", "log"]
const CADA_S := 2.0

var _js  # JavaScriptObject de window (sin tipo: sus métodos son de JS)
var _carpetas := PackedStringArray()
var _subidos := {}   # ruta -> "tam:mtime" ya subido
var _vistos := {}    # ruta -> "tam:mtime" visto en la vuelta anterior
var _proxima := 0
var _fps := PackedFloat32Array()
var _cerrado := false


## Lo llama la primera escena de la web (scripts/fuente_mapa/arranque.gd).
static func instalar(desde: Node) -> void:
	if not OS.has_feature("web"):
		return
	var recibir: Variant = JavaScriptBridge.eval("window.__kvRecibir || ''", true)
	if not (recibir is String) or str(recibir) == "":
		return
	var raiz := desde.get_tree().root
	if raiz.has_node("SubidorPruebas"):
		return
	var s := SubidorPruebas.new()
	s.name = "SubidorPruebas"
	raiz.add_child.call_deferred(s)
	print("SubidorPruebas: activo | args=", OS.get_cmdline_user_args())


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_js = JavaScriptBridge.get_interface("window")
	DirAccess.make_dir_recursive_absolute(CARPETA)
	_carpetas.append(CARPETA)
	for a in OS.get_cmdline_user_args():
		var i := a.find("=")
		if i < 0 or not a.begins_with("--"):
			continue
		var clave := a.substr(0, i)
		var v := a.substr(i + 1)
		if not ("prueba" in clave or clave == "--captura") or not (v.begins_with("/") or v.begins_with("user://")):
			continue
		# --economia-prueba=/tmp/salida/eco escribe /tmp/salida/eco_*.png;
		# --monumentos-prueba=/tmp/salida/mon escribe adentro de la carpeta.
		for c in [v, v.get_base_dir()]:
			if c != "" and c != "/" and c != "/tmp" and not _carpetas.has(c):
				_carpetas.append(c)
		if v.get_extension() == "":
			DirAccess.make_dir_recursive_absolute(v.get_base_dir())
	print("SubidorPruebas: vigilo ", _carpetas)


func _process(_delta: float) -> void:
	_fps.append(Engine.get_frames_per_second())
	# reloj de pared: el delta se encoge con Engine.time_scale (menús de tienda)
	if Time.get_ticks_msec() >= _proxima:
		_proxima = Time.get_ticks_msec() + int(CADA_S * 1000)
		_revisar(false)


## get_tree().quit(): el árbol se desarma y pasa por aquí antes de cerrar el motor.
func _exit_tree() -> void:
	_cerrar()


func _notification(que: int) -> void:
	if que == NOTIFICATION_WM_CLOSE_REQUEST or que == NOTIFICATION_PREDELETE:
		_cerrar()


func _cerrar() -> void:
	if _cerrado or _js == null:
		return
	_cerrado = true
	_revisar(true)
	_js.__kvPonerResumen(_resumen())


func _revisar(todo: bool) -> void:
	for c in _carpetas:
		var d := DirAccess.open(c)
		if d == null:
			continue
		for f in d.get_files():
			if not EXTENSIONES.has(f.get_extension().to_lower()):
				continue
			var ruta := c.path_join(f)
			var firma := "%d:%d" % [FileAccess.get_size(ruta), FileAccess.get_modified_time(ruta)]
			# sube cuando ya no cambia entre dos vueltas (no a medio escribir)
			var estable: bool = _vistos.get(ruta, "") == firma
			_vistos[ruta] = firma
			if _subidos.get(ruta, "") == firma or not (estable or todo):
				continue
			var datos := FileAccess.get_file_as_bytes(ruta)
			if datos.is_empty():
				continue
			_subidos[ruta] = firma
			_js.__kvSubir(f, Marshalls.raw_to_base64(datos), true)
			print("SubidorPruebas: subo %s (%d KB)" % [f, datos.size() / 1024])


## Para FIN.txt: GPU, fps y las líneas que dicen cómo le fue a la prueba.
func _resumen() -> String:
	var lineas := PackedStringArray()
	lineas.append("gpu: %s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()])
	lineas.append("render: %s" % RenderingServer.get_current_rendering_method())
	if _fps.size() > 0:
		var orden := _fps.duplicate()
		orden.sort()
		var suma := 0.0
		for v in _fps:
			suma += v
		lineas.append("fps: promedio %.1f, mediana %.1f, p10 %.1f (%d cuadros)" % [
			suma / _fps.size(), orden[orden.size() / 2], orden[orden.size() / 10], _fps.size()])
	lineas.append("archivos subidos por el juego: %d" % _subidos.size())
	return "\n".join(lineas) + "\n"

