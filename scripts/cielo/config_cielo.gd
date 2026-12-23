class_name ConfigCielo
extends Resource
## Cielo, hora del día y clima (scripts/cielo/cielo.gd, nodo «Cielo» de Mundo.tscn).
## Recurso: recursos/cielo/config_cielo.tres. Las curvas de color van por hora:
## en los Gradient el offset es hora / 24 (0.5 = mediodía).

@export_group("Hora")
## Minutos reales que dura un día completo del juego (24 h).
@export_range(4.0, 240.0, 1.0) var duracion_dia_min: float = 36.0
## Hora con la que arranca una partida normal.
@export_range(0.0, 24.0, 0.25) var hora_inicio: float = 9.0
## Hora fija cuando el juego corre con argumentos de prueba (capturas iguales
## siempre). Se cambia con -- --hora=18.5; -- --hora-corre deja correr el reloj.
@export_range(0.0, 24.0, 0.25) var hora_pruebas: float = 12.0
## Mostrar el reloj del juego junto al marcador (arriba a la derecha).
@export var mostrar_reloj: bool = true

@export_group("Sol y luna")
## Hora a la que sale y se mete el sol (Guadalajara: ~7:00 y ~19:30 todo el año, más o menos).
@export var hora_amanecer: float = 6.75
@export var hora_anochecer: float = 19.5
## Altura máxima del sol al mediodía (grados sobre el horizonte).
@export_range(10.0, 90.0) var elevacion_max_sol: float = 52.0
## Altura máxima de la luna a medianoche.
@export_range(10.0, 90.0) var elevacion_max_luna: float = 50.0
## Rumbo (grados, 0 = norte, 90 = este) por donde sale el sol; se mete por el
## simétrico (360 - rumbo) y al mediodía pasa por el sur.
@export var rumbo_salida: float = 95.0
## Bajo esta elevación (grados) la luz pasa del sol a la luna (sin sombras de noche).
@export var elevacion_cambio_luna: float = -3.0
## Las sombras se apagan cuando la luz directa es más débil que esto (ahorra
## dibujar todo otra vez para el mapa de sombras en la noche).
@export var energia_min_sombras: float = 0.12

@export_group("Colores por hora (offset = hora / 24)")
@export var cielo_arriba: Gradient
@export var cielo_horizonte: Gradient
## Color de la neblina (también el de los hitos lejanos y del horizonte del cielo).
@export var niebla: Gradient
@export var color_sol: Gradient
@export var color_ambiente: Gradient
## Energía de la luz directa (sol de día, luna de noche) y del ambiente, por hora (x = hora / 24).
@export var energia_sol: Curve
@export var energia_ambiente: Curve
## 0 = día, 1 = noche cerrada (faroles, estrellas, ventanas), por hora (x = hora / 24).
@export var noche: Curve
## Fracción de ventanas encendidas por hora (x = hora / 24): sube al anochecer
## y baja de madrugada.
@export var ventanas: Curve

@export_group("Clima")
## Probabilidad de cada clima al cambiar (se normalizan).
@export var prob_soleado: float = 0.55
@export var prob_nublado: float = 0.27
@export var prob_lluvia: float = 0.18
## Cuántas horas del juego dura un clima (al azar entre las dos).
@export var horas_clima_min: float = 2.0
@export var horas_clima_max: float = 7.0
## Segundos reales que tarda en pasar de un clima a otro.
@export var transicion_s: float = 45.0
## Cobertura de nubes (0 = despejado, 1 = cerrado) en cada clima.
@export_range(0.0, 1.0) var nubes_soleado: float = 0.3
@export_range(0.0, 1.0) var nubes_nublado: float = 0.8
@export_range(0.0, 1.0) var nubes_lluvia: float = 1.0
## Multiplica la luz del sol con nublado / lluvia.
@export_range(0.0, 1.0) var luz_nublado: float = 0.45
@export_range(0.0, 1.0) var luz_lluvia: float = 0.25
## Cuánto se agrisa el cielo y la neblina (0 = nada, 1 = gris parejo).
@export_range(0.0, 1.0) var gris_nublado: float = 0.55
@export_range(0.0, 1.0) var gris_lluvia: float = 0.8
## La neblina se cierra con lluvia: multiplica su inicio y fin.
@export_range(0.05, 1.0) var niebla_lluvia: float = 0.35
## Velocidad de las nubes (m/s en el plano de nubes) y su dirección (x, z).
@export var viento: Vector2 = Vector2(6.0, 2.5)

@export_group("Lluvia")
@export var gotas: int = 1400
## Caja alrededor de la cámara donde caen las gotas (m).
@export var lluvia_radio_m: float = 22.0
@export var lluvia_alto_m: float = 16.0
@export var lluvia_velocidad: float = 20.0
@export var gota_largo_m: float = 0.7
@export var gota_ancho_m: float = 0.035
@export var gota_color: Color = Color(0.78, 0.82, 0.9, 0.45)
## Segundos reales en mojarse y secarse el piso.
@export var mojarse_s: float = 40.0
@export var secarse_s: float = 150.0
## Sonido en loop (propio, ruido filtrado: herramientas/generar_lluvia.sh).
@export var sonido_lluvia: AudioStream
@export var volumen_lluvia_db: float = -9.0
## Relámpagos con lluvia: veces por minuto real (0 = sin relámpagos).
@export var relampagos_por_min: float = 1.2

@export_group("Noche: faroles y ventanas")
## Brillo (sprite) sobre la cabeza de cada farol (Mob_poste) de los cuadros cargados.
@export var brillo_faroles: bool = true
@export var farol_altura_m: float = 3.9
@export var farol_brillo_tam_m: float = 1.6
@export var farol_color: Color = Color(1.0, 0.78, 0.45)
## Hasta qué distancia de la cámara se ponen brillos de farol.
@export var farol_brillo_radio_m: float = 450.0
## Luces de verdad (OmniLight3D sin sombra) en los faroles más cercanos a la cámara.
## Cada una cuesta luz por pixel en lo que toca: pocas.
@export_range(0, 16) var luces_farol: int = 6
@export var luz_farol_rango_m: float = 13.0
@export var luz_farol_energia: float = 1.6
## Color y fuerza de las ventanas encendidas y la luz de los monumentos de noche:
## uniformes de recursos/mat_ciudad.tres (ventana_*), recursos/mat_silueta.tres y
## recursos/mat_monumentos.tres (luz_noche*). La hora solo pone cuántas (curva `ventanas`).

@export_group("Teclas (depuración)")
## Adelanta 1 hora / cambia de clima, solo con el MODO DIOS prendido (versión
## privada; scripts/modo_dios/modo_dios.gd). KEY_NONE para desactivar.
@export var tecla_hora: Key = KEY_F7
@export var tecla_clima: Key = KEY_F8
