extends Node3D
## Escena del mundo: pone al jugador junto a la Catedral y arranca la ciudad.
## Verificación con el juego corriendo:
##   godot res://escenas/Mundo.tscn -- --captura=/ruta/foto.png [--aerea] [--mover=mover_izq]
## camina/corre unos segundos, toma una foto de la pantalla y cierra.
## --aerea pone una cámara alta para ver el mapa desde arriba.
## --manejar (con --captura) sube al jugador al carro más cercano, maneja,
## se baja y toma fotos (ver scripts/vehiculos/prueba_manejo.gd).
## --transito-prueba (con --captura) mide y fotografía el tránsito con IA
## (ver scripts/vehiculos/prueba_transito.gd).
## --monumentos-prueba=/carpeta fotografía cada monumento de cerca y de lejos
## (ver scripts/pruebas/prueba_monumentos.gd).
## --arte-prueba=/carpeta fotografía el arte propio integrado: íconos, radio,
## TE FUNARON, minimapa, moto, camión, bici y Tren Ligero
## (ver scripts/pruebas/prueba_arte.gd).
## --interacciones-prueba=/carpeta: se sienta en una banca, sube al kiosco, a la
## Catedral y al Degollado y pasa una esquina revisando el letrero
## (ver scripts/pruebas/prueba_interacciones.gd).
## --peatones-realistas-prueba=/carpeta fotografía y mide los peatones cercanos
## realistas (ver scripts/pruebas/prueba_peatones_realistas.gd).
## --desnivel-prueba=/carpeta: puentes y deprimidos (fotos arriba/abajo/aérea y manejo)
## --criticos-prueba=/carpeta: hoja de prueba de las criticos realistas (propuesta;
## ver scripts/pruebas/prueba_criticos.gd y docs/criticos.md).
## --colisiones-prueba=/carpeta choca a pie y en carro contra cada tipo de cosa
## sólida y reporta cuál se atravesó (ver scripts/pruebas/prueba_colisiones.gd).
## --props-arroyo-prueba=/carpeta: mobiliario en el arroyo (conteo, fotos y
## manejo; ver scripts/pruebas/prueba_props_arroyo.gd).
## --arboles-calle-prueba=/carpeta cuenta y fotografía árboles en la calle y la
## copa pegada a la cámara (ver scripts/pruebas/prueba_arboles_calle.gd).
## --peatones-sep-prueba=/carpeta: peatones que se traspasan entre sí, con el
## jugador, un carro parado y el mobiliario (ver scripts/pruebas/prueba_peatones_separacion.gd).
## --fisica-objetos-prueba=/carpeta: piso de monumentos vs relieve, reja de la
## Rotonda, carro contra carro parado y paredes de relleno, barrido de muebles
## sin colisión (ver scripts/pruebas/prueba_fisica_objetos.gd).
## --plaza-tapatia-prueba=/carpeta: sube a la losa de la Plaza Tapatía, camina arriba,
## letrero arriba/abajo, carro y Macrobús por debajo (scripts/pruebas/prueba_plaza_tapatia.gd).
## --fisica-prueba=/carpeta: aparición segura (Centro Barranquitas y al azar),
## subir banquetas a pie y carro cruzando el bordillo (ver scripts/pruebas/prueba_fisica.gd).

const MODO_DIOS := "res://scripts/modo_dios/modo_dios.gd"

@onready var _jugador: Jugador = $Jugador
@onready var _ciudad: Ciudad = $Ciudad


## Recién instanciada la escena (nadie corrió `_ready`): lo propio del modo/DLC
## actual (NPC, misiones, peatones, ropa del jugador; ver aplicar_modo.gd).
func _notification(que: int) -> void:
	if que == NOTIFICATION_SCENE_INSTANTIATED:
		# Aún fuera del árbol: el autoload se busca desde la raíz del SceneTree.
		var arbol := Engine.get_main_loop() as SceneTree
		var modo := arbol.root.get_node_or_null("Modo") if arbol else null
		if modo:
			modo.iniciar()
			AplicarModo.aplicar(self, modo.actual)
		if LimiteMapa.es_publico():
			var lim := load(LimiteMapa.RUTA) as ConfigLimiteMapa
			var ciudad := get_node("Ciudad")
			ciudad.limite_centro = lim.centro_xz
			ciudad.limite_radio = lim.radio_m
		PerfilCelular.antes_de_mundo(self)


func _ready() -> void:
	_jugador.global_position = _ciudad.aparicion
	_ciudad.cargar_ya(_jugador.global_position)
	_versiones()
	_aparicion_segura()
	PerfilCelular.en_mundo(self)
	var args := OS.get_cmdline_user_args()
	if args.has("--manejar"):
		var prueba := Node.new()
		prueba.set_script(load("res://scripts/vehiculos/prueba_manejo.gd"))
		add_child(prueba)
		return
	if args.has("--relieve_prueba"):
		var prueba_r := Node.new()
		prueba_r.set_script(load("res://scripts/pruebas/prueba_relieve.gd"))
		add_child(prueba_r)
		return
	for arg in args:
		if arg.begins_with("--monumentos-prueba="):
			var prueba_m := Node.new()
			prueba_m.set_script(load("res://scripts/pruebas/prueba_monumentos.gd"))
			add_child(prueba_m)
			return
	for arg in args:
		if arg.begins_with("--interacciones-prueba="):
			var prueba_i := Node.new()
			prueba_i.set_script(load("res://scripts/pruebas/prueba_interacciones.gd"))
			add_child(prueba_i)
			return
	for arg in args:
		if arg.begins_with("--plaza-tapatia-prueba="):
			var prueba_pt := Node.new()
			prueba_pt.set_script(load("res://scripts/pruebas/prueba_plaza_tapatia.gd"))
			add_child(prueba_pt)
			return
	for arg in args:
		if arg.begins_with("--arte-prueba="):
			var prueba_a := Node.new()
			prueba_a.set_script(load("res://scripts/pruebas/prueba_arte.gd"))
			add_child(prueba_a)
			return
	for arg in args:
		if arg.begins_with("--peatones-realistas-prueba="):
			var prueba_pr := Node.new()
			prueba_pr.set_script(load("res://scripts/pruebas/prueba_peatones_realistas.gd"))
			add_child(prueba_pr)
			return
		if arg.begins_with("--props-arroyo-prueba="):
			var prueba_pa := Node.new()
			prueba_pa.set_script(load("res://scripts/pruebas/prueba_props_arroyo.gd"))
			add_child(prueba_pa)
			return
		if arg.begins_with("--arboles-calle-prueba="):
			var prueba_ac := Node.new()
			prueba_ac.set_script(load("res://scripts/pruebas/prueba_arboles_calle.gd"))
			add_child(prueba_ac)
			return
		if arg.begins_with("--peatones-sep-prueba="):
			var prueba_s := Node.new()
			prueba_s.set_script(load("res://scripts/pruebas/prueba_peatones_separacion.gd"))
			add_child(prueba_s)
			return
		if arg.begins_with("--fisica-objetos-prueba="):
			var prueba_fo := Node.new()
			prueba_fo.set_script(load("res://scripts/pruebas/prueba_fisica_objetos.gd"))
			add_child(prueba_fo)
			return
		if arg.begins_with("--desnivel-prueba="):
			var prueba_dn := Node.new()
			prueba_dn.set_script(load("res://scripts/pruebas/prueba_desnivel.gd"))
			add_child(prueba_dn)
			return
		if arg.begins_with("--criticos-prueba="):
			var prueba_lv := Node.new()
			prueba_lv.set_script(load("res://scripts/pruebas/prueba_criticos.gd"))
			add_child(prueba_lv)
			return
		if arg.begins_with("--colisiones-prueba="):
			var prueba_c := Node.new()
			prueba_c.set_script(load("res://scripts/pruebas/prueba_colisiones.gd"))
			add_child(prueba_c)
			return
	if args.has("--transito-prueba"):
		var prueba_t := Node.new()
		prueba_t.set_script(load("res://scripts/vehiculos/prueba_transito.gd"))
		add_child(prueba_t)
		return
	for arg in args:
		if arg.begins_with("--captura="):
			_captura(arg.trim_prefix("--captura="), args.has("--aerea"))


## Aparición segura + desatorador (scripts/fisica/aparicion_segura.gd): al
## reaparecer espera el cuadro y busca banqueta libre; saca al jugador si se atora.
func _aparicion_segura() -> void:
	var ap := AparicionSegura.new()
	ap.name = "AparicionSegura"
	ap.ciudad = _ciudad
	ap.jugador = _jugador
	add_child(ap)
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--fisica-prueba="):
			var prueba := Node.new()
			prueba.name = "PruebaFisica"
			prueba.set_script(load("res://scripts/pruebas/prueba_fisica.gd"))
			add_child(prueba)


## Versión pública: límite del mapa. Privada: modo dios (en la pública ni se
## crea ni viene su código en el .pck: preset «Web publico»).
func _versiones() -> void:
	if LimiteMapa.es_publico():
		var lim := LimiteMapa.new()
		lim.name = "LimiteMapa"
		lim.ciudad = _ciudad
		lim.jugador = _jugador
		add_child(lim)
	elif ResourceLoader.exists(MODO_DIOS):
		var md := Node.new()
		md.set_script(load(MODO_DIOS))
		md.name = "ModoDios"
		add_child(md)


func _captura(ruta: String, aerea: bool) -> void:
	var inicio := _jugador.global_position
	if aerea:
		var cam := Camera3D.new()
		cam.far = 3000
		cam.near = 5
		add_child(cam)
		($Ambiente as WorldEnvironment).environment.fog_enabled = false
		cam.global_position = inicio + Vector3(-120, 260, 240)
		cam.look_at(inicio + Vector3(0, 0, -100))
		cam.current = true
	var accion := "mover_adelante"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mover="):
			accion = a.trim_prefix("--mover=")
	await get_tree().create_timer(0.5).timeout
	Input.action_press(accion)
	Input.action_press("correr")
	await get_tree().create_timer(2.5).timeout
	Input.action_release(accion)
	Input.action_release("correr")
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(ruta)
	print("captura: inicio=%s fin=%s en_piso=%s cuadros=%d fps=%d draw_calls=%d primitivas=%d" % [inicio, _jugador.global_position,
		_jugador.is_on_floor(), _ciudad.cuadros_cargados(), Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
