extends Node3D
## Prueba del sonido sin tarjeta de sonido: graba el bus Master con
## AudioEffectRecord a WAV por fases y registra el tono que pidió el juego.
##
##   godot --headless --path . res://escenas/pruebas/Sonido.tscn -- --sonido --salida=/carpeta
##
## Fases (un archivo sonido_<fase>.wav cada una): pasos (a pie, con ambiente),
## motor (ralentí 2 s, acelerador a fondo 9 s, suelta 3 s; sin ambiente para
## medir el tono), claxon, choque (contra un muro a ~45 m), sirena (patrulla
## con 1 estrella) y voces (12 carros encendidos: solo suenan las N voces).
## Además escribe sonido_motor.csv con t, km/h, pitch_scale y marcha pedidos.

const ESCENA_JUGADOR := preload("res://escenas/Jugador.tscn")
const ESCENA_CARRO := preload("res://escenas/vehiculos/Carro.tscn")
const MODELO := "res://escenas/vehiculos/modelos/sedan.tscn"
const PATRULLA := "res://escenas/vehiculos/modelos/patrulla.tscn"

var _salida := "user://"
var _grabadora: AudioEffectRecord
var _jugador: Node3D
var _carro: Carro
var _busqueda: Node3D
var _csv: FileAccess
var _t0 := 0
var _fallas: Array[String] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--salida="):
			_salida = a.trim_prefix("--salida=")
	_armar_mundo()
	_grabadora = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _grabadora)
	_correr.call_deferred()


func _armar_mundo() -> void:
	var piso := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(3000, 2, 3000)
	forma.shape = caja
	forma.position.y = -1.0
	piso.add_child(forma)
	add_child(piso)
	var muro := StaticBody3D.new()
	var fm := CollisionShape3D.new()
	var cm := BoxShape3D.new()
	cm.size = Vector3(30, 6, 2)
	fm.shape = cm
	muro.add_child(fm)
	muro.position = Vector3(300, 3, -60)
	add_child(muro)

	_jugador = ESCENA_JUGADOR.instantiate()
	_jugador.name = "Jugador"
	add_child(_jugador)
	_jugador.global_position = Vector3(0, 0.1, 0)

	# «Busqueda» de mentira: Sonido solo necesita `estrellas` y la señal.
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


func _guardar(fase: String) -> void:
	var wav := _grabadora.get_recording()
	_grabadora.set_recording_active(false)
	if wav == null or wav.data.is_empty():
		_fallas.append("%s: grabación vacía" % fase)
		return
	var ruta := _salida.path_join("sonido_%s.wav" % fase)
	wav.save_to_wav(ruta)
	print("PRUEBA_SONIDO grabado %s (%d bytes, %d Hz, estéreo=%s)" % [ruta, wav.data.size(), wav.mix_rate, wav.stereo])


func _correr() -> void:
	await _esperar(0.5)
	var sonido := get_node("/root/Sonido")
	var db_amb: float = sonido.config.db_ambiente

	# --- pasos (con ambiente)
	_grabar()
	Input.action_press("mover_adelante")
	await _esperar(3.0)
	Input.action_release("mover_adelante")
	await _esperar(0.7)
	_guardar("pasos")

	# --- motor: sin ambiente, para que solo se mida el motor
	sonido.config.db_ambiente = -80.0
	sonido.config.db_ambiente_en_carro = -80.0
	_carro = ESCENA_CARRO.instantiate()
	_carro.modelo = load(MODELO)
	add_child(_carro)
	_carro.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), _jugador.global_position + Vector3(0, 0.3, -4))
	await _esperar(1.0)
	_carro.subir(_jugador)
	await _esperar(1.5)               # que se apague el ambiente y entre la voz
	_csv = FileAccess.open(_salida.path_join("sonido_motor.csv"), FileAccess.WRITE)
	_csv.store_line("t,kmh,pitch,marcha,acel")
	_t0 = Time.get_ticks_msec()
	_grabar()
	await _esperar(2.0)
	Input.action_press("mover_adelante")
	await _esperar(9.0)
	Input.action_release("mover_adelante")
	await _esperar(3.0)
	_guardar("motor")
	_csv.close()
	_csv = null
	var vmax := 0.0
	print("PRUEBA_SONIDO motor: %s" % str(sonido.estadisticas()))

	# --- claxon
	Input.action_press("mover_atras")
	await _esperar(2.5)
	Input.action_release("mover_atras")
	await _esperar(1.0)
	_grabar()
	Input.action_press("claxon")
	await _esperar(1.2)
	var sonaba: bool = sonido.estadisticas().claxon
	Input.action_release("claxon")
	await _esperar(0.6)
	_guardar("claxon")
	if not sonaba:
		_fallas.append("el claxon no sonó con la acción «claxon»")

	# --- choque: de frente contra el muro
	_carro.linear_velocity = Vector3.ZERO
	_carro.angular_velocity = Vector3.ZERO
	_carro.global_transform = Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), Vector3(300, 0.3, -10))
	await _esperar(0.5)
	var choques_antes: int = sonido.registro.size()
	_grabar()
	Input.action_press("mover_adelante")
	for i in 60:
		await _esperar(0.1)
		vmax = maxf(vmax, absf(_carro.velocidad_kmh))
		if sonido.registro.size() > choques_antes:
			break
	Input.action_release("mover_adelante")
	await _esperar(1.5)
	_guardar("choque")
	var choques: Array = sonido.registro.slice(choques_antes)
	print("PRUEBA_SONIDO choque a %.0f km/h: %s" % [vmax, str(choques)])
	if choques.is_empty():
		_fallas.append("el choque contra el muro no sonó")

	# --- sirena: patrulla parada a 25 m con 1 estrella
	sonido.config.db_ambiente = db_amb
	var p: Carro = ESCENA_CARRO.instantiate()
	p.modelo = load(PATRULLA)
	_busqueda.add_child(p)
	p.global_transform = Transform3D(Basis.IDENTITY, _carro.global_position + Vector3(-25, 0.3, 8))
	await _esperar(0.5)
	_grabar()
	_busqueda.set("estrellas", 1)
	_busqueda.emit_signal("estrellas_cambiaron", 1)
	await _esperar(5.0)
	var sirena := p.get_node_or_null("SonidoSirena") as AudioStreamPlayer3D
	if sirena == null or not sirena.playing:
		_fallas.append("la patrulla no prendió la sirena")
	_busqueda.set("estrellas", 0)
	_busqueda.emit_signal("estrellas_cambiaron", 0)
	await _esperar(0.6)
	if sirena and sirena.playing:
		_fallas.append("la sirena siguió sin estrellas")
	_guardar("sirena")

	# --- límite de voces: 12 carros encendidos alrededor
	var extras: Array[Carro] = []
	for i in 12:
		var c: Carro = ESCENA_CARRO.instantiate()
		c.modelo = load(MODELO)
		c.set_meta("motor", true)
		add_child(c)
		var ang := TAU * i / 12.0
		c.global_transform = Transform3D(Basis.IDENTITY, _carro.global_position + Vector3(cos(ang), 0, sin(ang)) * (10.0 + 4.0 * i) + Vector3.UP * 0.3)
		extras.append(c)
	await _esperar(1.0)
	var est: Dictionary = sonido.estadisticas()
	print("PRUEBA_SONIDO voces con 14 carros encendidos (+patrulla): %s" % str(est))
	if est.motores != sonido.config.voces_motor:
		_fallas.append("voces de motor = %d, se esperaban %d" % [est.motores, sonido.config.voces_motor])

	print("PRUEBA_SONIDO costo_us=%.0f" % sonido.costo_us)
	# soltar todo y dejar que el AudioServer suelte las reproducciones antes de salir
	for c in extras:
		c.queue_free()
	p.queue_free()
	_carro.bajar()
	_carro.queue_free()
	_jugador.process_mode = Node.PROCESS_MODE_DISABLED
	await _esperar(0.1)
	sonido.silenciar()
	sonido.process_mode = Node.PROCESS_MODE_DISABLED
	await _esperar(0.3)
	if _fallas.is_empty():
		print("PRUEBA_SONIDO OK")
	else:
		print("PRUEBA_SONIDO FALLAS: %s" % "; ".join(_fallas))
	get_tree().quit(0 if _fallas.is_empty() else 1)


func _physics_process(_delta: float) -> void:
	if _csv == null or _carro == null:
		return
	var sonido := get_node("/root/Sonido")
	var voz = null
	for v in sonido._voces:
		if v.carro == _carro and not v.soltar:
			voz = v
	if voz == null:
		return
	_csv.store_line("%.3f,%.1f,%.3f,%d,%.2f" % [(Time.get_ticks_msec() - _t0) / 1000.0, _carro.velocidad_kmh,
		voz.bajo.pitch_scale, voz.marcha, voz.acel])
