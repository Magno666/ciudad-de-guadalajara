extends Node
## Prueba con el juego corriendo de "¿Dónde está streameando?":
##   godot res://escenas/Mundo.tscn -- --streaming-prueba=/ruta/streaming
## Espera el directo, toma fotos (…_envivo.png, …_termometro.png,
## …_encontrado.png, …_siguiente.png), teletransporta al jugador cerca y luego
## junto a Vecino, imprime datos y cierra.

var streaming: Streaming
var _base := "/tmp/streaming"
var _solo_cambio := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--streaming-prueba="):
			_base = a.trim_prefix("--streaming-prueba=")
		if a.begins_with("--min_lugar="):  # prueba que "cambia de lugar" si tardas
			streaming.config.minutos_por_lugar = float(a.trim_prefix("--min_lugar="))
			_solo_cambio = true
		if a.begins_with("--dist_min="):   # para probar lejos (recentrado del origen)
			streaming.config.distancia_min_m = float(a.trim_prefix("--dist_min="))
	_correr.call_deferred()


func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var ruta := "%s_%s.png" % [_base, nombre]
	get_viewport().get_texture().get_image().save_png(ruta)
	print("prueba_streaming: foto ", ruta)


func _reporte(etapa: String) -> void:
	var e: Node3D = streaming.vecino
	var c := streaming.ciudad
	print("prueba_streaming[%s]: estado=%s objetivo_real=%s dist=%.1f colocado=%s esp_real=%s origen=%s cuadros=%d fps=%d seg=%d etse=%d" % [
		etapa, streaming.estado, streaming.objetivo_real, streaming.distancia_al_objetivo(),
		e.call("esta_colocado"), c.a_real(e.global_position), c.origen, c.cuadros_cargados(),
		Engine.get_frames_per_second(), Progreso.valor("seguidores"), Progreso.valor("fama")])


func _llevar_jugador(real: Vector3) -> void:
	var j := streaming.jugador
	j.global_position = streaming.ciudad.a_escena(real) + Vector3.UP * 1.0
	if j is CharacterBody3D:
		(j as CharacterBody3D).velocity = Vector3.ZERO


func _correr() -> void:
	var t := 0.0
	while streaming.estado != "en_vivo" and t < 40.0:
		await _esperar(0.5)
		t += 0.5
	await _esperar(1.0)
	_reporte("en_vivo")
	print("prueba_streaming: pista=", streaming._pista.text)
	await _foto("envivo")
	if _solo_cambio:
		var antes := streaming.objetivo_real
		await _esperar(streaming.config.minutos_por_lugar * 60.0 + 3.0)
		_reporte("cambio")
		print("prueba_streaming: cambio_de_lugar=%s pista=%s" % [antes != streaming.objetivo_real, streaming._pista.text])
		await _foto("cambio")
		get_tree().quit()
		return
	# cerca: unos 60 m
	var obj := streaming.objetivo_real
	_llevar_jugador(obj + Vector3(0, 0, 60))
	var t2 := 0.0
	while not streaming.vecino.call("esta_colocado") and t2 < 30.0:
		await _esperar(0.5)
		t2 += 0.5
	await _esperar(2.0)
	_reporte("cerca")
	await _foto("termometro")
	# junto a él, un poco de lado (la cámara del jugador mira hacia -Z)
	var esp_real := streaming.ciudad.a_real(streaming.vecino.global_position)
	_llevar_jugador(esp_real + Vector3(2.4, 0, 2.2))
	await _esperar(1.5)
	_reporte("encontrado")
	await _foto("encontrado")
	await _esperar(streaming.config.espera_al_encontrar_s + 4.0)
	_reporte("siguiente")
	print("prueba_streaming: pista=", streaming._pista.text)
	await _foto("siguiente")
	# apagar con la acción
	var ev := InputEventAction.new()
	ev.action = Streaming.ACCION
	ev.pressed = true
	Input.parse_input_event(ev)
	await _esperar(1.0)
	_reporte("apagado")
	get_tree().quit()
