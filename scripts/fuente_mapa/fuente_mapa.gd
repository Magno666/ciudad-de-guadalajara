class_name FuenteMapa
extends Node
## De dónde salen los archivos pesados del mapa (cuadros .scn, relieve .r16,
## silueta .res, intermedio .json). Una sola ruta de código con dos fuentes:
##
## - LOCAL (escritorio, Windows, Android): todo está en el .pck / res://.
##   `FuenteMapa.ruta(r)` devuelve `r` tal cual y nada más cambia.
## - REMOTA (web, o feature "mapa_http", o `-- --mapa-http=URL`): el .pck lleva
##   solo código, recursos compartidos (material, props) y los índices; cada
##   archivo se baja por HTTP la primera vez que alguien lo pide, se escribe en
##   una caché (web: memoria; escritorio: user://cache_mapa) y desde ahí se
##   carga con ResourceLoader / FileAccess como siempre. Mientras no llega,
##   `ruta(r)` devuelve "" (y lo pide): quien llama lo intenta en su siguiente ciclo.
##
## Todo es estático para que lo usen clases sin nodo (Relieve) y herramientas
## con --script (ahí siempre es LOCAL). El nodo que hace las descargas se crea
## solo, colgado de la raíz, la primera vez que hace falta.
##
## MAPA CIFRADO (versión pública, docs/cifrado.md): si el export trae
## LLAVE_SCRIPT (lo genera herramientas/publicar_publico.sh solo durante el
## export cifrado; no está en git), lo que llega del servidor viene cifrado
## (AES-256, herramientas/cifrar_mapa.py) y se descifra en memoria, en un
## hilo, AL RECIBIRLO; la caché de la sesión queda en claro (web: memoria del
## navegador; escritorio: se borra al salir). Sin ese script (privada) todo va
## en claro como siempre.
##
## Prueba (escritorio contra un servidor):
##   KARAVUN_MAPA_AUTH=usuario:contraseña godot res://escenas/Mundo.tscn -- \
##     --mapa-http=https://privado.invalid/mapa/
## Ver docs/mapa_web.md.

const CONFIG := "res://recursos/config_fuente_mapa.tres"
const INDICE_WEB := "res://mapa/web/indice.json"
## Llave del mapa cifrado (solo en los exports públicos; ignorado en git).
const LLAVE_SCRIPT := "res://scripts/fuente_mapa/llave_mapa.gd"
const ACCESO_PRIVADO := "res://scripts/fuente_mapa/acceso_privado.gd"  ## solo en el APK privado
const MAGIA_CIFRADO := "KVC1"   ## encabezado de los archivos cifrados (cifrar_mapa.gd)

const NADA := -2     ## nadie lo ha pedido
const FALTA := -1    ## el servidor no lo tiene (404) o falló todos los reintentos
const BAJANDO := 0   ## en cola o descargando
const LISTO := 1     ## en la caché local

static var _preparado := false
static var _remota := false
static var _cfg: ConfigFuenteMapa
static var _url := ""
static var _version := ""
static var _cache := ""
static var _cache_max := 0
static var _auth := PackedStringArray()
static var _carpetas := {}
static var _yo: FuenteMapa
static var _indice_web = null      # Dictionary o null
static var _con_intermedio = null  # Dictionary Vector2i -> true

## ruta res:// -> {"e": estado, "p": prioridad, "t": último toque (ms), "b": bytes,
## "n": intentos, "f": fijado (contador), "espera": ms hasta el reintento}
static var _items := {}
static var _bytes_cache := 0
static var _llave := PackedByteArray()  # vacía = mapa en claro

## Medición del descifrado (en hilos; ver resumen_descifrado()).
static var descifrados := 0
static var descifrado_us := 0       # suma del tiempo de los hilos
static var descifrado_us_max := 0   # el archivo más tardado
static var descifrado_bytes := 0    # bytes ya descifrados (y descomprimidos)
static var en_claro_con_llave := 0  # llegaron sin cifrar teniendo llave (mapa aún no cambiado)

## Medición (prueba_mapa_remoto, telemetría).
static var bytes_bajados := 0
static var archivos_bajados := 0
static var faltantes := 0
static var errores := 0
static var bytes_por_carpeta := {}

var _cola: Array[String] = []
var _activos := {}   # HTTPRequest -> ruta
var _libres: Array[HTTPRequest] = []
var _reloj_limpieza := 0.0
var _descifrando := {}  # id de WorkerThreadPool -> [ruta, resultado (Array)]


# ---------------------------------------------------------------- API estática

## ¿El mapa sale del servidor? (false = todo local, como siempre)
static func remota() -> bool:
	_preparar()
	return _remota


## ¿Este archivo sale del servidor? (en modo local siempre false)
static func es_remota(r: String) -> bool:
	_preparar()
	if not _remota or not r.begins_with("res://mapa/"):
		return false
	var resto := r.trim_prefix("res://mapa/")
	var barra := resto.find("/")
	if barra < 0 or not _carpetas.has(resto.substr(0, barra)):
		return false
	var nombre := resto.substr(barra + 1)
	if nombre.contains("/"):
		return false  # p. ej. cuadros/props/*.res (van en el .pck)
	for p in _cfg.prefijos_remotos:
		if nombre.begins_with(p):
			return true
	return false


## Ruta desde la que se puede cargar `r` YA (ResourceLoader / FileAccess).
## Local: `r`. Remota: la de la caché si ya llegó; si no, "" y lo pide.
static func ruta(r: String, prioridad := 50.0) -> String:
	if not es_remota(r):
		return r
	var it: Dictionary = _items.get(r, {})
	if not it.is_empty() and it["e"] == LISTO:
		it["t"] = Time.get_ticks_msec()
		return _local(r)
	pedir(r, prioridad)
	return ""


## Estado de `r` (LISTO/BAJANDO/FALTA/NADA). Local: LISTO si existe, si no FALTA.
static func estado(r: String) -> int:
	if not es_remota(r):
		return LISTO if (FileAccess.file_exists(r) or ResourceLoader.exists(r)) else FALTA
	var it: Dictionary = _items.get(r, {})
	return NADA if it.is_empty() else int(it["e"])


## Pide `r` (si no está ya). Menor prioridad = antes. Devuelve el estado.
static func pedir(r: String, prioridad := 50.0) -> int:
	if not es_remota(r):
		return estado(r)
	var ahora := Time.get_ticks_msec()
	var it: Dictionary = _items.get(r, {})
	if it.is_empty():
		if r.begins_with("res://mapa/intermedio/") and not tiene_intermedio(_cuadro_de_nombre(r)):
			_items[r] = {"e": FALTA, "p": prioridad, "t": ahora, "b": 0, "n": 0, "f": 0, "espera": 0}
			return FALTA  # cuadro de puro terreno: no tiene intermedio (no se pide un 404)
		it = {"e": BAJANDO, "p": prioridad, "t": ahora, "b": 0, "n": 0, "f": 0, "espera": 0}
		_items[r] = it
		_nodo()._cola.append(r)
	else:
		it["t"] = ahora
		if it["e"] == BAJANDO:
			it["p"] = minf(float(it["p"]), prioridad)
	return int(it["e"])


## true cuando todos ya están resueltos (LISTO o FALTA); pide los que falten.
static func resueltos(rutas: Array, prioridad := 50.0) -> bool:
	var todos := true
	for r: String in rutas:
		var e := pedir(r, prioridad)
		if e == BAJANDO:
			todos = false
	return todos


## Saca de la cola lo que todavía no empezó a bajar (el jugador ya se alejó).
static func cancelar(r: String) -> void:
	var it: Dictionary = _items.get(r, {})
	if it.is_empty() or it["e"] != BAJANDO or _yo == null:
		return
	if _yo._activos.values().has(r):
		return
	_yo._cola.erase(r)
	_items.erase(r)


## Un archivo fijado no se borra de la caché (lo usa un cuadro cargado).
static func fijar(r: String, si: bool) -> void:
	var it: Dictionary = _items.get(r, {})
	if not it.is_empty():
		it["f"] = maxi(0, int(it["f"]) + (1 if si else -1))
		it["t"] = Time.get_ticks_msec()


## Lee un índice JSON del mapa. En modo remoto con el índice reducido de la web
## (mapa/web/indice.json, lo arma herramientas/publicar_web.sh) se arma desde
## ahí lo que se usa de cuadros/, relieve/ e intermedio/indice.json.
static func leer_indice(r: String) -> Variant:
	_preparar()
	if _remota and _indice_web is Dictionary:
		var w: Dictionary = _indice_web
		match r:
			"res://mapa/cuadros/indice.json":
				return {"aparicion": w["aparicion"], "tamano_cuadro_m": w["tamano_cuadro_m"],
					"cuadros": _pares(w["cuadros"])}
			"res://mapa/relieve/indice.json":
				return w["relieve"]
			"res://mapa/intermedio/indice.json":
				return {"cuadros": _pares(w["intermedio"])}
	if not FileAccess.file_exists(r):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(r))


## ¿El cuadro k tiene mapa/intermedio/c_k.json? (solo para no pedir 404 en remoto)
static func tiene_intermedio(k: Vector2i) -> bool:
	if _con_intermedio == null:
		_con_intermedio = {}
		var ind: Variant = leer_indice("res://mapa/intermedio/indice.json")
		if ind is Dictionary:
			for par in ind.get("cuadros", []):
				_con_intermedio[Vector2i(int(par[0]), int(par[1]))] = true
	return _con_intermedio.has(k)


## Archivos que necesita el cuadro k para meterse al mundo.
static func archivos_cuadro(k: Vector2i) -> Array[String]:
	var lista: Array[String] = ["res://mapa/cuadros/c_%d_%d.scn" % [k.x, k.y],
		"res://mapa/relieve/c_%d_%d.r16" % [k.x, k.y]]
	if remota() and tiene_intermedio(k):
		lista.append("res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y])
	return lista


## ¿El mapa llega cifrado? (export público con llave)
static func cifrado() -> bool:
	_preparar()
	return not _llave.is_empty()


## Una línea para los logs de arranque/prueba ("" si el mapa no va cifrado).
static func resumen_descifrado() -> String:
	if _llave.is_empty():
		return ""
	return "descifrado: %d archivos, %.1f MB, %.0f ms en hilos (máx %.1f ms)%s" % [descifrados,
		descifrado_bytes / 1048576.0, descifrado_us / 1000.0, descifrado_us_max / 1000.0,
		(", %d EN CLARO" % en_claro_con_llave) if en_claro_con_llave > 0 else ""]


static func estadisticas() -> Dictionary:
	return {"remota": remota(), "url": _url, "bytes": bytes_bajados, "archivos": archivos_bajados,
		"faltantes": faltantes, "errores": errores, "cache_bytes": _bytes_cache,
		"cola": _yo._cola.size() if _yo else 0, "activos": _yo._activos.size() if _yo else 0,
		"por_carpeta": bytes_por_carpeta.duplicate(), "cifrado": not _llave.is_empty(),
		"descifrados": descifrados, "descifrado_ms": descifrado_us / 1000.0,
		"descifrado_ms_max": descifrado_us_max / 1000.0, "en_claro_con_llave": en_claro_con_llave}


# ---------------------------------------------------------------- preparación

static func _preparar() -> void:
	if _preparado:
		return
	_preparado = true
	_cfg = load(CONFIG) as ConfigFuenteMapa
	if _cfg == null:
		_cfg = ConfigFuenteMapa.new()
	for c in _cfg.carpetas_remotas:
		_carpetas[c] = true
	var forzada_url := ""
	var forzada_local := false
	var cache_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mapa-http="):
			forzada_url = a.trim_prefix("--mapa-http=")
		elif a == "--mapa-local":
			forzada_local = true
		elif a.begins_with("--mapa-cache="):
			cache_arg = a.trim_prefix("--mapa-cache=")
	# APK privado (herramientas/exportar_apk.sh): URL y acceso de la página privada,
	# en un script que solo existe durante el export (no va en git).
	var privado: Script = load(ACCESO_PRIVADO) if ResourceLoader.exists(ACCESO_PRIVADO) else null
	if privado and forzada_url == "" and not forzada_local:
		forzada_url = str(privado.call("url"))
	var web := OS.has_feature("web")
	_remota = not forzada_local and (forzada_url != "" or (web and _cfg.remota_en_web)
		or (_cfg.feature_remota != "" and OS.has_feature(_cfg.feature_remota)))
	if not _remota:
		return
	if FileAccess.file_exists(INDICE_WEB):
		_indice_web = JSON.parse_string(FileAccess.get_file_as_string(INDICE_WEB))
	_url = forzada_url if forzada_url != "" else _cfg.url_base
	if _url == "" and not web:
		_url = _cfg.url_escritorio  # demo de escritorio (feature remoto, sin --mapa-http=)
	if _url == "" and web:
		var pagina: Variant = JavaScriptBridge.eval("location.origin + location.pathname", true)
		if pagina is String and str(pagina).begins_with("http"):
			_url = str(pagina).substr(0, str(pagina).rfind("/") + 1) + _cfg.carpeta_url
		else:
			push_error("FuenteMapa: no pude leer la URL de la página; pon url_base en %s" % CONFIG)
	elif web and not _url.begins_with("http"):  # --mapa-http=carpeta/ relativa a la página (pruebas)
		var pagina: Variant = JavaScriptBridge.eval("location.origin + location.pathname", true)
		if pagina is String:
			_url = str(pagina).substr(0, str(pagina).rfind("/") + 1) + _url
	if not _url.ends_with("/"):
		_url += "/"
	_version = _calcular_version()
	_llave = _leer_llave()
	if not _llave.is_empty():
		_version += "c"  # otras URL: que ninguna caché HTTP (navegador, Cloudflare) mezcle claro y cifrado
	_cache = cache_arg if cache_arg != "" else (_cfg.carpeta_cache_web if web else _cfg.carpeta_cache_escritorio)
	_cache_max = int((_cfg.cache_max_mb_web if web else _cfg.cache_max_mb_escritorio) * 1048576.0)
	if web and PerfilCelular.activo():  # la caché web vive en la RAM del navegador
		var cc := PerfilCelular.config()
		_cache_max = mini(_cache_max, int(cc.cache_mapa_mb * 1048576.0))
		_cfg = _cfg.duplicate() as ConfigFuenteMapa
		_cfg.simultaneas = cc.descargas_simultaneas
	var auth := OS.get_environment("KARAVUN_MAPA_AUTH")  # solo pruebas de escritorio; no se imprime
	if auth == "" and privado:
		auth = str(privado.call("acceso"))
	if auth != "":
		_auth = PackedStringArray(["Authorization: Basic " + Marshalls.utf8_to_base64(auth)])
	_vaciar_cache()
	print("FuenteMapa: mapa REMOTO%s desde %s (versión %s, caché %s, %d MB)" % [
		" CIFRADO" if not _llave.is_empty() else "", _url, _version, _cache, _cache_max / 1048576])


## La llave del mapa cifrado (32 bytes) si el export la trae; si no, vacía.
static func _leer_llave() -> PackedByteArray:
	if not ResourceLoader.exists(LLAVE_SCRIPT):
		return PackedByteArray()
	var s: Script = load(LLAVE_SCRIPT)
	var llave: PackedByteArray = str(s.call("llave")).hex_decode() if s else PackedByteArray()
	if llave.size() != 32:
		push_error("FuenteMapa: la llave del mapa no es de 32 bytes; el mapa se leerá en claro")
		return PackedByteArray()
	return llave


## Cambia cuando cambia el mapa publicado: va en la URL (?v=) para que la caché
## HTTP del navegador no sirva cuadros de otra versión.
static func _calcular_version() -> String:
	if _indice_web is Dictionary and _indice_web.has("version"):
		return str(_indice_web["version"])
	var s := ""
	for r in ["res://mapa/cuadros/indice.json", "res://mapa/silueta/indice.json", "res://mapa/relieve/indice.json"]:
		if FileAccess.file_exists(r):
			s += FileAccess.get_md5(r)
	return s.md5_text().substr(0, 12)


## La caché es de esta sesión (la persistencia entre sesiones la da la caché HTTP
## del navegador): al arrancar se borran los archivos del mapa que hubiera.
static func _vaciar_cache() -> void:
	for c in _carpetas:
		var dir := _cache.path_join(c)
		DirAccess.make_dir_recursive_absolute(dir)
		for f in DirAccess.get_files_at(dir):
			for p in _cfg.prefijos_remotos:
				if f.begins_with(p):
					DirAccess.remove_absolute(dir.path_join(f))
					break


static func _local(r: String) -> String:
	return _cache.path_join(r.trim_prefix("res://mapa/"))


## "res://mapa/x/c_3_-4.json" -> Vector2i(3, -4)
static func _cuadro_de_nombre(r: String) -> Vector2i:
	var partes := r.get_file().get_basename().split("_")
	return Vector2i(int(partes[1]), int(partes[2])) if partes.size() == 3 else Vector2i(1 << 30, 0)


static func _pares(plano: Array) -> Array:
	var lista := []
	lista.resize(plano.size() / 2)
	for n in lista.size():
		lista[n] = [plano[2 * n], plano[2 * n + 1]]
	return lista


static func _nodo() -> FuenteMapa:
	if _yo == null:
		_yo = FuenteMapa.new()
		_yo.name = "FuenteMapa"
		_yo.process_mode = Node.PROCESS_MODE_ALWAYS
		var arbol := Engine.get_main_loop() as SceneTree
		arbol.root.add_child.call_deferred(_yo)
	return _yo


# ---------------------------------------------------------------- descargas (nodo)

func _process(delta: float) -> void:
	var ahora := Time.get_ticks_msec()
	var caduca := int(_cfg.caducidad_cola_s * 1000.0)
	# lo que nadie volvió a pedir se descarta
	for i in range(_cola.size() - 1, -1, -1):
		var r := _cola[i]
		var it: Dictionary = _items[r]
		if ahora - int(it["t"]) > caduca and int(it["f"]) == 0:
			_cola.remove_at(i)
			_items.erase(r)
	while _activos.size() < _cfg.simultaneas and not _cola.is_empty():
		var mejor := -1
		for i in _cola.size():
			var it: Dictionary = _items[_cola[i]]
			if int(it["espera"]) > ahora:
				continue
			if mejor < 0 or float(it["p"]) < float(_items[_cola[mejor]]["p"]):
				mejor = i
		if mejor < 0:
			break
		var r := _cola[mejor]
		_cola.remove_at(mejor)
		_empezar(r)
	if not _descifrando.is_empty():
		_revisar_descifrados()
	_reloj_limpieza += delta
	if _reloj_limpieza > 2.0:
		_reloj_limpieza = 0.0
		_limpiar_cache()


func _empezar(r: String) -> void:
	var h: HTTPRequest
	if _libres.is_empty():
		h = HTTPRequest.new()
		h.timeout = _cfg.tiempo_max_s
		h.download_chunk_size = 262144
		# En la web el navegador ya descomprime (fetch); si Godot también lo
		# intentara con la cabecera Content-Encoding que sí ve, rompería el cuerpo.
		h.accept_gzip = not OS.has_feature("web")
		add_child(h)
		h.request_completed.connect(_terminado.bind(h))
	else:
		h = _libres.pop_back()
	_activos[h] = r
	_items[r]["n"] = int(_items[r]["n"]) + 1
	var url := _url + r.trim_prefix("res://mapa/") + "?v=" + _version
	var err := h.request(url, _auth)
	if err != OK:
		_activos.erase(h)
		_libres.append(h)
		_fallo(r, "request() = %d" % err)


func _terminado(resultado: int, codigo: int, _cab: PackedStringArray, cuerpo: PackedByteArray, h: HTTPRequest) -> void:
	var r: String = _activos.get(h, "")
	_activos.erase(h)
	_libres.append(h)
	if r == "" or not _items.has(r):
		return
	var it: Dictionary = _items[r]
	if resultado == HTTPRequest.RESULT_SUCCESS and codigo == 200 and not _llave.is_empty():
		# se descifra en un hilo; queda BAJANDO hasta que _revisar_descifrados() lo guarde
		var res := [ERR_BUSY, false, PackedByteArray(), 0]  # error, ¿llegó en claro?, datos, µs
		var id := WorkerThreadPool.add_task(_tarea_descifrar.bind(cuerpo, res), false, "descifrar mapa")
		_descifrando[id] = [r, res, cuerpo.size()]
		return
	if resultado == HTTPRequest.RESULT_SUCCESS and codigo == 200:
		var destino := _local(r)
		var parte := destino + ".parte"
		var f := FileAccess.open(parte, FileAccess.WRITE)
		if f == null:
			_fallo(r, "no se pudo escribir %s (%d)" % [parte, FileAccess.get_open_error()])
			return
		f.store_buffer(cuerpo)
		f.close()
		DirAccess.rename_absolute(parte, destino)
		_listo(r, cuerpo.size(), cuerpo.size())
	elif resultado == HTTPRequest.RESULT_SUCCESS and codigo == 404:
		it["e"] = FALTA
		faltantes += 1
	else:
		if codigo == 401 or codigo == 403:
			push_error("FuenteMapa: el servidor pide contraseña (%d) para %s" % [codigo, r])
		_fallo(r, "resultado %d, HTTP %d" % [resultado, codigo])


## Marca `r` como ya en la caché local (en_disco: bytes en la caché; bajados: por la red).
func _listo(r: String, en_disco: int, bajados: int) -> void:
	var it: Dictionary = _items[r]
	it["e"] = LISTO
	it["b"] = en_disco
	it["t"] = Time.get_ticks_msec()
	_bytes_cache += en_disco
	bytes_bajados += bajados
	archivos_bajados += 1
	var carpeta := r.trim_prefix("res://mapa/").get_slice("/", 0)
	bytes_por_carpeta[carpeta] = int(bytes_por_carpeta.get(carpeta, 0)) + bajados


## Descifra un archivo del mapa cifrado (formato "KVC1", ver
## scripts/herramientas/cifrar_mapa.gd): todo en memoria (AESContext, CBC), así
## corre en un hilo sin tocar archivos (en la web cada operación de archivo
## desde un hilo espera al hilo principal). Si `cuerpo` no viene cifrado lo
## devuelve igual. res = [error, ¿llegó en claro?]. Vacío si falla.
static func descifrar(cuerpo: PackedByteArray, llave: PackedByteArray, res: Array) -> PackedByteArray:
	res[1] = not (cuerpo.size() >= 48 and cuerpo.slice(0, 4).get_string_from_ascii() == MAGIA_CIFRADO)
	if res[1]:
		res[0] = OK
		return cuerpo
	var banderas := cuerpo.decode_u32(4)
	var carga := cuerpo.decode_u32(8)
	var original := cuerpo.decode_u32(12)
	var cifrado_ := cuerpo.slice(48)
	if cifrado_.size() % 16 != 0 or carga > cifrado_.size():
		res[0] = ERR_FILE_CORRUPT
		return PackedByteArray()
	var aes := AESContext.new()
	if aes.start(AESContext.MODE_CBC_DECRYPT, llave, cuerpo.slice(16, 32)) != OK:
		res[0] = ERR_INVALID_PARAMETER
		return PackedByteArray()
	var datos := aes.update(cifrado_)
	aes.finish()
	datos.resize(carga)
	var md5 := HashingContext.new()
	md5.start(HashingContext.HASH_MD5)
	md5.update(datos)
	if md5.finish() != cuerpo.slice(32, 48):
		res[0] = ERR_FILE_CORRUPT  # otra llave o archivo dañado
		return PackedByteArray()
	if banderas & 1:
		datos = datos.decompress(original, FileAccess.COMPRESSION_ZSTD)
		if datos.size() != original:
			res[0] = ERR_FILE_CORRUPT
			return PackedByteArray()
	res[0] = OK
	return datos


## (hilo) res = [error, ¿en claro?, datos, µs]
static func _tarea_descifrar(cuerpo: PackedByteArray, res: Array) -> void:
	var t0 := Time.get_ticks_usec()
	res[2] = descifrar(cuerpo, _llave, res)
	res[3] = Time.get_ticks_usec() - t0


func _revisar_descifrados() -> void:
	for id: int in _descifrando.keys():
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var r: String = _descifrando[id][0]
		var res: Array = _descifrando[id][1]
		var bajados: int = _descifrando[id][2]
		_descifrando.erase(id)
		if not _items.has(r) or _items[r]["e"] == LISTO:
			continue  # ya no se quiere (o se volvió a pedir y otro llegó antes)
		if res[0] != OK:
			push_error("FuenteMapa: no pude descifrar %s (error %d)" % [r, res[0]])
			_fallo(r, "descifrado %d" % res[0])
			continue
		var datos: PackedByteArray = res[2]
		# escribir en la caché aquí (hilo principal): en la web es copiar a memoria
		var destino := _local(r)
		var f := FileAccess.open(destino + ".parte", FileAccess.WRITE)
		if f == null:
			_fallo(r, "no se pudo escribir %s (%d)" % [destino, FileAccess.get_open_error()])
			continue
		f.store_buffer(datos)
		f.close()
		DirAccess.rename_absolute(destino + ".parte", destino)
		descifrados += 1
		descifrado_us += int(res[3])
		descifrado_us_max = maxi(descifrado_us_max, int(res[3]))
		descifrado_bytes += datos.size()
		if res[1]:
			if en_claro_con_llave == 0:
				push_warning("FuenteMapa: el servidor manda el mapa EN CLARO (%s); se usa así" % r)
			en_claro_con_llave += 1
		_listo(r, datos.size(), bajados)


## El escritorio guarda la caché en disco: con el mapa cifrado no se deja en claro al salir.
func _exit_tree() -> void:
	for id: int in _descifrando:
		WorkerThreadPool.wait_for_task_completion(id)
	_descifrando.clear()
	if not _llave.is_empty() and not OS.has_feature("web"):
		_vaciar_cache()


func _fallo(r: String, por_que: String) -> void:
	var it: Dictionary = _items[r]
	if int(it["n"]) <= _cfg.reintentos:
		it["espera"] = Time.get_ticks_msec() + int(_cfg.espera_reintento_s * 1000.0 * pow(2.0, int(it["n"]) - 1))
		it["t"] = Time.get_ticks_msec()
		_cola.append(r)
		return
	# se olvida: si alguien lo sigue necesitando lo vuelve a pedir (y se reintenta otra vez)
	errores += 1
	_items.erase(r)
	push_warning("FuenteMapa: no se pudo bajar %s (%s); se reintentará si se vuelve a pedir" % [r, por_que])


## Borra de la caché lo más viejo cuando se pasa del tope. No borra lo fijado
## (cuadros cargados), lo usado hace poco ni el relieve (es chico y Relieve lo
## vuelve a leer del disco cuando vacía su caché).
func _limpiar_cache() -> void:
	if _bytes_cache <= _cache_max:
		return
	var ahora := Time.get_ticks_msec()
	var gracia := int(_cfg.cache_gracia_s * 1000.0)
	var candidatos := []
	for r: String in _items:
		var it: Dictionary = _items[r]
		if it["e"] == LISTO and int(it["f"]) == 0 and ahora - int(it["t"]) > gracia and not r.ends_with(".r16"):
			candidatos.append([int(it["t"]), r])
	candidatos.sort()
	var meta := int(_cache_max * 0.85)
	for c in candidatos:
		if _bytes_cache <= meta:
			break
		var r: String = c[1]
		DirAccess.remove_absolute(_local(r))
		_bytes_cache -= int(_items[r]["b"])
		_items.erase(r)
