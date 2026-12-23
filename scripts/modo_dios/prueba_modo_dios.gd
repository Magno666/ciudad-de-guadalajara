extends Node
## Prueba del MODO DIOS con el juego corriendo (la crea modo_dios.gd):
##   godot res://escenas/Mundo.tscn -- --modo-dios-prueba=/carpeta
## Prende el modo dios y revisa: aviso en el HUD, +$100,000 (y lo regresa),
## invencible, la policía no lo persigue, F7/F8 (hora y clima), pedir carro,
## panel, teletransporte a La Minerva y el clic del minimapa. Fotos en la carpeta.

var _carpeta := ""
var _bien := 0
var _fallas: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--modo-dios-prueba="):
			_carpeta = a.trim_prefix("--modo-dios-prueba=")
	DirAccess.make_dir_recursive_absolute(_carpeta)
	_correr.call_deferred()


func _revisar(ok: bool, que: String) -> void:
	if ok:
		_bien += 1
	else:
		_fallas.append(que)
	print("modo dios prueba: %s %s" % ["OK  " if ok else "FALLA", que])


func _esperar(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var ruta := _carpeta.path_join("modo_dios_%s.png" % nombre)
	get_viewport().get_texture().get_image().save_png(ruta)
	print("modo dios prueba: foto %s" % ruta)


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame
	var e2 := e.duplicate() as InputEventKey
	e2.pressed = false
	Input.parse_input_event(e2)
	await get_tree().process_frame


func _correr() -> void:
	var md: ModoDios = get_parent()
	var mundo := md.get_parent()
	await _esperar(4.0)
	# --- prender
	md.prender(true)
	await _esperar(0.5)
	_revisar(md.activo and md._hud.visible and md._hud.text == md.config.texto_hud, "prendido con aviso «MODO DIOS» en el HUD")
	await _foto("hud")
	# --- dinero
	var antes := Progreso.valor("dinero")
	md.dar_dinero()
	_revisar(Progreso.valor("dinero") == antes + md.config.dinero, "+$%d" % md.config.dinero)
	Progreso.sumar("dinero", -md.config.dinero, "Prueba del modo dios (se regresa)")
	# --- invencible
	var s := md._salud()
	if s:
		var v := s.vida
		s.danar(60.0)
		_revisar(is_equal_approx(s.vida, v) and not s.muerto, "invencible: 60 de daño no le quitan vida (%.0f → %.0f)" % [v, s.vida])
	else:
		_revisar(true, "invencible: este modo no le da vida al jugador (sin ComponenteSalud)")
	# --- policía
	var busqueda := mundo.get_node_or_null("Busqueda")
	if busqueda:
		busqueda.forzar_estrellas(3)
		var t0 := 0.0
		while int(busqueda.estrellas) > 0 and t0 < 3.0:
			await _esperar(0.1)
			t0 += 0.1
		_revisar(int(busqueda.estrellas) == 0, "la policía no lo persigue (3 estrellas → %d)" % int(busqueda.estrellas))
	# --- hora y clima con F7/F8
	var cielo := mundo.get_node_or_null("Cielo")
	if cielo:
		var h: float = cielo.hora
		await _tecla(cielo.config.tecla_hora)
		_revisar(is_equal_approx(fposmod(cielo.hora - h, 24.0), 1.0), "F7: hora +1 (%.1f → %.1f)" % [h, cielo.hora])
		var c: String = cielo.clima
		await _tecla(cielo.config.tecla_clima)
		_revisar(cielo.clima != c, "F8: clima %s → %s" % [c, cielo.clima])
		cielo.fijar_hora(h)
		cielo.fijar_clima(c, true)
	# --- pedir carro
	var n := get_tree().get_nodes_in_group("vehiculos").size()
	var carro := md.pedir_carro(0)
	await _esperar(1.5)
	var dc := carro.global_position.distance_to(md.jugador.global_position) if is_instance_valid(carro) else INF
	_revisar(is_instance_valid(carro) and carro.is_in_group("vehiculos") and dc < 15.0,
		"pedir carro: aparece junto al jugador (a %.1f m; vehículos %d → %d)" % [dc, n, get_tree().get_nodes_in_group("vehiculos").size()])
	await _foto("carro")
	# --- panel
	md.abrir_menu()
	await _esperar(0.6)
	_revisar(md.menu.esta_abierta() and md.menu.opciones().size() >= 7, "panel con %d opciones" % md.menu.opciones().size())
	await _foto("panel")
	md._menu_lugares()
	await _esperar(0.4)
	_revisar(md.menu.opciones().size() == md.config.lugares_nombres.size(), "lista de %d lugares" % md.menu.opciones().size())
	await _foto("lugares")
	md.menu.cerrar()
	# --- clic del minimapa: el centro del minimapa es donde está el jugador
	var mm := mundo.get_node_or_null("Minimapa")
	if mm:
		await _esperar(0.5)
		var pant: Control = mm.get("_pantalla")
		var centro := pant.global_position + pant.size * 0.5
		var r: Variant = md.real_en_minimapa(centro)
		var yo := md.ciudad.a_real(md.jugador.global_position)
		_revisar(r is Vector2 and (r as Vector2).distance_to(Vector2(yo.x, yo.z)) < 25.0, "minimapa: el centro da la posición del jugador (%s vs %s)" % [r, Vector2(yo.x, yo.z)])
		_revisar(md.real_en_minimapa(Vector2(2, 2)) == null, "minimapa: fuera del círculo no da punto")
	# --- teletransporte a La Minerva
	var i := md.config.lugares_nombres.find("La Minerva")
	if i >= 0:
		var xz := md.config.lugares_xz[i]
		md.teletransportar(xz)
		await _esperar(0.2)
		var t := 0.0
		while md.teletransportando() and t < md.config.espera_carga + 5.0:
			await _esperar(0.25)
			t += 0.25
		await _esperar(2.0)
		var llego := md.ciudad.a_real(md.jugador.global_position)
		var d := Vector2(llego.x, llego.z).distance_to(xz)
		_revisar(d < md.config.radio_banqueta and md.jugador.is_on_floor(), "teletransporte a La Minerva: a %.0f m, en el piso = %s" % [d, md.jugador.is_on_floor()])
		await _foto("minerva")
	# --- apagar
	md.prender(false)
	_revisar(not md._hud.visible and (s == null or s.resistencia != md.config.resistencia), "apagado: sin aviso y vuelve el daño")
	print("modo dios prueba: RESUMEN %d bien, %d fallas %s" % [_bien, _fallas.size(), _fallas])
	get_tree().quit()
