class_name CalidadAuto
extends Node
## Baja la calidad de vista sola si el juego va lento (ver ConfigCalidadAuto).
## La crea vista.gd cuando el jugador no ha elegido calidad. No guarda nada en
## user://opciones.cfg: si el jugador elige una calidad en Opciones, esta se
## apaga (Vista.aplicar_preset la quita).
## Motivo (2026-12-19): en la laptop de pruebas la vista «media» iba a 11–20 FPS
## con 1–1.7 millones de triángulos por cuadro.

const CONFIG := preload("res://recursos/config_calidad_auto.tres")

var vista: Vista
var _t := 0.0
var _lento := 0.0
var _espera := 0.0


func _ready() -> void:
	_espera = CONFIG.espera_inicio_s


func _process(delta: float) -> void:
	if get_tree().paused or vista == null or vista.actual == null:
		return
	if _espera > 0.0:
		_espera -= delta
		return
	if Engine.get_frames_per_second() < CONFIG.fps_min:
		_lento += delta
	else:
		_lento = maxf(0.0, _lento - delta * 2.0)
	if _lento < CONFIG.segundos_lento:
		return
	_lento = 0.0
	_espera = CONFIG.espera_entre_s
	var siguiente := _siguiente(vista.actual.nombre)
	if siguiente == "":
		set_process(false)  # ya está en la más ligera
		return
	print("CalidadAuto: %d FPS en «%s» → «%s»" % [Engine.get_frames_per_second(), vista.actual.nombre, siguiente])
	vista.aplicar_sin_guardar(siguiente)


func _siguiente(nombre: String) -> String:
	var i := CONFIG.orden.find(nombre)
	if i < 0:
		return ""
	for j in range(i + 1, CONFIG.orden.size()):
		for p in vista.presets:
			if p.nombre == CONFIG.orden[j]:
				return p.nombre
	return ""
