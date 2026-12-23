extends Node3D
## Prueba de la radio del carro: graba el bus «Radio» con AudioEffectRecord
## (sirve con el driver Dummy) y revisa que al subirse suene, que R cambie de
## estación y de pista, que «apagada» quede en silencio, que baje con sirena
## cerca y que al bajarse se apague.
##
##   godot --headless --path . res://escenas/pruebas/Radio.tscn -- --sonido --salida=/carpeta
##   xvfb-run -a godot --audio-driver Dummy --path . res://escenas/pruebas/Radio.tscn -- --sonido --salida=/carpeta --captura=/carpeta/radio.png
##
## Escribe radio_<n>_<estación>.wav por cada estación sintonizada.

const ESCENA_JUGADOR := preload("res://escenas/Jugador.tscn")
const ESCENA_CARRO := preload("res://escenas/vehiculos/Carro.tscn")
const MODELO := "res://escenas/vehiculos/modelos/sedan.tscn"

var _salida := "user://"
var _captura := ""
var _grabadora: AudioEffectRecord
var _jugador: Node3D
var _carro: Carro
var _busqueda: Node3D
var _fallas: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--salida="):
			_salida = a.trim_prefix("--salida=")
		elif a.begins_with("--captura="):
			_captura = a.trim_prefix("--captura=")
	_armar_mundo()
	_grabadora = AudioEffectRecord.new()
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Radio"), _grabadora)
	_correr.call_deferred()


func _armar_mundo() -> void:
	var piso := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(400, 2, 400)
	forma.shape = caja
	forma.position.y = -1.0
	piso.add_child(forma)
	var malla := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(400, 400)
	malla.mesh = plano
	piso.add_child(malla)
	add_child(piso)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sol)
	var amb := WorldEnvironment.new()
	amb.environment = Environment.new()
	amb.environment.background_mode = Environment.BG_COLOR
	amb.environment.background_color = Color(0.55, 0.7, 0.9)
	add_child(amb)
	_jugador = ESCENA_JUGADOR.instantiate()
	_jugador.name = "Jugador"
	add_child(_jugador)
	_jugador.global_position = Vector3(0, 0.1, 0)
	var guion := GDScript.new()
	guion.source_code = "extends Node3D\nsignal estrellas_cambiaron(n: int)\nvar estrellas := 0\n"
	guion.reload()
	_busqueda = Node3D.new()
	_busqueda.name = "Busqueda"
	_busqueda.set_script(guion)
	add_child(_busqueda)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg, true, true).timeout


func _grabar() -> void:
	_grabadora.set_recording_active(false)
	_grabadora.set_recording_active(true)


## Guarda la grabación y devuelve su RMS (0..1).
func _guardar(nombre: String) -> float:
	var wav := _grabadora.get_recording()
	_grabadora.set_recording_active(false)
	if wav == null or wav.data.is_empty():
		_fallas.append("%s: grabación vacía" % nombre)
		return 0.0
	var ruta := _salida.path_join("radio_%s.wav" % nombre)
	wav.save_to_wav(ruta)
	var d := wav.data
	var suma := 0.0
	var n := 0
	for i in range(0, d.size() - 1, 8):     # 16 bits; una de cada 4 muestras basta
		var v := d.decode_s16(i) / 32768.0
		suma += v * v
		n += 1
	var rms := sqrt(suma / maxf(n, 1))
	print("PRUEBA_RADIO grabado %s rms=%.4f" % [ruta, rms])
	return rms


func _tecla_radio() -> void:
	var ev := InputEventAction.new()
	ev.action = "radio_siguiente"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	ev = InputEventAction.new()
	ev.action = "radio_siguiente"
	ev.pressed = false
	Input.parse_input_event(ev)


func _correr() -> void:
	await _esperar(0.5)
	var radio := get_node("/root/Radio")
	_carro = ESCENA_CARRO.instantiate()
	_carro.modelo = load(MODELO)
	add_child(_carro)
	_carro.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(0, 0.3, -4))
	await _esperar(0.8)
	_carro.subir(_jugador)
	await _esperar(0.3)
	var est: Dictionary = radio.estadisticas()
	print("PRUEBA_RADIO al subir: %s" % str(est))
	if not est.en_carro or est.estacion < 0:
		_fallas.append("al subirse no arrancó ninguna estación")
	if not _captura.is_empty():
		await _esperar(0.4)
		var img := get_viewport().get_texture().get_image()
		img.save_png(_captura)
		print("PRUEBA_RADIO captura %s" % _captura)

	# recorre toda la vuelta con R: cada estación suena y con otra pista
	var n: int = radio.config.estaciones.size()
	var pistas := {}
	for k in n + 1:
		await _esperar(0.6)          # fundido de entrada
		_grabar()
		await _esperar(3.0)
		est = radio.estadisticas()
		var nombre: String = ("%d_" % k) + (str(est.nombre).to_lower().replace(" ", "_").replace(".", ""))
		var rms := _guardar(nombre)
		print("PRUEBA_RADIO [%d] %s pista=%s pos=%.1f rms=%.4f" % [k, est.nombre, est.pista, est.posicion, rms])
		if est.estacion >= 0:
			if rms < 0.01:
				_fallas.append("%s no suena (rms %.4f)" % [est.nombre, rms])
			if pistas.has(est.pista):
				_fallas.append("%s repite la pista %s" % [est.nombre, est.pista])
			pistas[est.pista] = true
		elif rms > 0.003:
			_fallas.append("con la radio apagada sigue sonando (rms %.4f)" % rms)
		var antes: int = est.estacion
		await _tecla_radio()
		await get_tree().process_frame
		if radio.estacion == antes:
			_fallas.append("R no cambió de estación (sigue en %d)" % antes)
	# ahora está de nuevo en la primera estación tras «apagada»
	if radio.estacion < 0:
		_fallas.append("después de «apagada» no volvió a una estación")

	# sirena cerca: baja el volumen
	var p := Node3D.new()
	_busqueda.add_child(p)
	p.global_position = _carro.global_position + Vector3(15, 0, 0)
	_busqueda.set("estrellas", 1)
	await _esperar(1.0)
	est = radio.estadisticas()
	print("PRUEBA_RADIO con sirena cerca: bajada=%.1f dB" % est.bajada_db)
	if est.bajada_db > -3.0:
		_fallas.append("no bajó con la sirena cerca (%.1f dB)" % est.bajada_db)
	_busqueda.set("estrellas", 0)
	await _esperar(1.0)

	# al bajarse se apaga
	_carro.bajar()
	await _esperar(1.0)
	_grabar()
	await _esperar(1.0)
	var rms_fuera := _guardar("fuera_del_carro")
	est = radio.estadisticas()
	print("PRUEBA_RADIO al bajarse: %s" % str(est))
	if est.en_carro or rms_fuera > 0.003:
		_fallas.append("al bajarse la radio sigue (rms %.4f)" % rms_fuera)

	_jugador.process_mode = Node.PROCESS_MODE_DISABLED
	get_node("/root/Sonido").silenciar()
	await _esperar(0.3)
	if _fallas.is_empty():
		print("PRUEBA_RADIO OK")
	else:
		print("PRUEBA_RADIO FALLAS: %s" % "; ".join(_fallas))
	get_tree().quit(0 if _fallas.is_empty() else 1)
