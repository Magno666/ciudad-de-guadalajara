extends SceneTree
## Cuenta, SIN correr el juego, los árboles cuya base cae en el arroyo vehicular
## de una calle (ArroyoCalles) dentro de un radio del centro (origen = Catedral),
## por fuente (docs/arboles_calle.md):
##  - banqueta: MultiMesh Mob_arbol horneada en mapa/cuadros/c_I_J.scn
##    (generar_cuadros.gd, _mobiliario_banqueta);
##  - osm: "arboles" de mapa/intermedio/c_I_J.json (parques y plazas de OSM,
##    importar_osm.py arboles_en_areas) que pone ArbolesOsm.
## Aplica las mismas exclusiones que ArbolesOsm: monumentos y la de
## TransporteVisible (vía a nivel, columnas, carril del Macrobús), armando su
## índice sin el resto del nodo.
## «antes» = lo que se plantaba hasta hoy; «después» = lo que queda con el
## filtro de ArbolesOsm (ArroyoCalles.en_arroyo).
##   godot --headless -s res://scripts/herramientas/contar_arboles_calle.gd -- \
##     [--radio=8000] [--salida=/ruta/conteo.json]

var radio := 8000.0
var salida := ""
var us_preparar := 0
var n_preparar := 0
var us_consulta := 0
var n_consulta := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--radio="):
			radio = float(a.trim_prefix("--radio="))
		elif a.begins_with("--salida="):
			salida = a.trim_prefix("--salida=")
	var t0 := Time.get_ticks_msec()
	var tam := 250.0
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	if cfg is Dictionary:
		tam = float(cfg.get("tamano_cuadro_m", 250.0))
	ArroyoCalles.tam = tam
	var tv := TransporteVisible.new()
	tv.config = load("res://recursos/transporte/config_transporte.tres")
	if tv.call("_cargar"):
		tv.call("_indexar")
	print("contar_arboles_calle: exclusión de TransporteVisible lista (%s)" % [TransporteVisible.excluido(Vector2(700.0, -130.0))])
	var n := ceili(radio / tam) + 1
	var cuadros: Array[Vector2i] = []
	var arboles_osm := {}
	# 1) registrar las calles de todos (más un anillo de vecinos)
	for i in range(-n - 1, n + 2):
		for j in range(-n - 1, n + 2):
			var ruta := "res://mapa/intermedio/c_%d_%d.json" % [i, j]
			if not FileAccess.file_exists(ruta):
				continue
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
			if not d is Dictionary:
				continue
			var tp := Time.get_ticks_usec()
			var datos := ArroyoCalles.preparar(d.get("calles", []), d.get("cruces", []))
			us_preparar += Time.get_ticks_usec() - tp
			n_preparar += 1
			ArroyoCalles.registrar(Vector2i(i, j), datos)
			if _toca(Vector2i(i, j), tam):
				cuadros.append(Vector2i(i, j))
				arboles_osm[Vector2i(i, j)] = d.get("arboles", [])
	print("contar_arboles_calle: %d cuadros a ≤ %.0f m, %d con calles registradas (%d ms)" % [
		cuadros.size(), radio, ArroyoCalles.cuantos(), Time.get_ticks_msec() - t0])
	var res := {"radio_m": radio, "cuadros": cuadros.size(), "fuentes": {}}
	var ejemplos := {"banqueta": [], "osm": []}
	var por_tipo := {"banqueta": {}, "osm": {}}
	var tot := {"banqueta": [0, 0, 0], "osm": [0, 0, 0]}   # [plantados, en arroyo, después]
	var cerca := []   # los de la esquina Calle Industria / Calz. Independencia Norte
	var esquina := Vector2(712.16, -160.23)
	for k in cuadros:
		var origen := Vector2(k.x * tam, k.y * tam)
		var puntos := {"banqueta": [], "osm": []}
		var ruta_c := "res://mapa/cuadros/c_%d_%d.scn" % [k.x, k.y]
		if ResourceLoader.exists(ruta_c):
			var ps := load(ruta_c) as PackedScene
			if ps:
				var nodo := ps.instantiate()
				var mob := nodo.get_node_or_null("Mob_arbol") as MultiMeshInstance3D
				if mob and mob.multimesh:
					# sin GPU (--headless) get_instance_transform() da la identidad;
					# el buffer sí trae los datos: 12 floats (3 × 4, por filas) por
					# instancia + 4 de color y 4 de custom si los usa
					var mm := mob.multimesh
					var buf := mm.buffer
					var paso := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
					if buf.size() < paso * mm.instance_count:
						push_error("contar_arboles_calle: buffer corto en %s" % ruta_c)
					for i in mini(mm.instance_count, buf.size() / paso):
						puntos["banqueta"].append(origen + Vector2(buf[i * paso + 3], buf[i * paso + 11]))
				nodo.free()
		for a in arboles_osm.get(k, []):
			puntos["osm"].append(Vector2(float(a[0]), float(a[1])))
		for f: String in puntos:
			for p: Vector2 in puntos[f]:
				if p.length() > radio:
					continue
				if ExclusionMonumentos.excluido(p) or Monumentos.sin_arbol(p) or TransporteVisible.excluido(p):
					continue
				tot[f][0] += 1
				var donde := _donde(p)
				if donde.is_empty():
					tot[f][2] += 1
					continue
				tot[f][1] += 1
				por_tipo[f][donde] = int(por_tipo[f].get(donde, 0)) + 1
				if (ejemplos[f] as Array).size() < 40 and randf() < 0.05:
					ejemplos[f].append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), donde])
				if p.distance_to(esquina) < 120.0:
					cerca.append([f, snappedf(p.x, 0.01), snappedf(p.y, 0.01), donde])
	for f: String in tot:
		res["fuentes"][f] = {"plantados": tot[f][0], "en_arroyo_antes": tot[f][1], "en_arroyo_despues": 0,
			"quedan": tot[f][2], "por_tipo_de_calle": por_tipo[f], "ejemplos": ejemplos[f]}
		print("  %-9s plantados %6d · en el arroyo ANTES %5d (%.2f %%) · DESPUÉS 0 · por tipo %s" % [
			f, tot[f][0], tot[f][1], 100.0 * tot[f][1] / maxf(1.0, tot[f][0]), por_tipo[f]])
	res["esquina_industria_independencia"] = cerca
	res["costo"] = {"preparar_us_por_cuadro": us_preparar / maxf(1.0, n_preparar), "consulta_us": float(us_consulta) / maxf(1.0, n_consulta)}
	print("  costo (este server, sin GPU): preparar %.0f µs por cuadro · en_arroyo %.2f µs por árbol" % [
		res["costo"]["preparar_us_por_cuadro"], res["costo"]["consulta_us"]])
	print("  esquina Industria / Calz. Independencia Norte (120 m): ", cerca)
	if not salida.is_empty():
		var fa := FileAccess.open(salida, FileAccess.WRITE)
		fa.store_string(JSON.stringify(res, "\t"))
	print("contar_arboles_calle: listo en %d ms" % (Time.get_ticks_msec() - t0))
	tv.free()
	quit()


func _toca(k: Vector2i, tam: float) -> bool:
	var cx := clampf(0.0, k.x * tam, (k.x + 1) * tam)
	var cz := clampf(0.0, k.y * tam, (k.y + 1) * tam)
	return Vector2(cx, cz).length() <= radio


## Tipo de la calle (o "cruce") donde cae p; "" si no cae en ninguna.
func _donde(p: Vector2) -> String:
	var t := Time.get_ticks_usec()
	var si := ArroyoCalles.en_arroyo(p)   # lo mismo que hace ArbolesOsm por árbol (se mide)
	us_consulta += Time.get_ticks_usec() - t
	n_consulta += 1
	return ArroyoCalles.tipo_en(p) if si else ""
