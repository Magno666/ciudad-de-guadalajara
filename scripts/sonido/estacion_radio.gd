class_name EstacionRadio
extends Resource
## Una estación de la radio del carro. Los .tres (recursos/sonido/radio/
## estacion_*.tres) los escribe scripts/sonido/generar_radio.py junto con el
## audio: edita las estaciones allá y regenera.

@export var nombre := ""
@export var lema := ""                       ## segunda línea del letrero
@export var color := Color.WHITE             ## color del letrero
@export var canciones: Array[AudioStream] = []
@export var titulos: PackedStringArray = []  ## uno por canción («Título» — Grupo)
## Cortinillas, locutores y anuncios (con su texto para los subtítulos).
@export var cortes: Array[AudioStream] = []
@export var textos_cortes: PackedStringArray = []
## Canciones entre corte y corte (0 = solo cortes: estación de puro hablar).
@export var canciones_por_corte := 1
