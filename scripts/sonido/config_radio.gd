class_name ConfigRadio
extends Resource
## Parámetros de la radio del carro (autoload Radio, scripts/sonido/radio.gd).
## Se editan en recursos/sonido/config_radio.tres. Volúmenes en dB, tiempos en s.
## Las estaciones (audio y textos) salen de scripts/sonido/generar_radio.py.

@export var estaciones: Array[EstacionRadio] = []
@export var estatica: AudioStream            ## ruido corto al cambiar de estación
## Logo de cada estación, en el mismo orden que `estaciones` (recursos/ui/radio/,
## arte propio). Se ve sobre el nombre en el letrero; sin logo, solo el texto.
@export var logos: Array[Texture2D] = []

@export_group("Volumen")
@export var bus := "Radio"
## Volumen inicial (0..1) si el jugador no ha guardado nada en user://radio.cfg.
@export_range(0.0, 1.0, 0.01) var volumen := 0.7
@export var db_musica := -6.0
@export var db_estatica := -14.0
@export var fundido := 0.35                  ## s para subir/bajar (encender, apagar, bajarse)
## Baja la radio cuando hay una patrulla con sirena cerca (estrellas > 0).
@export var db_bajo_sirena := -9.0
@export var distancia_sirena := 60.0
## Baja la radio durante la cuenta 3-2-1 de las carreras.
@export var db_bajo_cuenta := -14.0

@export_group("Comportamiento")
## Al subirse arranca una estación al azar; si no, la última.
@export var estacion_al_azar := true
## Probabilidad de que el carro venga con la radio apagada.
@export_range(0.0, 1.0, 0.01) var probabilidad_apagada := 0.0
## Las estaciones siguen "al aire" aunque no las oigas: al sintonizar entras a
## media canción, según el reloj del juego.
@export var tiempo_continuo := true

@export_group("Controles")
@export var tecla_siguiente: Key = KEY_R
@export var tecla_anterior: Key = KEY_NONE
@export var boton_siguiente: JoyButton = JOY_BUTTON_DPAD_RIGHT
@export var boton_anterior: JoyButton = JOY_BUTTON_DPAD_LEFT
## La rueda del mouse cambia de estación mientras manejas.
@export var usar_rueda := true
## En el cel (controles táctiles) un botón de contexto cambia de estación en carro.
@export var boton_tactil := "Radio »"

@export_group("Letrero y subtítulos")
@export var texto_apagada := "Radio apagada"
@export var letrero_visible := 3.0           ## s que se ve el nombre de la estación
@export var letrero_desvanecer := 0.8
@export var letra_nombre := 0.055            ## fracción del alto de la ventana
@export var letra_lema := 0.026
@export var letra_subtitulo := 0.03
@export var margen_arriba := 0.05            ## fracción del alto
@export var tam_logo := 0.16                 ## lado del logo, fracción del alto
@export var subtitulos := true               ## texto del locutor/anuncio abajo al centro
@export var mostrar_cancion := true          ## «Título» — Grupo bajo el lema al empezar una canción
@export var color_subtitulo := Color(1, 1, 1, 1)
@export var color_contorno := Color(0.05, 0.05, 0.05, 1)
