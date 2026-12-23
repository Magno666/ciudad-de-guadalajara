class_name ConfigCaos
extends Resource
## Parámetros del caos (scripts/caos/caos.gd): carros que se descomponen,
## arden y explotan, choques que dañan, pánico de peatones y tránsito, tanques
## de gas. recursos/caos/config_caos.tres. Distancias en m, tiempos en s.

@export_group("Cuándo está activo")
## Bandera del autoload Modo (Modo.tiene). Va en todos los modos (es el GTA base).
@export var bandera_modo := "caos"

@export_group("Vida de los carros")
## Igual que ConfigCombate.vida_carro (si Combate ya le creó Salud, se usa esa).
@export var vida_carro: float = 160.0
@export_range(0, 1) var humo_desde: float = 0.5   ## fracción de vida desde la que echa humo
@export var particulas_humo: int = 14

@export_group("Choques")
## Solo se revisan los carros con física a menos de esto del jugador.
@export var radio_choques: float = 90.0
## Cambio de velocidad horizontal (m/s) de un cuadro a otro que cuenta como
## golpe (frenar a fondo es ≈0.2 m/s por cuadro).
@export var dv_cuadro: float = 1.5
## Cambio total del choque (suma de los cuadros del golpe) a partir del cual duele.
@export var dv_dano: float = 4.5
## Daño por cada m/s de más (un muro a 90 km/h ≈ 25 m/s → ≈ 125 de 160;
## embestir a 60 km/h un carro parado ≈ 25–35).
@export var dano_por_dv: float = 6.0
## Multiplica el daño de choque a carros con meta "motor" (rivales de
## carreras, misiones): 0 = no se rompen por chocar (no echan a perder la carrera).
@export var factor_choque_motor: float = 0.0
## Si el carro brincó más de esto (m) en un cuadro respecto a su velocidad, fue
## un teletransporte (recentrado, aparecer, enderezar): no es choque.
@export var salto_maximo: float = 1.0

@export_group("Fuego")
@export var segundos_fuego_min: float = 4.0    ## de que se descompone a que explota
@export var segundos_fuego_max: float = 6.5
## Si lo descompuso otra explosión (cadena): mecha corta, que se oiga en serie.
@export var segundos_cadena_min: float = 0.5
@export var segundos_cadena_max: float = 1.4
@export var particulas_fuego: int = 22

@export_group("Explosión")
@export var max_explosiones: int = 4            ## a la vez (las demás esperan su turno)
@export var segundos_explosion: float = 0.9     ## cuánto cuenta una explosión como "activa"
@export var radio_dano: float = 9.0             ## daño en radio (cae lineal a 0)
@export var dano_carros: float = 330.0          ## a 0 m (mata un carro de 160 a ~4.6 m: encadena al de junto)
@export var dano_personas: float = 140.0        ## jugador y enemigos a 0 m
@export var radio_empuje: float = 14.0
@export var empuje_carros: float = 9.0          ## m/s de cambio de velocidad a 0 m
@export var empuje_arriba: float = 4.0          ## m/s hacia arriba a 0 m
@export var giro_carros: float = 1.6            ## rad/s de giro al azar a 0 m
@export var salto_propio: float = 5.5           ## m/s hacia arriba del carro que explota
@export var empuje_personas: float = 9.0        ## m/s (peatones tumbados, jugador)
@export var segundos_tirados: float = 2.5       ## de más en el piso tras la onda
@export var calor_explosion: float = 2.0        ## si la causó el jugador

@export_group("Efectos")
@export var bola_radio: float = 3.2
@export var bola_segundos: float = 0.55
@export var particulas_bola: int = 28           ## fuego de la explosión (CPUParticles3D, una ráfaga)
@export var particulas_humo_explosion: int = 16
@export var particulas_esquirlas: int = 12
@export var luz_energia: float = 9.0
@export var luz_rango: float = 24.0
@export var luz_segundos: float = 0.35          ## OmniLight sin sombra
## Flashes a la vez. En GL Compatibility cada luz extra que toca un objeto es
## otra pasada de dibujo (y la 1ª vez, compilar shaders): 1 basta.
@export var max_luces: int = 1
@export var sacudida: float = 0.45              ## m de vaivén de la cámara a 0 m
@export var sacudida_segundos: float = 0.8
@export var sacudida_radio: float = 70.0
@export var color_cascaron: Color = Color(0.07, 0.06, 0.055)
@export var segundos_cascaron: float = 30.0     ## el cascarón chamuscado desaparece (si nadie lo ve)
@export var db_explosion: float = 6.0

@export_group("Pánico (peatones)")
@export var radio_panico_explosion: float = 45.0
@export var radio_panico_disparo: float = 26.0
@export var segundos_panico: float = 8.0
@export var velocidad_panico: float = 5.0
@export_range(0, 1) var probabilidad_tirarse: float = 0.25   ## se tiran al piso en vez de correr
@export var segundos_tirado_panico: float = 3.0
@export_range(0, 1) var probabilidad_gritar: float = 0.35
@export var max_gritos: int = 2                 ## por evento
@export var db_grito: float = -4.0
## Testigos (peatones a menos de esto que ven al jugador disparar/explotar).
@export var radio_testigos: float = 30.0
@export var calor_por_testigo: float = 0.12
@export var calor_testigos_max: float = 1.2     ## por evento

@export_group("Tránsito")
@export var radio_frenar_explosion: float = 60.0
@export var radio_frenar_disparo: float = 35.0
@export var segundos_frenar: float = 7.0
@export var radio_abandonar: float = 28.0
@export_range(0, 1) var probabilidad_abandonar_disparo: float = 0.35
@export_range(0, 1) var probabilidad_abandonar_explosion: float = 0.6
@export var segundos_huir_conductor: float = 10.0

@export_group("Tanques de gas")
@export var tanques: int = 4                    ## cuántos pone cerca de la aparición
@export var tanques_por_pila: int = 2
@export var radio_tanques: float = 70.0
@export var vida_tanque: float = 25.0
@export var potencia_tanque: float = 0.8        ## multiplica radio/daño/empuje de la explosión
@export var segundos_mecha_tanque: float = 0.25
@export var velocidad_golpe_tanque: float = 6.0 ## m/s de un carro que lo choca para dañarlo
@export var dano_golpe_tanque: float = 4.0      ## por m/s del carro
