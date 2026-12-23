class_name ConfigCarreras
extends Resource
## Parámetros de las carreras clandestinas (scripts/carreras/carreras.gd).
## Distancias en metros, velocidades en km/h, tiempos en segundos.

@export var rutas: Array[RutaCarrera] = []

@export_group("Arranque")
@export var tecla_iniciar: Key = KEY_E                    ## tecla física para empezar junto al marcador
## En el cel (controles táctiles) el botón «E» sale en carro junto al marcador.
@export var texto_iniciar_tactil := "Toca %s para correr"
@export var boton_iniciar: JoyButton = JOY_BUTTON_X       ## botón del control
@export var radio_activar: float = 14.0                   ## m del marcador para poder empezar
@export var radio_aviso: float = 40.0                     ## m del marcador para mostrar el letrero
@export var cuenta_regresiva: int = 3                     ## 3-2-1
@export var segundos_por_numero: float = 1.0
@export var segundos_arranca: float = 0.8                 ## cuánto se ve "¡ARRANCA!"
@export var distancia_parrilla: float = 26.0              ## m sobre el trazo de la primera fila de la parrilla
@export var separacion_filas: float = 9.0
@export var columna_fraccion: float = 0.22                ## columnas a ± ancho × esto del eje
@export var columna_min: float = 2.3
@export var columna_max: float = 3.2

@export_group("Marcador de inicio")
@export var marcador_radio: float = 3.5
@export var marcador_alto: float = 45.0
@export var marcador_color: Color = Color(1.0, 0.45, 0.1, 0.35)
@export var marcador_visible_hasta: float = 700.0         ## m (visibility range)
@export var letrero_visible_hasta: float = 120.0
@export var letrero_altura: float = 6.0
@export var letrero_tamano: int = 96                       ## px de la fuente del Label3D
@export var letrero_escala: float = 0.03

@export_group("Puntos de control")
@export var radio_min: float = 8.0                        ## radio del arco (y de paso) mínimo
@export var radio_max: float = 14.0
@export var margen_radio: float = 2.5                     ## m extra sobre la media anchura de la calle
@export var grosor_arco: float = 0.7
@export var altura_centro: float = 0.45                   ## fracción del radio a la que va el centro (arco medio enterrado)
@export var color_control: Color = Color(1.0, 0.85, 0.1, 0.75)
@export var color_siguiente: Color = Color(1.0, 0.85, 0.1, 0.25)
@export var color_meta: Color = Color(1.0, 0.15, 0.15, 0.8)
@export var segmentos_arco: int = 28

@export_group("Flecha")
@export var flecha_altura: float = 3.4                    ## m sobre el carro
@export var flecha_largo: float = 1.8
@export var flecha_ancho: float = 0.7
@export var flecha_inclinacion: float = 40.0              ## grados que sube la punta: se ve de frente desde la cámara y apunta "hacia arriba" en pantalla
@export var flecha_color: Color = Color(1.0, 0.85, 0.1, 0.9)

@export_group("Rivales")
@export var rivales: int = 3                              ## 1-3
@export var modelos_rivales: Array[PackedScene] = []
@export var colores_rivales: Array[Color] = []
@export var habilidad_min: float = 0.86                   ## fracción de la velocidad del perfil
@export var habilidad_max: float = 0.97
@export var velocidad_max: float = 135.0                  ## km/h en recta
@export var velocidad_vuelta: float = 30.0                ## km/h en una vuelta de 90°
@export var ventana_vuelta: float = 15.0                  ## m: dobleces más juntos que esto cuentan como una vuelta
@export var desaceleracion: float = 5.5                   ## m/s² con que planean frenar
@export var mirada_base: float = 4.5                      ## m de "pure pursuit"
@export var mirada_por_velocidad: float = 0.4             ## + m por m/s
@export var ganancia_acelerador: float = 0.3              ## acelerador por (m/s) de diferencia
@export var ganancia_freno: float = 0.9                   ## freno por (m/s) de más (frena fuerte antes de las vueltas)
@export var carriles: PackedFloat32Array = PackedFloat32Array([0.18, 0.06, 0.3])  ## desvío a la derecha del eje (× ancho) por rival
@export var carril_max: float = 4.5
@export var carril_exterior: float = 0.06                 ## en vueltas se abre a la izquierda/derecha (× ancho) hacia afuera
@export var zona_vuelta: float = 22.0                     ## m antes y después de la vuelta en que se abre
@export var angulo_vuelta_min: float = 25.0               ## grados: menos que esto no cuenta como vuelta
@export var esquivar_base: float = 10.0                   ## m adelante en que busca carros que le estorben
@export var esquivar_por_velocidad: float = 1.3           ## + m por m/s
@export var esquivar_ancho: float = 2.4                   ## m de lado a lado que cuenta como "en su camino" (y lo que se hace a un lado)
@export var esquivar_margen: float = 1.8                  ## m que deja con la orilla de la calle
@export var rapidez_esquivar: float = 3.0                 ## m/s de movimiento lateral
@export var cada_cuadros_esquivar: int = 4
@export var ventaja_ligazo: float = 120.0                 ## m: más adelantado que esto del jugador, afloja
@export var factor_aflojar: float = 0.82
@export var factor_alcanzar: float = 1.12                 ## atrás más de ventaja_ligazo: aprieta
@export var radio_fisica: float = 140.0                   ## más lejos del jugador van "en riel" (sin física)
@export var histeresis_fisica: float = 20.0
@export var altura_riel: float = 0.07
@export var aceleracion_riel: float = 4.0                 ## m/s² en riel
@export var segundos_atorado: float = 3.0                 ## parado tanto → reaparece sobre el trazo
@export var desvio_reaparecer: float = 30.0               ## m fuera del trazo → reaparece

@export_group("Reglas")
@export var distancia_cancelar: float = 160.0             ## m lejos de la ruta → se cancela
@export var distancia_aviso: float = 80.0                 ## m: avisa que se está saliendo
@export var ventana_proyeccion: int = 12                  ## tramos del trazo que se revisan alrededor del avance
@export var premio_participar_seguidores: int = 3         ## si terminas pero no ganas
@export var segundos_resultado: float = 5.0               ## letrero del resultado
@export var segundos_limpiar: float = 8.0                 ## rivales se quitan tras terminar/cancelar
@export var archivo_records: String = "user://carreras.cfg"

@export var letrero_rival_altura: float = 2.6             ## m: nombre sobre un rival con nombre (misiones)
@export var letrero_rival_tamano: float = 0.0016          ## pixel_size del letrero (tamaño fijo en pantalla)

@export_group("Pantalla")
@export var tamano_letra: float = 0.03                    ## fracción del alto de la ventana
@export var tamano_cuenta: float = 0.2
@export var tamano_resultado: float = 0.07
@export var color_texto: Color = Color(0.98, 0.95, 0.85)
@export var color_cuenta: Color = Color(1.0, 0.8, 0.15)
