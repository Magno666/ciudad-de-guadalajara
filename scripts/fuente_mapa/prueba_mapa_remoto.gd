extends Node
## Mide el mapa remoto (docs/mapa_web.md) con el juego corriendo:
##   KARAVUN_MAPA_AUTH=usuario:contraseña godot [--headless] res://escenas/Arranque.tscn -- \
##     --mapa-http=https://servidor/mapa/ --mapa-remoto-prueba=/ruta/salida.json \
##     [--velocidad=15] [--km=3] [--rumbo=90] [--mapa-foto=/ruta/foto.png]
## 1. Espera a que la ciudad alrededor de la aparición esté lista (tiempo y MB).
## 2. Lleva al jugador en línea recta (rumbo en grados, 0 = norte, 90 = este) a
##    `velocidad` m/s por `km` km, pegado al piso; si Ciudad pausa porque el
##    cuadro no llegó, se detiene igual que el jugador.
## 3. Escribe un JSON con MB iniciales, MB por km, pausas y lo que bajó por carpeta.
## La cuelga Ciudad cuando ve --mapa-remoto-prueba.

var ciudad: Ciudad
var _salida := ""
var _vel := 15.0
var _km := 3.0
var _rumbo := 90.0
var _captura := ""
var _fase := "esperando"
var _bytes_inicio := 0
var _recorrido := 0.0
var _t_pausado := 0.0
var _t_mov := 0.0
var _res := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mapa-remoto-prueba="):
			_salida = a.trim_prefix("--mapa-remoto-prueba=")
		elif a.begins_with("--velocidad="):
			_vel = float(a.trim_prefix("--velocidad="))
		elif a.begins_with("--km="):
			_km = float(a.trim_prefix("--km="))
		elif a.begins_with("--rumbo="):
			_rumbo = float(a.trim_prefix("--rumbo="))
		elif a.begins_with("--mapa-foto="):
			_captura = a.trim_prefix("--mapa-foto=")


func _process(delta: float) -> void:
	match _fase:
		"esperando":
			if ciudad.ms_ciudad_lista >= 0:
				_res["ms_cuadro_jugador"] = ciudad.ms_cuadro_jugador
				_res["ms_ciudad_lista"] = ciudad.ms_ciudad_lista
				_res["mb_ciudad_lista"] = FuenteMapa.bytes_bajados / 1048576.0
				_res["archivos_ciudad_lista"] = FuenteMapa.archivos_bajados
				_res["cuadros_cargados"] = ciudad.cuadros_cargados()
				_res["pausas_arranque"] = ciudad.pausas
				_fase = "silueta"
				_t_mov = 0.0
		"silueta":
			# deja que la silueta lejana termine de bajar (cuenta aparte)
			_t_mov += delta
			var e := FuenteMapa.estadisticas()
			if (e["cola"] == 0 and e["activos"] == 0 and _t_mov > 2.0) or _t_mov > 60.0:
				_res["mb_con_silueta"] = FuenteMapa.bytes_bajados / 1048576.0
				_res["ms_con_silueta"] = Time.get_ticks_msec()
				if _captura != "":
					get_viewport().get_texture().get_image().save_png(_captura.get_basename() + "_inicio.png")
				_bytes_inicio = FuenteMapa.bytes_bajados
				_res["por_carpeta_inicio"] = FuenteMapa.bytes_por_carpeta.duplicate()
				_fase = "moviendo"
				_t_mov = 0.0
		"moviendo":
			_t_mov += delta
			if get_tree().paused:
				_t_pausado += delta
				return
			var j := ciudad.objetivo
			var r := deg_to_rad(_rumbo)
			var paso := Vector3(sin(r), 0.0, -cos(r)) * _vel * delta
			var p := j.global_position + paso
			p.y = ciudad.altura_escena(p) + 1.0
			j.global_position = p
			if j is CharacterBody3D:
				(j as CharacterBody3D).velocity = Vector3.ZERO
			_recorrido += paso.length()
			if _recorrido >= _km * 1000.0:
				_terminar()


func _terminar() -> void:
	_fase = "fin"
	var mb := (FuenteMapa.bytes_bajados - _bytes_inicio) / 1048576.0
	_res["km"] = _recorrido / 1000.0
	_res["velocidad_m_s"] = _vel
	_res["mb_recorrido"] = mb
	_res["mb_por_km"] = mb / maxf(0.001, _recorrido / 1000.0)
	_res["s_moviendo"] = _t_mov
	_res["s_pausado"] = _t_pausado
	_res["pausas_total"] = ciudad.pausas
	_res["estadisticas"] = FuenteMapa.estadisticas()
	_res["en_piso_relieve"] = absf(ciudad.objetivo.global_position.y - ciudad.altura_escena(ciudad.objetivo.global_position) - 1.0) < 0.5
	if _captura != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_captura.get_basename() + "_fin.png")
	var texto := JSON.stringify(_res, "  ")
	print("prueba_mapa_remoto: ", texto)
	if _salida != "":
		var f := FileAccess.open(_salida, FileAccess.WRITE)
		f.store_string(texto)
		f.close()
	get_tree().quit()
