class_name ConfigCombate
extends Resource
## Parámetros del módulo de combate (scripts/combate/combate.gd).
## recursos/combate/config_combate.tres.

@export_group("Cuándo está activo")
## Bandera del autoload Modo (Modo.tiene(bandera)) que prende TODO el combate,
## armas incluidas (modos "Guerra de pandillas" y "Zombies").
@export var bandera_modo := "combate"
## Sin esa bandera (o sin autoload Modo): ¿puños, vida y muerte en el mundo?
@export var punos_en_mundo := true
## Sin esa bandera: ¿armas (bate, pistola) en el mundo? Apagado en el mundo
## Protagonista de hoy.
@export var armas_en_mundo := false

@export_group("Armas")
@export var armas: Array[ConfigArma] = []
## Munición de reserva al prender las armas (id -> balas), además del cargador.
@export var municion_inicial := {"pistola": 36}

@export_group("Jugador")
@export var vida_jugador: float = 100.0
## Mientras golpea, camina a esta fracción de su velocidad.
@export var velocidad_golpeando: float = 0.25
@export var velocidad_apuntando: float = 0.55
@export var segundos_guardia: float = 2.5    ## tras un golpe, se queda en guardia
@export var empuje_recibido: float = 3.0     ## m/s cuando le pegan

@export_group("Cámara al apuntar")
@export var distancia_apuntar: float = 1.9
@export var hombro_apuntar: float = 0.75
@export var fov_apuntar: float = 52.0
@export var rapidez_camara: float = 12.0
@export var recuperar_retroceso: float = 0.35   ## rad/s que la cámara baja sola tras disparar

@export_group("Peatones")
@export var vida_peaton: float = 30.0
@export var radio_susto: float = 14.0        ## m alrededor del golpe en que huyen
@export var segundos_susto: float = 6.0
@export var velocidad_huir: float = 4.2
## Fracción de golpeados que en vez de huir se ponen al tiro.
@export_range(0, 1) var probabilidad_responder: float = 0.25
@export var dano_peaton: float = 7.0         ## por golpe de un peatón peleonero
@export var cadencia_peaton: float = 1.1     ## s entre golpes
@export var alcance_peaton: float = 1.1
@export var velocidad_peleonero: float = 3.6
@export var segundos_pelea: float = 14.0     ## luego se cansa y se va
@export var max_peleoneros: int = 3
@export var segundos_noqueado: float = 6.0   ## tirado de más si se le acabó la vida

@export_group("Carros")
@export var vida_carro: float = 160.0
@export_range(0, 1) var humo_desde: float = 0.5   ## fracción de vida desde la que echa humo
@export var particulas_humo: int = 14

@export_group("Muerte y reaparición")
## Genérico y serio (Historias Tapatías); los modos lo cambian con
## ContenidoModo.combate (Fama: TE FUNARON y sus frases).
@export var texto_muerte := "HAS MUERTO"
@export var color_muerte := Color(1, 1, 1)
## Letrero dibujado (p. ej. recursos/ui/te_funaron.png); null = el texto.
@export var imagen_muerte: Texture2D
## Cuando te agarra la patrulla (Busqueda.atrapado): letrero PROPIO (no el de
## muerte), mismo estilo, más corto. Vale para todos los modos.
@export var texto_arresto := "ARRESTADO"
@export var color_arresto := Color(1, 1, 1)
## Letrero dibujado del arresto; null = solo el texto.
@export var imagen_arresto: Texture2D
@export var frase_arresto := "Multa: $%d"
@export var segundos_arresto: float = 2.5
## Frase bajo el letrero (al azar); vacío = sin frase.
@export var frases_muerte: PackedStringArray = PackedStringArray()
@export var camara_lenta: float = 0.35         ## Engine.time_scale mientras cae
@export var segundos_pantalla: float = 3.6     ## s (reales) con el letrero
@export var segundos_negro: float = 0.7
## Dinero que se pierde: fijo + fracción de lo que trae (nunca queda negativo).
@export var perdida_fija: int = 100
@export_range(0, 1) var perdida_fraccion: float = 0.1
@export var vida_al_reaparecer: float = 1.0    ## fracción
## Hospitales (genéricos; cada modo puede ponerles nombre): nombre y posición REAL (m, origen = Catedral; x
## = este, z = sur; ver docs/interfaz_mapa.md). Se reaparece en la banqueta
## más cercana al más cercano. Si hay un nodo en el grupo "guarida" (economía),
## se reaparece ahí.
@export var hospitales_nombres: PackedStringArray = PackedStringArray([
	"Hospital", "Hospital"])
@export var hospitales_pos: PackedVector3Array = PackedVector3Array([
	Vector3(2156, 0, 691), Vector3(-1781, 0, 260)])
@export var radio_banqueta: float = 120.0

@export_group("Controles")
@export var tecla_atacar: Key = KEY_NONE      ## además del clic izquierdo
@export var boton_atacar: JoyButton = JOY_BUTTON_X
@export var tecla_recargar: Key = KEY_R
@export var boton_siguiente_arma: JoyButton = JOY_BUTTON_RIGHT_SHOULDER
@export var usar_rueda := true                ## rueda del mouse cambia de arma (a pie)

## En el cel (controles táctiles) un botón de contexto cambia de arma (si traes más de una).
@export var boton_tactil_arma := "Arma"

@export_group("Interfaz")
@export var color_vida := Color(0.86, 0.2, 0.18)
@export var color_vida_fondo := Color(0.1, 0.1, 0.1, 0.65)
@export var ancho_barra: float = 0.2          ## fracción del alto de la pantalla
## Ícono junto a la barra de vida (recursos/ui/iconos/hospital.png); null = sin ícono.
@export var icono_vida: Texture2D
