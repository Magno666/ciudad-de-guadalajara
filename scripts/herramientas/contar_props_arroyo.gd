extends SceneTree
## Inventario SIN correr el juego (docs/props_arroyo.md): mobiliario horneado
## en los cuadros (MultiMesh Mob_<tipo> de mapa/cuadros/c_I_J.scn) y árboles
## de OSM (intermedio) que caen en el ARROYO vehicular, a ≤ radio m de la Catedral.
##  - «centro en el asfalto»: ArroyoCalles.en_arroyo (0.3 m de margen), igual que
##    los árboles de docs/arboles_calle.md;
##  - «estorba»: el centro a menos de MobiliarioArroyo.HOLGURA[tipo] del asfalto
##    (lo que quita / mueve el filtro); «después»: lo que queda estorbando tras
##    MobiliarioArroyo.decidir (los puestos movidos se revisan en su lugar nuevo);
##  - colisión horneada: caras que MobiliarioArroyo.filtrar_caras quita de la
##    «Colision» del cuadro por los muebles quitados/movidos (8 por caja).
## Árboles: con ArbolesOsm.quitado (monumento, despeje, vía/Macrobús, arroyo).
##   godot --headless -s res://scripts/herramientas/contar_props_arroyo.gd -- \
##     [--radio=8000] [--salida=/ruta/conteo.json] [--solo=I,J]
## (--headless sí sirve aquí: solo LEE el buffer de las MultiMesh, no guarda nada.)

var radio := 8000.0
var salida := ""
var solo := Vector2i(1 << 30, 0)
var puntos_ver: Array[Vector2] = []   # --puntos=x,z;x,z: qué mueble hay a ≤ 1.5 m y qué se hace


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--radio="):
			radio = float(a.trim_prefix("--radio="))
		elif a.begins_with("--salida="):
			salida = a.trim_prefix("--salida=")
		elif a.begins_with("--puntos="):
			for par in a.trim_prefix("--puntos=").split(";"):
				var c := par.split(",")
				puntos_ver.append(Vector2(float(c[0]), float(c[1])))
		elif a.begins_with("--solo="):
			var p := a.trim_prefix("--solo=").split(",")
			solo = Vector2i(int(p[0]), int(p[1]))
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
	var n := ceili(radio / tam) + 1
	var cuadros: Array[Vector2i] = []
	var arboles_osm := {}
	for i in range(-n - 1, n + 2):
		for j in range(-n - 1, n + 2):
			if solo.x != 1 << 30 and maxi(absi(i - solo.x), absi(j - solo.y)) > 1:
				continue
			var ruta := "res://mapa/intermedio/c_%d_%d.json" % [i, j]
			if not FileAccess.file_exists(ruta):
				continue
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
			if not d is Dictionary:
				continue
			ArroyoCalles.registrar(Vector2i(i, j), ArroyoCalles.preparar(d.get("calles", []), d.get("cruces", [])))
			if _toca(Vector2i(i, j), tam) and (solo.x == 1 << 30 or Vector2i(i, j) == solo):
				cuadros.append(Vector2i(i, j))
				arboles_osm[Vector2i(i, j)] = d.get("arboles", [])
	print("contar_props_arroyo: %d cuadros a ≤ %.0f m (%d ms)" % [cuadros.size(), radio, Time.get_ticks_msec() - t0])
	# tipo -> [total, centro en el asfalto, estorba antes, estorba después, quitados, movidos, sin lugar]
	var tot := {}
	var por_calle := {}
	var ejemplos := {}
	var caras := {"cajas": 0, "caras_quitadas": 0, "cuadros": 0}
	var us_decidir := 0
	var n_decidir := 0
	var movidos_lista := []
	for k in cuadros:
		var origen := Vector2(k.x * tam, k.y * tam)
		var ruta_c := "res://mapa/cuadros/c_%d_%d.scn" % [k.x, k.y]
		var puntos := {}   # tipo -> Array[Vector2] (REAL)
		var cajas := []
		var nodo: Node = null
		if ResourceLoader.exists(ruta_c):
			var ps := load(ruta_c) as PackedScene
			if ps:
				nodo = ps.instantiate()
				for mmi in nodo.get_children():
					if not (mmi is MultiMeshInstance3D and String(mmi.name).begins_with("Mob_")):
						continue
					var tipo := String(mmi.name).substr(4)
					var mm := (mmi as MultiMeshInstance3D).multimesh
					if mm == null:
						continue
					# sin GPU get_instance_transform() da la identidad; el buffer sí
					# trae los datos: 12 floats por instancia (+4 color, +4 custom)
					var buf := mm.buffer
					var paso := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
					var lista := []
					for i in mini(mm.instance_count, buf.size() / paso):
						lista.append(origen + Vector2(buf[i * paso + 3], buf[i * paso + 11]))
					puntos[tipo] = lista
		puntos["arbol_osm"] = []
		for a in arboles_osm.get(k, []):
			puntos["arbol_osm"].append(Vector2(float(a[0]), float(a[1])))
		var ocupados := []
		for tipo: String in puntos:
			if not tot.has(tipo):
				tot[tipo] = [0, 0, 0, 0, 0, 0, 0, 0]
				por_calle[tipo] = {}
				ejemplos[tipo] = []
			var es_arbol := tipo == "arbol" or tipo == "arbol_osm"
			for p: Vector2 in puntos[tipo]:
				if p.length() > radio:
					continue
				if es_arbol and (ExclusionMonumentos.excluido(p) or Monumentos.sin_arbol(p) or TransporteVisible.excluido(p)):
					continue  # ya no se planta por otra razón
				var t := tot[tipo] as Array
				t[0] += 1
				for pv in puntos_ver:
					if pv.distance_to(p) < 1.5:
						var ov := ArroyoCalles.orilla(p, 3.0)
						print("  PUNTO %s: %s en (%.2f, %.2f) · a %.2f m del asfalto (calle %s) · en_arroyo %s · decisión %s" % [
							pv, tipo, p.x, p.y, float(ov[0]), ArroyoCalles.TIPOS[int(ov[2])] if int(ov[2]) >= 0 else "-",
							ArroyoCalles.en_arroyo(p), MobiliarioArroyo.decidir(tipo, p, []) if MobiliarioArroyo.HOLGURA.has(tipo) else "(árbol/tinaco)"])
				var en := ArroyoCalles.en_arroyo(p)
				if en:
					t[1] += 1
					var donde := ArroyoCalles.tipo_en(p)
					por_calle[tipo][donde] = int(por_calle[tipo].get(donde, 0)) + 1
					if (ejemplos[tipo] as Array).size() < 12 and (randf() < 0.1 or (ejemplos[tipo] as Array).size() < 3):
						ejemplos[tipo].append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), donde])
				if es_arbol:
					if en:
						t[2] += 1
						t[4] += 1   # ArbolesOsm no lo planta
					continue
				if not MobiliarioArroyo.HOLGURA.has(tipo):
					continue
				var o := ArroyoCalles.orilla(p, 3.0)
				var en_calle := float(o[0]) < float(MobiliarioArroyo.HOLGURA[tipo])
				if not en_calle and tipo != "puesto":
					continue
				var tu := Time.get_ticks_usec()
				var que: Variant = MobiliarioArroyo.decidir(tipo, p, ocupados)
				us_decidir += Time.get_ticks_usec() - tu
				n_decidir += 1
				if not en_calle:
					if que != null:
						t[7] += 1   # puesto fuera de la calle que estorbaba el paso (esquina): se mueve
						if que is Array:
							t[5] += 1
						if MobiliarioArroyo.HORNEADOS.has(tipo):
							var h0: Array = MobiliarioArroyo.HORNEADOS[tipo]
							cajas.append([p - origen, h0[0], h0[1]])
					continue
				t[2] += 1
				if que is Array:
					t[5] += 1
					var q: Vector2 = que[0]
					var o2 := ArroyoCalles.orilla(q, 3.0)
					if float(o2[0]) < float(MobiliarioArroyo.HOLGURA[tipo]) or ArroyoCalles.en_arroyo(q):
						t[3] += 1   # movido y sigue estorbando (no debería)
					if movidos_lista.size() < 40:
						movidos_lista.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(q.x, 0.01), snappedf(q.y, 0.01), snappedf(float(o2[0]), 0.01)])
				else:
					t[4] += 1
					if tipo == "puesto":
						t[6] += 1
				if MobiliarioArroyo.HORNEADOS.has(tipo):
					var h: Array = MobiliarioArroyo.HORNEADOS[tipo]
					cajas.append([p - origen, h[0], h[1]])
		if nodo != null and not cajas.is_empty():
			var cuerpo := nodo.get_node_or_null("Colision")
			if cuerpo:
				for h in cuerpo.get_children():
					if h is CollisionShape3D and (h as CollisionShape3D).shape is ConcavePolygonShape3D:
						var f := ((h as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
						var g := MobiliarioArroyo.filtrar_caras(f, cajas)
						caras["cajas"] += cajas.size()
						caras["caras_quitadas"] += (f.size() - g.size()) / 3
						caras["cuadros"] += 1
						break
		if nodo != null:
			nodo.free()
	# parques de TransporteVisible: se arman igual que en el juego (sin nodos) y
	# se cuenta lo que _en_calle salta (con el filtro apagado cuenta igual)
	var parques := {"cuadros": 0, "en_calle": 0, "us": 0}
	if not "--sin-parques" in OS.get_cmdline_user_args():
		var activo_antes := MobiliarioArroyo.activo
		MobiliarioArroyo.activo = false
		var indice: Dictionary = tv.get("_indice")
		var en_calle_antes := int((tv.get("stats") as Dictionary).get("en_calle", 0))
		var tp := Time.get_ticks_usec()
		for k in cuadros:
			var ent: Dictionary = indice.get(k, {})
			if (ent.get("parques", []) as Array).is_empty():
				continue
			var ruta := "res://mapa/intermedio/c_%d_%d.json" % [k.x, k.y]
			tv.call("_leer", k, ruta)
			var leido: Dictionary = tv.get("_leido")
			var datos: Dictionary = leido.get(k, {})
			leido.erase(k)
			var origen3 := Vector3(k.x * tam, 0.0, k.y * tam)
			for i: int in ent["parques"]:
				tv.call("_armar_parque", MallaTransporte.new(), MallaTransporte.new(), {}, i, k, origen3, datos)
			parques["cuadros"] += 1
		parques["en_calle"] = int((tv.get("stats") as Dictionary).get("en_calle", 0)) - en_calle_antes
		parques["us"] = Time.get_ticks_usec() - tp
		parques["por_tipo"] = tv.get("en_calle_por_tipo")
		parques["ejemplos"] = tv.get("en_calle_ejemplos")
		print("  ejemplos de parques: ", parques["ejemplos"])
		MobiliarioArroyo.activo = activo_antes
		print("  parques de TransporteVisible: %d cuadros con parque, %d cosas (bancas, botes, faroles, setos, juegos, fuentes, kioscos, árboles) en el arroyo (%d ms): %s" % [
			parques["cuadros"], parques["en_calle"], parques["us"] / 1000, parques["por_tipo"]])
	var res := {"radio_m": radio, "cuadros": cuadros.size(), "tipos": {}, "colision_horneada": caras, "parques_transporte": parques,
		"decidir_us": float(us_decidir) / maxf(1.0, n_decidir), "puestos_movidos_ejemplos": movidos_lista}
	print("  tipo        total   centro_asfalto  estorba_antes  después  quitados  movidos  (puestos sin lugar / de esquina movidos)")
	for tipo: String in tot:
		var t: Array = tot[tipo]
		res["tipos"][tipo] = {"total": t[0], "centro_en_asfalto": t[1], "estorba_antes": t[2], "estorba_despues": t[3],
			"quitados": t[4], "movidos": t[5], "puestos_sin_lugar": t[6], "puestos_esquina_movidos": t[7], "por_calle": por_calle[tipo], "ejemplos": ejemplos[tipo]}
		print("  %-10s %7d %10d %14d %10d %9d %8d %6d %6d  %s" % [tipo, t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7], por_calle[tipo]])
	print("  colisión horneada: %s" % caras)
	print("  decidir: %.1f µs por mueble que estorba" % res["decidir_us"])
	if not salida.is_empty():
		var fa := FileAccess.open(salida, FileAccess.WRITE)
		fa.store_string(JSON.stringify(res, "\t"))
	print("contar_props_arroyo: listo en %d ms" % (Time.get_ticks_msec() - t0))
	tv.free()
	quit()


func _toca(k: Vector2i, tam: float) -> bool:
	var cx := clampf(0.0, k.x * tam, (k.x + 1) * tam)
	var cz := clampf(0.0, k.y * tam, (k.y + 1) * tam)
	return Vector2(cx, cz).length() <= radio
