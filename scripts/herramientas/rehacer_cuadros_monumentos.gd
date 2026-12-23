extends SceneTree
## Rehace EN SU LUGAR solo los cuadros del mapa que tocan las huellas de los
## monumentos (mapa/monumentos/monumentos.json) y cuya huella de reuso cambió,
## sin pasar por la regeneración completa (65 mil cuadros, varios GB y mucha RAM
## en el servidor compartido). Mismo código de construcción que
## generar_cuadros.gd y la MISMA huella de reuso, así que una corrida completa
## después los reconoce como al día. OJO: generar_cuadros.gd hace TODO en su
## _init() (no se puede extender ni instanciar: correría la generación completa);
## aquí se compila en memoria una copia de su código con el _init cortado justo
## después de leer la config, y se usan sus funciones (_construir) tal cual.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 \
##     --script res://scripts/herramientas/rehacer_cuadros_monumentos.gd [-- --aplicar] [--ids=a,b] [--cuadros=i_j,…] [--forzar]
## (--cuadros= agrega cuadros a mano, p. ej. los que tocó mapa/plazas_relaciones.py.
## --todos rehace los candidatos aunque su huella no cambie: para reparar cuadros
## que se guardaron con --headless, que deja en cero las MultiMesh del mobiliario.)
## SIEMPRE con ventana (xvfb-run), NUNCA con --headless.
##
## Sin --aplicar solo dice qué cuadros cambiarían y revisa que los cuadros
## vecinos (que no tocan monumentos) tengan la misma huella que el mapa
## publicado (si no, el mapa se generó con otro código y NO conviene mezclar;
## --forzar lo salta cuando lo distinto no cambia la geometría: p. ej. el 2026-12-20
## solo difería scripts/relieve.gd por la descarga web, que no toca los cuadros).
## Con --aplicar escribe cada cuadro en un .tmp y lo cambia por el bueno; al
## final reescribe mapa/cuadros/indice.json con las huellas nuevas (también por
## renombre). Mapa web: luego publicar (herramientas/publicar_web.sh).


const GENERADOR := "res://scripts/herramientas/generar_cuadros.gd"
const CORTE := "\tvar indice: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(\"res://mapa/intermedio/indice.json\"))"
const FINAL := "res://mapa/cuadros"
const MATERIAL := "res://recursos/mat_ciudad.tres"

var gen: Object  # copia en memoria de generar_cuadros.gd, solo con la config cargada
var tam := 250.0


## Compila generar_cuadros.gd con un `return` antes de su bucle de generación.
func _cargar_generador() -> bool:
	var txt := FileAccess.get_file_as_string(GENERADOR)
	if txt.count(CORTE) != 1 or not txt.contains('const FINAL := "%s"' % FINAL) or not txt.contains('MATERIAL := "%s"' % MATERIAL):
		push_error("generar_cuadros.gd cambió (no encuentro dónde cortar su _init): revisar esta herramienta.")
		return false
	var gs := GDScript.new()
	gs.source_code = txt.replace(CORTE, "\treturn  # (rehacer_cuadros_monumentos: solo la config)\n" + CORTE)
	if gs.reload() != OK:
		push_error("No compiló la copia de generar_cuadros.gd")
		return false
	gen = gs.new()
	tam = float(gen.get("tam"))
	return true


func _initialize() -> void:
	var aplicar := OS.get_cmdline_user_args().has("--aplicar")
	var ids := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
	if pgrep_generador():
		push_error("Hay un generador del mapa corriendo: no se toca nada.")
		quit(1)
		return
	if not _cargar_generador():
		quit(1)
		return
	var vi: Variant = JSON.parse_string(FileAccess.get_file_as_string(FINAL + "/indice.json"))
	if not vi is Dictionary:
		push_error("No hay %s/indice.json" % FINAL)
		quit(1)
		return
	var indice_final: Dictionary = vi
	var viejas: Dictionary = indice_final.get("huellas", {})
	var base := ""
	for r in ["res://scripts/herramientas/generar_cuadros.gd", "res://mapa/config_mapa.json",
			"res://scripts/props/props.gd", "res://scripts/relieve.gd", MATERIAL,
			"res://scripts/monumentos/exclusion_monumentos.gd"]:
		base += FileAccess.get_file_as_string(r).md5_text()
	# cuadros que tocan una huella o plaza de monumento (con 10 m de holgura)
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/monumentos/monumentos.json"))
	var candidatos := {}
	for m: Dictionary in datos["monumentos"]:
		if not ids.is_empty() and not ids.has(str(m["id"])):
			continue
		for clave in ["exclusion", "plazas"]:
			for pol in m.get(clave, []):
				var caja := Rect2(Vector2(pol[0][0], pol[0][1]), Vector2.ZERO)
				for q in pol:
					caja = caja.expand(Vector2(float(q[0]), float(q[1])))
				caja = caja.grow(10.0)
				for i in range(floori(caja.position.x / tam), floori(caja.end.x / tam) + 1):
					for j in range(floori(caja.position.y / tam), floori(caja.end.y / tam) + 1):
						candidatos["%d_%d" % [i, j]] = Vector2i(i, j)
	# cuadros pedidos a mano (p. ej. los que cambió mapa/plazas_relaciones.py)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cuadros="):
			for c in a.trim_prefix("--cuadros=").split(",", false):
				var ij := c.split("_")
				candidatos[c] = Vector2i(int(ij[0]), int(ij[1]))
	var cambiados: Array[Vector2i] = []
	var nuevas := {}
	for clave: String in candidatos:
		if not viejas.has(clave):
			continue  # fuera del mapa publicado
		var k: Vector2i = candidatos[clave]
		var h := _huella(base, k.x, k.y)
		nuevas[clave] = h
		if h != viejas[clave] or OS.get_cmdline_user_args().has("--todos"):
			cambiados.append(k)
	# control: vecinos de los candidatos que NO cambian de firma deben coincidir
	var revisados := 0
	var distintos := 0
	for clave: String in candidatos:
		var k: Vector2i = candidatos[clave]
		for v in [Vector2i(k.x + 3, k.y), Vector2i(k.x - 3, k.y), Vector2i(k.x, k.y + 3)]:
			var cv := "%d_%d" % [v.x, v.y]
			if candidatos.has(cv) or not viejas.has(cv) or ExclusionMonumentos.firma_cuadro(v.x, v.y, tam) != "":
				continue
			revisados += 1
			if _huella(base, v.x, v.y) != viejas[cv]:
				distintos += 1
	print("Candidatos %d, cambian %d: %s" % [candidatos.size(), cambiados.size(), cambiados])
	print("Control: %d cuadros vecinos sin monumentos, %d con huella distinta a la publicada" % [revisados, distintos])
	if distintos > 0 and not OS.get_cmdline_user_args().has("--forzar"):
		push_error("El mapa publicado no se generó con este código/config: corre la regeneración completa (mapa/generar.sh)"
			+ " o, si sabes que lo distinto no cambia la geometría, repite con --forzar.")
		quit(1)
		return
	if not aplicar or cambiados.is_empty():
		quit()
		return
	var mat: Material = load(MATERIAL)
	var props: Dictionary = gen.get("_mallas_props")
	for que in gen.get_script().get_script_constant_map()["TIPOS_PROPS"]:  # las mallas compartidas ya están publicadas: no se reescriben
		props[que] = load("%s/props/%s.res" % [FINAL, que])
	var stats := {"edificios": 0, "fallidos": 0, "triangulos": 0, "arboles": 0, "tiendas": 0, "reales": 0, "denue": 0,
		"triangulos_mob": 0, "triangulos_piso": 0, "vertices": 0, "monumento": 0}
	var vacio := {"calles": [], "areas": [], "edificios": [], "arboles": [], "cruces": []}
	for k in cambiados:
		var ruta_i := "res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y]
		var d: Dictionary = vacio
		if FileAccess.file_exists(ruta_i):
			d = JSON.parse_string(FileAccess.get_file_as_string(ruta_i))
		var escena: Node3D = gen.call("_construir", k.x, k.y, d, mat, stats)
		var empaque := PackedScene.new()
		empaque.pack(escena)
		escena.free()
		var destino := FINAL + "/c_%d_%d.scn" % [k.x, k.y]
		var tmp := FINAL + "/c_%d_%d.tmp.scn" % [k.x, k.y]
		if ResourceSaver.save(empaque, tmp, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("No se guardó %s" % tmp)
			quit(1)
			return
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(destino))
		viejas["%d_%d" % [k.x, k.y]] = nuevas["%d_%d" % [k.x, k.y]]
		print("  rehecho c_%d_%d" % [k.x, k.y])
	indice_final["huellas"] = viejas
	var tmp_i := FINAL + "/indice.json.tmp"
	var f := FileAccess.open(tmp_i, FileAccess.WRITE)
	f.store_string(JSON.stringify(indice_final))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_i), ProjectSettings.globalize_path(FINAL + "/indice.json"))
	print("Monumentos: %d edificios quitados; %d cuadros rehechos." % [stats["monumento"], cambiados.size()])
	quit()


## La misma huella de reuso que generar_cuadros.gd.
func _huella(base: String, i: int, j: int) -> String:
	var ruta_i := "res://mapa/intermedio/c_%d_%d.json" % [i, j]
	var texto := FileAccess.get_file_as_string(ruta_i) if FileAccess.file_exists(ruta_i) else ""
	var ruta_r := "res://mapa/relieve/c_%d_%d.r16" % [i, j]
	var rel_b := FileAccess.get_file_as_bytes(ruta_r) if FileAccess.file_exists(ruta_r) else PackedByteArray()
	return (base + texto + Marshalls.raw_to_base64(rel_b).md5_text() + ExclusionMonumentos.firma_cuadro(i, j, tam)).md5_text()


func pgrep_generador() -> bool:
	var salida := []
	OS.execute("pgrep", ["-f", "godot.*--script.*generar_(cuadros|silueta)"], salida)
	return not str(salida[0] if not salida.is_empty() else "").strip_edges().is_empty()
