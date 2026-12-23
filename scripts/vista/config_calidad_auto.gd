class_name ConfigCalidadAuto
extends Resource
## Calidad automática (recursos/config_calidad_auto.tres; la usa
## scripts/vista/calidad_auto.gd): si el juego va lento un rato seguido, baja
## la calidad de vista un escalón. Solo cuando el jugador NO ha elegido calidad
## en Opciones (lo que él elige manda) y nunca en las pruebas (con argumentos).

@export var activa := true
## Promedio de FPS por debajo del cual se cuenta como «lento».
@export var fps_min: float = 22.0
## Segundos seguidos lento (jugando, sin pausa) antes de bajar un escalón.
@export var segundos_lento: float = 6.0
## No mide los primeros segundos (carga, shaders que se compilan la primera vez).
@export var espera_inicio_s: float = 15.0
## Después de bajar, espera esto antes de volver a medir.
@export var espera_entre_s: float = 10.0
## Orden de más a menos pesado; solo se usan los presets que existan en Vista.
@export var orden := PackedStringArray(["alta", "media", "baja", "celular"])
