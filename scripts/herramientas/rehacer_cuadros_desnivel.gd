extends SceneTree
## Rehace SOLO los cuadros con pasos a desnivel (docs/pasos_desnivel.md), con el
## mismo código de construcción que generar_cuadros.gd (se compila una copia con
## su _init cortado, igual que rehacer_cuadros_monumentos.gd) y la MISMA huella
## de reuso, así una corrida completa después los reconoce como al día.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 \
##     --script res://scripts/herramientas/rehacer_cuadros_desnivel.gd -- \
##     --lista=/ruta/cuadros.txt [--intermedio=/ruta/intermedio] [--salida=/ruta] [--aplicar]
##
## --lista: un cuadro "i_j" por renglón (o --cuadros=i_j,…).
## --intermedio: de dónde leer los c_i_j.json (por omisión res://mapa/intermedio).
## --salida: escribe los .scn ahí (pruebas; no toca el mapa).
## --aplicar: escribe EN SU LUGAR en mapa/cuadros (cada uno a .tmp y renombre) y
##   al final reescribe mapa/cuadros/indice.json con sus huellas nuevas.
## --aplicar --instalar=<carpeta>: NO construye; pone los .scn ya hechos con
##   --salida=<carpeta> y los JSON de --intermedio en el mapa (cada uno a .tmp y
##   renombre, JSON y .scn del mismo cuadro juntos) y reescribe las huellas. Así
##   el cambio en vivo dura segundos en lugar de lo que tarda construir.
## SIEMPRE con ventana (xvfb-run), NUNCA con --headless: el servidor de render
## dummy deja en cero las MultiMesh del mobiliario al guardar.

const GENERADOR := "res://scripts/herramientas/generar_cuadros.gd"
const CORTE := "\tvar indice: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(\"res://mapa/intermedio/indice.json\"))"
const FINAL := "res://mapa/cuadros"
const MATERIAL := "res://recursos/mat_ciudad.tres"

var gen: Object
var tam := 250.0


func _cargar_generador() -> bool:
	var txt := FileAccess.get_file_as_string(GENERADOR)
	if txt.count(CORTE) != 1:
		push_error("generar_cuadros.gd cambió (no encuentro dónde cortar su _init): revisar esta herramienta.")
		return false
	var gs := GDScript.new()
	gs.source_code = txt.replace(CORTE, "\treturn  # (rehacer_cuadros_desnivel: solo la config)\n" + CORTE)
	if gs.reload() != OK:
		push_error("No compiló la copia de generar_cuadros.gd")
		return false
	gen = gs.new()
	tam = float(gen.get("tam"))
	return true


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		push_error("Corre con ventana (xvfb-run), no con --headless: las MultiMesh se guardarían en cero.")
		quit(1)
		return
	var salida := ""
	var inter := "res://mapa/intermedio"
	var aplicar := args.has("--aplicar")
	var instalar := ""
	var lista: Array[Vector2i] = []
	for a in args:
		if a.begins_with("--salida="):
			salida = a.trim_prefix("--salida=")
		elif a.begins_with("--instalar="):
			instalar = a.trim_prefix("--instalar=")
		elif a.begins_with("--intermedio="):
			inter = a.trim_prefix("--intermedio=")
		elif a.begins_with("--cuadros="):
			for c in a.trim_prefix("--cuadros=").split(",", false):
				var ij := c.split("_")
				lista.append(Vector2i(int(ij[0]), int(ij[1])))
		elif a.begins_with("--lista="):
			for c in FileAccess.get_file_as_string(a.trim_prefix("--lista=")).split("\n", false):
				var ij := c.strip_edges().split("_")
				if ij.size() == 2:
					lista.append(Vector2i(int(ij[0]), int(ij[1])))
	if salida.is_empty() == not aplicar:
		push_error("Usa --salida=<carpeta> (prueba) o --aplicar (en el mapa), uno de los dos.")
		quit(1)
		return
	var salida_pg := []
	OS.execute("pgrep", ["-f", "godot.*--script.*generar_(cuadros|silueta)"], salida_pg)
	if aplicar and not str(salida_pg[0] if not salida_pg.is_empty() else "").strip_edges().is_empty():
		push_error("Hay un generador del mapa corriendo: no se toca nada.")
		quit(1)
		return
	if not _cargar_generador():
		quit(1)
		return
	var indice_final: Dictionary = {}
	var viejas: Dictionary = {}
	if aplicar:
		var vi: Variant = JSON.parse_string(FileAccess.get_file_as_string(FINAL + "/indice.json"))
		if not vi is Dictionary:
			push_error("No hay %s/indice.json" % FINAL)
			quit(1)
			return
		indice_final = vi
		viejas = indice_final.get("huellas", {})
	else:
		DirAccess.make_dir_recursive_absolute(salida)
	var base := ""
	for r in ["res://scripts/herramientas/generar_cuadros.gd", "res://mapa/config_mapa.json",
			"res://scripts/props/props.gd", "res://scripts/relieve.gd", MATERIAL,
			"res://scripts/monumentos/exclusion_monumentos.gd", "res://scripts/props/arroyo_calles.gd",
			"res://scripts/props/mobiliario_arroyo.gd", "res://scripts/mapa/pasos_desnivel.gd"]:
		base += FileAccess.get_file_as_string(r).md5_text()
	var mat: Material = load(MATERIAL)
	var props: Dictionary = gen.get("_mallas_props")
	for que in gen.get_script().get_script_constant_map()["TIPOS_PROPS"]:  # ya publicadas: no se reescriben
		props[que] = load("%s/props/%s.res" % [FINAL, que])
	var stats := {"edificios": 0, "fallidos": 0, "triangulos": 0, "arboles": 0, "tiendas": 0, "reales": 0, "denue": 0,
		"triangulos_mob": 0, "triangulos_piso": 0, "vertices": 0, "monumento": 0}
	var vacio := {"calles": [], "areas": [], "edificios": [], "arboles": [], "cruces": []}
	var t0 := Time.get_ticks_msec()
	var hechos := 0
	for k in lista:
		var clave := "%d_%d" % [k.x, k.y]
		if aplicar and not viejas.has(clave):
			print("  (c_%s no está en el mapa publicado: se salta)" % clave)
			continue
		var ruta_i := "%s/c_%d_%d.json" % [inter, k.x, k.y]
		var texto := FileAccess.get_file_as_string(ruta_i) if FileAccess.file_exists(ruta_i) else ""
		var d: Dictionary = vacio
		if not texto.is_empty():
			d = JSON.parse_string(texto)
		if not instalar.is_empty():
			var hecho := "%s/c_%d_%d.scn" % [instalar, k.x, k.y]
			if texto.is_empty() or not FileAccess.file_exists(hecho):
				push_error("Falta %s o su JSON: no se instala." % hecho)
				continue
			if not _copiar(ruta_i, "res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y]) \
					or not _copiar(hecho, FINAL + "/c_%d_%d.scn" % [k.x, k.y]):
				push_error("No se pudo instalar c_%s" % clave)
				quit(1)
				return
			viejas[clave] = _huella(base, k.x, k.y, texto)
			hechos += 1
			continue
		var escena: Node3D = gen.call("_construir", k.x, k.y, d, mat, stats)
		var empaque := PackedScene.new()
		empaque.pack(escena)
		escena.free()
		if aplicar:
			var destino := FINAL + "/c_%d_%d.scn" % [k.x, k.y]
			var tmp := FINAL + "/c_%d_%d.tmp.scn" % [k.x, k.y]
			if ResourceSaver.save(empaque, tmp, ResourceSaver.FLAG_COMPRESS) != OK:
				push_error("No se guardó %s" % tmp)
				quit(1)
				return
			DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(destino))
			viejas[clave] = _huella(base, k.x, k.y, texto)
		else:
			if ResourceSaver.save(empaque, "%s/c_%d_%d.scn" % [salida, k.x, k.y], ResourceSaver.FLAG_COMPRESS) != OK:
				push_error("No se guardó c_%s" % clave)
		hechos += 1
		if hechos % 25 == 0:
			print("  %d/%d (%.0f s)" % [hechos, lista.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	if aplicar:
		indice_final["huellas"] = viejas
		var tmp_i := FINAL + "/indice.json.tmp"
		var f := FileAccess.open(tmp_i, FileAccess.WRITE)
		f.store_string(JSON.stringify(indice_final))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_i), ProjectSettings.globalize_path(FINAL + "/indice.json"))
	var pd: Object = gen.get("_pd")
	print("Pasos a desnivel: %d cuadros rehechos, %s; %d triángulos, %.1f s" % [hechos, pd.get("stats"), stats["triangulos"],
		(Time.get_ticks_msec() - t0) / 1000.0])
	quit()


## Copia a <destino>.tmp y renombra (el juego/nginx nunca ven un archivo a medias).
func _copiar(origen: String, destino: String) -> bool:
	var datos := FileAccess.get_file_as_bytes(origen)
	if datos.is_empty():
		return false
	var tmp := destino + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(datos)
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(destino)) == OK


## La misma huella de reuso que generar_cuadros.gd.
func _huella(base: String, i: int, j: int, texto: String) -> String:
	var ruta_r := "res://mapa/relieve/c_%d_%d.r16" % [i, j]
	var rel_b := FileAccess.get_file_as_bytes(ruta_r) if FileAccess.file_exists(ruta_r) else PackedByteArray()
	return (base + texto + Marshalls.raw_to_base64(rel_b).md5_text() + ExclusionMonumentos.firma_cuadro(i, j, tam)).md5_text()
