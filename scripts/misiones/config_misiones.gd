class_name ConfigMisiones
extends Resource
## Parámetros del sistema de misiones (recursos/misiones/config_misiones.tres).

@export var misiones: Array[Mision] = []
@export var archivo := "user://misiones.cfg"     ## misiones hechas

@export_group("Teclas")
@export var tecla_accion: Key = KEY_E            ## empezar (junto al marcador), seguir diálogo, rebatir criticos
@export var tecla_accion_2: Key = KEY_ENTER      ## también sigue el diálogo
@export var boton_accion: JoyButton = JOY_BUTTON_X
@export var tecla_saltar: Key = KEY_TAB          ## salta el diálogo completo
@export var boton_saltar: JoyButton = JOY_BUTTON_LEFT_SHOULDER
@export var tecla_abandonar: Key = KEY_BACKSPACE ## abandona la misión (cuenta como fallida)

@export_group("Celular (controles táctiles)")
## Sin teclado: la E es el botón «E» de la pantalla (en carro sale solo junto
## al marcador) y lo demás va en botones de contexto (ControlesTactiles).
@export var texto_empezar_tactil := "Toca %s para empezar"
@export var texto_criticos_tactil := "Toca %s: corre a las criticos"
@export var texto_criticos_tecla := "%s: corre a las criticos"
@export var pista_dialogo_tactil := "Toca «Seguir» o «Saltar»"
@export var tactil_seguir := "Seguir"
@export var tactil_saltar := "Saltar"
@export var tactil_abandonar := "Abandonar"
## Abandonar pide un segundo toque (un dedo distraído no te tumba la misión).
@export var tactil_abandonar_confirmar := "¿Abandonar? Toca otra vez"
@export var segundos_confirmar := 3.0

@export_group("Marcador de inicio")
@export var radio_activar := 4.0                 ## m del marcador para poder empezar
@export var radio_activar_carro := 9.0           ## … si vas en carro
@export var radio_aviso := 30.0                  ## m para mostrar el letrero arriba a la izquierda
@export var marcador_radio := 1.6
@export var marcador_alto := 40.0
@export var marcador_color := Color(1.0, 0.92, 0.15, 0.4)       ## amarillo (las carreras son naranjas)
@export var marcador_color_bloqueado := Color(0.6, 0.6, 0.6, 0.25)
@export var marcador_visible_hasta := 650.0
@export var letrero_altura := 4.5
@export var letrero_tamano := 96
@export var letrero_escala := 0.025
@export var letrero_visible_hasta := 90.0

@export_group("Objetivo en el mundo")
@export var objetivo_color := Color(1.0, 0.85, 0.1, 0.35)
@export var objetivo_alto := 2.5                 ## cilindro tipo "checkpoint"
@export var objetivo_alto_zona := 0.35           ## … en zonas donde hay que quedarse (esperar_en_lugar)
@export var objetivo_faro_alto := 60.0           ## columna delgada que se ve de lejos
@export var objetivo_faro_radio := 0.35
@export var objetivo_visible_hasta := 900.0
@export var flecha_color := Color(1.0, 0.85, 0.1, 0.9)
@export var flecha_altura_pie := 2.6             ## m sobre el jugador a pie
@export var flecha_altura_carro := 3.4
@export var flecha_largo := 1.4
@export var flecha_ancho := 0.55
@export var flecha_inclinacion := 35.0           ## grados que sube la punta (se lee mejor desde la cámara)

@export_group("Reliquias (recoger)")
@export var objeto_color := Color(1.0, 0.5, 0.08, 1.0)
@export var objeto_tamano := 1.0
@export var objeto_brillo := 0.35               ## emisión (más alto se ve blancuzco)
@export var objeto_altura := 1.3
@export var objeto_giro := 1.6                   ## rad/s
@export var objeto_letrero_hasta := 60.0
@export var objeto_letrero_tamano := 160

@export_group("Criticos")
## Rivales con nombre parodia y sus frases aprobadas ({rival}, criticos_rivales).
@export var rivales: RivalesParodia
@export var critico_color := Color(0.55, 0.15, 0.6, 1.0)
@export var critico_alto := 1.75
@export var critico_radio := 0.32
@export var critico_letrero_tamano := 150
## Cómo se les dice en el letrero (decisión del autor: nunca «critico»).
@export var critico_nombres := PackedStringArray(["CRÍTICO", "MOLESTO", "CRÍTICO MAYOR"])
## Genéricas (sin referencias a nadie); cada modo puede traer las suyas
## (ContenidoModo.critico_frases).
@export var critico_frases := PackedStringArray(["¡Puro humo!", "¿Y tu título de qué?", "¡Ponte a trabajar!",
	"Eso lo sacaste de un video"])
@export var critico_segundos_huir := 1.5           ## después de rebatirlo se va corriendo y desaparece
@export var critico_velocidad_huir := 6.0

@export_group("Diálogo")
@export var letras_por_segundo := 45.0
## (los de cada modo se suman con ConfigModo.colores_hablantes)
@export var colores_hablantes := {}
@export var color_hablante := Color(0.55, 0.85, 1.0)  ## para los que no están en la lista
@export var dialogo_ancho := 0.62                ## fracción del ancho de la pantalla
@export var dialogo_margen_abajo := 0.05         ## fracción del alto
@export var dialogo_margen_abajo_carro := 0.28   ## en carro: arriba de los subtítulos de la radio (radio.gd: 16 % del alto + 2 líneas)

@export_group("Textos en pantalla")
@export var tamano_letra := 0.03                 ## fracción del alto de la pantalla
@export var tamano_dialogo := 0.032
@export var tamano_titulo := 0.06                ## nombre de la misión al empezar
@export var tamano_resultado := 0.085            ## "MISIÓN CUMPLIDA"
@export var segundos_titulo := 3.0
@export var segundos_resultado := 5.0
@export var segundos_aviso := 2.5                ## avisos chicos ("¡Te interrumpieron!")
@export var color_texto := Color(0.95, 0.95, 0.9)
@export var color_titulo_panel := Color(1.0, 0.85, 0.2)
@export var color_cumplida := Color(1.0, 0.78, 0.15)
@export var color_fallida := Color(0.95, 0.25, 0.2)
@export var margen := 0.02
