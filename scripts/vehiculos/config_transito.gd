class_name ConfigTransito
extends Resource
## Parámetros del tránsito con IA (scripts/vehiculos/transito.gd).
## Distancias en metros, velocidades en km/h, tiempos en segundos.

@export_group("Cuántos y dónde")
@export var cantidad: int = 16                    ## carros de tránsito activos a la vez (pool)
@export var modelos: Array[PackedScene] = []      ## se reparten al azar; vacío = provisional
@export var radio_aparicion_min: float = 60.0     ## no aparecen más cerca que esto del jugador
@export var radio_aparicion_max: float = 170.0    ## ni más lejos que esto
@export var radio_aparicion_inicio: float = 25.0  ## al arrancar el juego sí pueden aparecer más cerca (fuera de la vista)
@export var distancia_oculta: float = 140.0       ## dentro de la vista de la cámara solo aparecen más lejos que esto
@export var radio_desaparicion: float = 210.0     ## más lejos que esto (y fuera de la vista) se reciclan
@export var separacion_aparicion: float = 14.0    ## m libres alrededor del lugar donde aparece
@export var intervalo_aparicion: float = 0.4      ## cada cuánto intenta poner un carro que falte
@export var aparecen_por_vez: int = 2            ## carros que pone por intento (instanciar cuesta: se reparte)

@export_group("Física solo cerca")
## Más cerca que esto del jugador el carro es VehicleBody3D completo (choca,
## se maneja con acelerador/volante); más lejos va "en riel" sobre la ruta,
## sin física (process apagado, fuera del espacio físico).
@export var radio_fisica: float = 90.0
@export var cada_cuadros_fisica: int = 2          ## obstáculos/velocidad se recalculan cada N cuadros de física (cerca)
@export var cada_cuadros_riel: int = 4            ## … y en riel (lejos)
@export var histeresis_fisica: float = 15.0       ## para no cambiar de modo a cada rato en la frontera
@export var altura_riel: float = 0.07             ## y del carro en riel (lo que queda un carro con física en reposo)

@export_group("Calles")
## Tipos de highway por los que circulan (los demás —pedestrian, service…— no).
@export var tipos_permitidos: PackedStringArray = PackedStringArray(["motorway", "trunk", "primary", "secondary",
	"tertiary", "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link",
	"residential", "unclassified", "living_street"])
## Velocidad de crucero por tipo (km/h); los que no estén usan velocidad_default.
@export var velocidad_por_tipo: Dictionary = {"motorway": 80.0, "trunk": 70.0, "primary": 55.0,
	"secondary": 50.0, "tertiary": 45.0, "residential": 35.0, "unclassified": 35.0, "living_street": 20.0}
@export var velocidad_default: float = 35.0
@export var ancho_minimo: float = 5.0             ## calles más angostas (callejones) no se usan: no caben dos carros
@export var variacion_velocidad: float = 0.12     ## ± fracción por carro (unos van más rápido que otros)
@export var carril_fraccion: float = 0.25         ## centro del carril derecho = ancho × esto desde el eje
@export var carril_min: float = 1.3
@export var carril_max: float = 5.5
@export var margen_cruce: float = 2.5             ## m después de la orilla de la calle cruzada para empezar la vuelta
@export var recorte_curva: float = 3.0            ## m de redondeo en dobleces de la misma calle (nodos de 2)
@export var velocidad_vuelta: float = 16.0        ## km/h en una vuelta de 90°
@export var horizonte_ruta: float = 70.0          ## m de ruta planeada por delante

@export_group("Manejo (IA sobre los mandos del carro)")
@export var mirada_base: float = 4.5              ## m de "pure pursuit" parado
@export var mirada_por_velocidad: float = 0.55    ## + m por cada m/s
@export var ganancia_acelerador: float = 0.35     ## acelerador por (m/s) de diferencia
@export var desaceleracion: float = 4.0           ## m/s² con que planea frenar (curvas, obstáculos)
@export var aceleracion_riel: float = 2.5         ## m/s² del carro en riel
@export var desvio_max: float = 7.0               ## m fuera de su carril → vuelve a planear desde donde quedó

@export_group("Distancias de frenado")
@export var deteccion: float = 30.0               ## m hacia adelante en que mira obstáculos
@export var hueco_min: float = 2.5                ## m que deja con el de adelante (defensa a defensa)
@export var margen_lateral: float = 0.35          ## m extra a los lados al ver si algo le estorba
@export var radio_peaton: float = 0.35
@export var hueco_peaton: float = 3.0             ## m que deja frente a un peatón o el jugador a pie
@export var rebase_max: float = 2.0               ## m que se hace a la izquierda para librar un carro estacionado
@export var rebase_der_max: float = 0.4           ## m que se puede hacer a la derecha (hacia la banqueta)
@export var rapidez_rebase: float = 1.2           ## m/s de movimiento lateral al rebasar

@export_group("Atorones y choques")
@export var segundos_golpe: float = 3.0           ## parado tras un choque con el jugador
@export var velocidad_golpe: float = 1.5          ## m/s de diferencia para contar como choque
@export var segundos_atorado: float = 8.0         ## parado tanto tiempo (sin ser semáforo) → se impacienta / recicla
@export var segundos_impaciente: float = 2.5      ## ignora a otros carros de tránsito este tiempo
@export var segundos_reversa: float = 1.5         ## empujando contra algo (pared, guarnición): se echa en reversa esto
@export var radio_abandonados: float = 260.0      ## carros robados y dejados más lejos que esto se borran
