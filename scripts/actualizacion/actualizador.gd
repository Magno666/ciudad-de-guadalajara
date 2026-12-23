extends Node
## Actualizaciones del demo de Windows (docs/actualizaciones.md).
##
## Es el PRIMER autoload: en _init() monta el parche ya descargado y verificado
## (user://actualizacion/), antes de que se carguen los demás autoloads y la
## escena principal, así que el juego corre con los archivos del parche.
##
## Al arrancar pide el manifiesto de la pública (/actualizacion/manifiesto.json y
## su firma .sig, RSA-SHA256 con la llave privada del servidor; aquí solo va la
## PÚBLICA): si hay versión nueva para esta base y este motor, baja el parche
## (.pck cifrado con la misma llave que el juego), revisa su SHA-256 contra el
## manifiesto firmado y lo deja listo para el siguiente arranque. Si la versión
## nueva necesita otro .exe (otra base), avisa con un botón para
## bajar el demo completo.
## Solo con el feature «publico» y fuera de la web.

const URL_BASE := "https://ciudad.produccioneschafas.com/actualizacion/"
const CARPETA := "user://actualizacion/"
const ESTADO := CARPETA + "estado.json"
const ESPERA_S := 8.0          ## tras arrancar, antes de preguntar (no estorbar la carga)
const LLAVE_PUBLICA := """-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAs4AimHfafNoRXrdyHEqn
LtVuQdrV2tcCg1S3AyJsFwuyVhoVc0mS1kCAGCsPph2LWW3P2Z8/XA/M81yQYjNs
EuL8saaeNxaf8I+5xkMeFR8+KY4CG2drzMsevz0KBTDx8Bxm5YJdTxR3AnwfsITZ
1FYMM2xSA6VnQdamLyrNk1ajGgipzEBG1iQ3c4lGMOgASLDC9yf+jVOMU3Io/4EU
QTQGrGdnHjbyXuQXBg+ZhM8j6LBawECWesleWnsKv9IseWM/WnS/TPvg7HkPy86s
1TChxslAy9BMYpoSpgkbCPJuqgVVpgMgm+ylvbxUl6A7xH8mmnGGUKshjpvRbwGC
9+TuPIZM6EvPosawHMpqVMGm7+GJ6Troch7ZLfzJIpd1Tjtub3xjS7OxFg5clLCq
r0i+6uNzA2Wqg4A5eTvSZJ7FHO0hbtUJ7C9OlDQYpYWPXPul51FNoJoSgeAm0Gdr
lD+HQ5SeuvpgrL1hSHUELvND0PeB8gi5g6tB9u/+KN+5AgMBAAE=
-----END PUBLIC KEY-----"""

var activo := false
var montado := 0               ## versión del parche montado (0 = ninguno)
var _base := 0                 ## base del .exe (leída ANTES de montar el parche)
var _http: HTTPRequest
var _manifiesto: Dictionary = {}
var _cuerpo_manifiesto := PackedByteArray()


func _init() -> void:
	activo = OS.has_feature("publico") and not OS.has_feature("web") and not OS.has_feature("editor")
	_base = VersionJuego.base()
	if not activo:
		return
	var e := _leer_estado()
	var archivo := str(e.get("archivo", ""))
	if archivo.is_empty() or not FileAccess.file_exists(CARPETA + archivo):
		return
	if _sha256(CARPETA + archivo) != str(e.get("sha256", "")):
		push_warning("Actualizador: el parche guardado no coincide; se ignora")
		return
	if int(e.get("base", -1)) != _base:
		return   # el .exe cambió (bajaron uno completo nuevo): el parche ya no aplica
	if ProjectSettings.load_resource_pack(CARPETA + archivo, true):
		montado = int(e.get("version", 0))
		VersionJuego.olvidar()


func _ready() -> void:
	if not activo:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().create_timer(ESPERA_S, true).timeout
	_pedir("manifiesto.json", _con_manifiesto)


func _pedir(que: String, despues: Callable, archivo := "") -> void:
	if _http:
		_http.queue_free()
	_http = HTTPRequest.new()
	_http.timeout = 60.0 if archivo.is_empty() else 0.0
	_http.download_file = archivo
	add_child(_http)
	_http.request_completed.connect(func(r: int, c: int, _h: PackedStringArray, b: PackedByteArray) -> void:
		if r == HTTPRequest.RESULT_SUCCESS and c == 200:
			despues.call(b))
	_http.request(URL_BASE + que + "?t=%d" % int(Time.get_unix_time_from_system()),
		PackedStringArray(["User-Agent: CiudadDeGuadalajara/%d (Windows)" % VersionJuego.version()]))


func _con_manifiesto(b: PackedByteArray) -> void:
	_cuerpo_manifiesto = b
	_pedir("manifiesto.json.sig", _con_firma)


func _con_firma(firma: PackedByteArray) -> void:
	var llave := CryptoKey.new()
	if llave.load_from_string(LLAVE_PUBLICA, true) != OK:
		return
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(_cuerpo_manifiesto)
	if not Crypto.new().verify(HashingContext.HASH_SHA256, h.finish(), firma, llave):
		push_warning("Actualizador: firma del manifiesto inválida; se ignora")
		return
	var v: Variant = JSON.parse_string(_cuerpo_manifiesto.get_string_from_utf8())
	if not v is Dictionary:
		return
	_manifiesto = v
	var nueva := int(_manifiesto.get("version", 0))
	if nueva <= VersionJuego.version():
		return
	var p: Dictionary = _manifiesto.get("parche", {})
	# la base cambia con cada .exe completo nuevo (y con él, el motor): solo se
	# parchea el mismo .exe del que salió el parche
	if int(_manifiesto.get("base", -1)) == _base and not p.is_empty():
		DirAccess.make_dir_recursive_absolute(CARPETA)
		var tmp := CARPETA + "bajando.tmp"
		_pedir(str(p.get("archivo", "")), func(_b: PackedByteArray) -> void: _con_parche(tmp), tmp)
	else:
		_avisar("Hay una versión nueva del juego (%d). Bájala completa:" % nueva,
			str(_manifiesto.get("completo", "https://ciudad.produccioneschafas.com/")))


func _con_parche(tmp: String) -> void:
	var p: Dictionary = _manifiesto.get("parche", {})
	if _sha256(tmp) != str(p.get("sha256", "")):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		push_warning("Actualizador: el parche bajado no coincide con el manifiesto; se borra")
		return
	var version := int(_manifiesto.get("version", 0))
	var nombre := "parche_%d.pck" % version
	var viejo := str(_leer_estado().get("archivo", ""))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(CARPETA + nombre))
	var f := FileAccess.open(ESTADO, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": version, "base": _base, "motor": _motor(),
		"archivo": nombre, "sha256": str(p.get("sha256", ""))}))
	f.close()
	if viejo != "" and viejo != nombre:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CARPETA + viejo))
	_avisar("Actualización %d lista: se aplica la próxima vez que abras el juego." % version, "")


func _avisar(texto: String, url: String) -> void:
	var capa := CanvasLayer.new()
	capa.layer = 120
	add_child(capa)
	var panel := PanelContainer.new()
	capa.add_child(panel)
	var caja := HBoxContainer.new()
	caja.add_theme_constant_override("separation", 12)
	panel.add_child(caja)
	var l := Label.new()
	l.text = texto
	caja.add_child(l)
	if url != "":
		var b := Button.new()
		b.text = "Descargar"
		b.pressed.connect(func() -> void: OS.shell_open(url))
		caja.add_child(b)
	var x := Button.new()
	x.text = "Cerrar"
	x.pressed.connect(capa.queue_free)
	caja.add_child(x)
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	panel.reset_size()
	panel.position = Vector2((get_viewport().get_visible_rect().size.x - panel.size.x) * 0.5, 24)
	if url == "":
		await get_tree().create_timer(12.0, true).timeout
		if is_instance_valid(capa):
			capa.queue_free()


func _motor() -> String:
	var v := Engine.get_version_info()
	return "%d.%d.%d" % [v.major, v.minor, v.patch]


func _leer_estado() -> Dictionary:
	if not FileAccess.file_exists(ESTADO):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(ESTADO))
	return v if v is Dictionary else {}


func _sha256(ruta: String) -> String:
	var f := FileAccess.open(ruta, FileAccess.READ)
	if f == null:
		return ""
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		h.update(f.get_buffer(1 << 20))
	return h.finish().hex_encode()
