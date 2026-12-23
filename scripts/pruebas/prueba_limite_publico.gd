extends Node
## Prueba de la VERSIÓN PÚBLICA (la crea limite_mapa.gd):
##   godot res://escenas/Mundo.tscn -- --simular-publico --limite-prueba=/carpeta
## Revisa: Ciudad solo conoce cuadros que tocan el círculo, no hay modo dios
## (ni F9), Fama se puede elegir, el Tren Ligero deshabilita estaciones de
## afuera y al cruzar el borde (a pie y en carro) lo regresa con el aviso.

var _carpeta := ""
var _bien := 0
var _fallas: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limite-prueba="):
			_carpeta = a.trim_prefix("--limite-prueba=")
	DirAccess.make_dir_recursive_absolute(_carpeta)
	_correr.call_deferred()


func _revisar(ok: bool, que: String) -> void:
	if ok:
		_bien += 1
	else:
		_fallas.append(que)
	print("limite prueba: %s %s" % ["OK  " if ok else "FALLA", que])


func _esperar(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var ruta := _carpeta.path_join("limite_%s.png" % nombre)
	get_viewport().get_texture().get_image().save_png(ruta)
	print("limite prueba: foto %s" % ruta)


func _correr() -> void:
	var lim: LimiteMapa = get_parent()
	var mundo := lim.get_parent()
	var ciudad := lim.ciudad
	var j := lim.jugador
	await _esperar(3.0)
	var c := lim.config
	var existentes: Dictionary = ciudad.get("_existentes")
	var fuera := 0
	for k: Vector2i in existentes:
		if not Ciudad.cuadro_toca_circulo(k, ciudad.tamano_cuadro(), c.centro_xz, c.radio_m):
			fuera += 1
	_revisar(fuera == 0 and existentes.size() > 0, "Ciudad: %d cuadros, ninguno fuera de %.0f km" % [existentes.size(), c.radio_m / 1000.0])
	_revisar(mundo.get_node_or_null("ModoDios") == null and get_tree().get_first_node_in_group("modo_dios") == null, "sin modo dios")
	var e := InputEventKey.new()
	e.keycode = KEY_F9
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	_revisar(not get_tree().paused, "F9 no abre nada")
	_revisar(Modo.se_puede(Modo.buscar("fama")), "Modo libre se puede jugar")
	var tren := mundo.get_node_or_null("TrenLigero")
	if tren and tren.get("red"):
		var dentro := 0
		var afuera := 0
		for eid: String in tren.red.estaciones:
			if tren.estacion_permitida(eid):
				dentro += 1
			else:
				afuera += 1
		_revisar(dentro > 0, "Tren Ligero: %d estaciones dentro, %d fuera (deshabilitadas)" % [dentro, afuera])
	# a pie: ponerlo afuera del borde, hacia el poniente
	var borde := c.centro_xz + Vector2(-(c.radio_m + 30.0), 0.0)
	j.global_position = ciudad.a_escena(Vector3(borde.x, ciudad.altura_en(Vector3(borde.x, 0, borde.y)) + 2.0, borde.y))
	ciudad.cargar_ya(j.global_position)
	var t := 0.0
	while lim.rebotes == 0 and t < 5.0:
		await _esperar(0.1)
		t += 0.1
	var r := ciudad.a_real(j.global_position)
	var d := Vector2(r.x, r.z).distance_to(c.centro_xz)
	_revisar(d <= c.radio_m and lim.rebotes > 0, "a pie: lo regresó al borde (%.0f m del centro)" % d)
	await _esperar(1.0)
	await _foto("borde")
	_revisar(lim._aviso.visible, "aviso «%s» en pantalla" % lim._aviso.text)
	# en carro: cerca del borde, hacia afuera a 60 km/h
	var veh := mundo.get_node_or_null("Vehiculos")
	if veh:
		var auto: Carro = (veh.get("escena_carro") as PackedScene).instantiate()
		auto.modelo = (veh.get("modelos") as Array)[0]
		veh.add_child(auto)
		var p := c_borde(auto, -40.0)
		auto.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), p)
		await _esperar(0.3)
		auto.subir(j)
		await _esperar(0.5)
		# lo saca 25 m del borde, con 60 km/h hacia afuera
		var r0 := lim.rebotes
		var afuera := c_borde(auto, 25.0)
		auto.global_position = afuera
		auto.linear_velocity = Vector3.LEFT * 16.7
		var t2 := 0.0
		while lim.rebotes == r0 and t2 < 5.0:
			await _esperar(0.05)
			t2 += 0.05
		await _esperar(1.0)
		var rc := ciudad.a_real(auto.global_position)
		var dc := Vector2(rc.x, rc.z).distance_to(c.centro_xz)
		_revisar(lim.rebotes > r0 and dc <= c.radio_m + 5.0 and j.carro == auto, "en carro: lo regresó al borde (%.0f m del centro, sigue en el carro)" % dc)
		await _foto("borde_carro")
	print("limite prueba: RESUMEN %d bien, %d fallas %s" % [_bien, _fallas.size(), _fallas])
	get_tree().quit()


func c_borde(_c: Carro, adentro: float) -> Vector3:
	var lim: LimiteMapa = get_parent()
	var b := lim.config.centro_xz + Vector2(-(lim.config.radio_m + adentro), 0.0)
	var e := lim.ciudad.a_escena(Vector3(b.x, 0, b.y))
	e.y = lim.ciudad.altura_escena(e) + 0.8
	return e
