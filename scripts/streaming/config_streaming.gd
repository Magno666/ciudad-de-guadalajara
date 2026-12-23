class_name ConfigStreaming
extends Resource
## Parámetros de "¿Dónde está streameando?" (recursos/streaming/config_streaming.tres).

@export_group("Arranque y tecla")
@export var retardo_inicio_s := 6.0          ## se activa sola tras estos segundos (≤0 = no)
@export var tecla := KEY_T                   ## activa/desactiva la mecánica
@export var boton_mando := JOY_BUTTON_BACK   ## igual, con mando (-1 = ninguno)
## Textos (%s = la tecla). Apagado queda un botoncito para volver a prenderlo
## (también con el dedo).
@export var texto_apagar := "[%s] apagar"
@export var texto_prender := "● EN VIVO  ·  [%s] prender"
@export var texto_buscando := "● EN VIVO  ·  buscando señal…"
## Con controles táctiles (celular) no hay tecla: tocar el panel lo cierra y
## tocar el botoncito lo prende.
@export var texto_apagar_tactil := "toca para cerrar"
@export var texto_prender_tactil := "● EN VIVO  ·  toca para prender"

@export_group("Lugares")
@export var distancia_min_m := 250.0         ## primer lugar: al menos esto del jugador
@export var ventana_distancia_m := 450.0     ## y a lo más distancia_min + ventana
@export var extra_por_encontrado_m := 120.0  ## cada vez que lo encuentras, más lejos
@export var distancia_min_tope_m := 2200.0
@export var recientes_sin_repetir := 12      ## no repite los últimos N lugares
@export var radio_banqueta_m := 60.0         ## busca banqueta a menos de esto del lugar
@export var radio_colocar_m := 3.0           ## tolerancia al pararse en el punto ya calculado
@export var intentos_max := 8                ## lugares que prueba si no hay banqueta
@export var minutos_por_lugar := 4.0         ## si tardas más, "cambia de lugar"

@export_group("Encontrarlo")
@export var radio_encontrar_m := 4.0
@export var seguidores_base := 25
@export var seguidores_por_racha := 10       ## + esto por cada encuentro previo
@export var seguidores_por_km := 20          ## + esto por km que estaba lejos
@export var fama_por_encontrar := 5
@export var espera_al_encontrar_s := 5.0     ## tiempo que se queda diciendo su frase

@export_group("Termómetro (de frío a caliente)")
@export var umbrales_m := PackedFloat32Array([900.0, 450.0, 200.0, 80.0, 25.0])
@export var etiquetas := PackedStringArray(["Congelado", "Frío", "Templado", "Tibio", "Caliente", "¡Te quemas!"])
@export var color_frio := Color(0.35, 0.6, 1.0)
@export var color_caliente := Color(1.0, 0.25, 0.12)
@export var distancia_escala_m := 1200.0     ## a esta distancia la barra queda vacía

@export_group("Mini vista EN VIVO")
@export var vista_tamano := Vector2i(224, 126)
@export var vista_cada_s := 3.0              ## cada cuánto se vuelve a renderizar
@export var vista_giro_grados := 55.0        ## cuánto gira la cámara entre cuadros
@export var vista_distancia_m := 2.4
@export var vista_altura_m := 1.75
@export var vista_mira_altura_m := 1.45
@export var vista_fov := 70.0
@export var vista_lejos_m := 260.0
@export var vista_radio_cuadros_m := 125.0   ## carga los cuadros a menos de esto del lugar
@export var vista_suelo := Color(0.56, 0.54, 0.5)

@export_group("Panel")
@export var ancho_panel_frac := 0.26         ## fracción del ancho de la ventana
@export var letra_frac := 0.024              ## fracción del alto de la ventana
@export var margen_frac := 0.02
@export var color_fondo := Color(0.06, 0.05, 0.09, 0.78)
@export var color_vivo := Color(0.95, 0.15, 0.2)
@export var espectadores_min := 3
@export var espectadores_max := 2400
