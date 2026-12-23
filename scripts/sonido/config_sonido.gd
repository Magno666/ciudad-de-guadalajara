class_name ConfigSonido
extends Resource
## Parámetros del sonido (autoload Sonido, scripts/sonido/sonido.gd). Se editan
## en recursos/sonido/config_sonido.tres. Volúmenes en dB (0 = el archivo tal
## cual), distancias en metros, tiempos en segundos.

@export_group("Archivos")
@export var motor_bajo: AudioStream      ## loop del motor sin carga (≈1200 rpm)
@export var motor_carga: AudioStream     ## loop del motor acelerando (mismo tono base)
@export var claxon: AudioStream          ## loop mientras se mantiene la tecla
@export var sirena: AudioStream          ## loop de la patrulla
@export var choques: Array[AudioStream] = []   ## [leve, fuerte]
@export var golpe_suave: AudioStream     ## atropello / empujón
@export var pasos: Array[AudioStream] = []
@export var ambiente: AudioStream        ## loop de ciudad (rumor, tránsito lejano, murmullo)

@export_group("Volumen general (lo que se guarda en Opciones es aparte)")
@export var bus_efectos := "Efectos"
## Volumen inicial (0..1) si el jugador no ha guardado nada en user://sonido.cfg.
@export_range(0.0, 1.0, 0.01) var volumen_general := 0.8
@export_range(0.0, 1.0, 0.01) var volumen_efectos := 1.0
## En la web el navegador no deja sonar nada hasta el primer clic/tecla: hasta
## entonces no arranca ningún loop.
@export var esperar_input_web := true
## Limitador en Master (PC/Android; en la web los efectos de bus no corren).
@export var limitador := true
@export var limitador_techo_db := -0.5

@export_group("Motor")
## Cuántos motores suenan a la vez (los más cercanos a la cámara; el del jugador siempre).
@export_range(1, 16) var voces_motor := 6
@export var radio_motor := 90.0           ## más lejos no se le asigna voz
@export var intervalo_asignar := 0.25     ## cada cuánto se reparten las voces
@export var fundido_voz := 0.2            ## s para entrar/salir una voz (sin chasquidos)
@export var rpm_muestra := 1200.0         ## rpm a las que se grabó/sintetizó el loop (pitch 1)
## Rpm "de juego": el rango está comprimido (850-3500 en vez de 850-6500) para
## que el loop no se deforme al subirle el tono (pitch 0.7 a 2.9).
@export var rpm_ralenti := 850.0
@export var rpm_max := 3500.0
## Fin de cada marcha como fracción de la velocidad máxima del carro.
@export var marchas: PackedFloat32Array = PackedFloat32Array([0.16, 0.32, 0.52, 0.75, 1.0])
## Tras subir de marcha las rpm caen a esta fracción de rpm_max.
@export_range(0.1, 0.9) var rpm_tras_cambio := 0.58
## rpm extra con el acelerador a fondo en primera (arrancando, "acelerón").
@export_range(0.0, 1.0) var acelerada_en_primera := 0.5
@export var suavizado_rpm := 7.0          ## 1/s (más = sigue más rápido)
@export var db_motor := -9.0              ## tránsito / patrullas
@export var db_motor_jugador := -9.0
## Mezcla de capas: la de carga sube con el acelerador.
@export var db_capa_bajo := 0.0
@export var db_capa_carga := -2.0
@export var unidad_motor := 7.0           ## unit_size del AudioStreamPlayer3D
## El del jugador se atenúa menos: la cámara se aleja y se atrasa con la velocidad.
@export var unidad_motor_jugador := 18.0
## Volumen (lineal) en ralentí relativo al de rpm_max: el motor suena más fuerte revolucionado.
@export_range(0.1, 1.0) var volumen_en_ralenti := 0.65
@export var tono_min := 0.55
@export var tono_max := 3.0

@export_group("Claxon")
@export var db_claxon := -7.0
@export var unidad_claxon := 12.0
@export var distancia_claxon := 220.0

@export_group("Choques")
## Cambio de velocidad (m/s) en un solo cuadro de física para que cuente como golpe.
@export var dv_minimo := 3.0
## Desde aquí es el golpe fuerte (con vidrio) y el volumen máximo.
@export var dv_fuerte := 10.0
@export var db_choque_min := -20.0
@export var db_choque_max := 0.0
@export var radio_choques := 120.0        ## solo se vigilan carros a esta distancia de la cámara
@export var enfriamiento_choque := 0.35   ## s entre golpes del mismo carro
@export var unidad_choque := 20.0
@export var voces_choque := 4
@export var db_atropello := -6.0

@export_group("Sirena")
@export var sirenas_max := 3              ## solo las patrullas más cercanas suenan
@export var db_sirena := -7.0
@export var unidad_sirena := 16.0
@export var distancia_sirena := 320.0

@export_group("Pasos")
@export var zancada_caminar := 0.75       ## m entre pasos
@export var zancada_correr := 1.25
@export var umbral_correr := 4.5          ## m/s: más rápido = corriendo
@export var db_pasos := -8.0
@export var db_pasos_correr := -5.0
@export var variacion_tono_pasos := 0.12

@export_group("Ambiente")
@export var db_ambiente := -19.0
@export var db_ambiente_en_carro := -25.0  ## adentro del carro se oye menos la calle
@export var fundido_ambiente := 1.5
