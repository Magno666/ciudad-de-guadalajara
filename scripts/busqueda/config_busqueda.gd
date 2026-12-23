class_name ConfigBusqueda
extends Resource
## Parámetros del nivel de búsqueda (estrellas) y la persecución de patrullas
## (scripts/busqueda/busqueda.gd). Distancias en m, velocidades en km/h,
## tiempos en s, "calor" en puntos.

@export_group("Calor y estrellas")
## Calor necesario para cada estrella (1ª, 2ª…). Cuántas entradas = estrellas máximas.
@export var umbrales: PackedFloat32Array = PackedFloat32Array([1.0, 4.0, 8.0, 13.0, 19.0])
@export var calor_max: float = 24.0               ## no se acumula más que esto
@export var calor_atropello: float = 1.2          ## por cada peatón tumbado con el carro del jugador
@export var calor_choque_transito: float = 0.6    ## por choque fuerte contra un carro del tránsito
@export var calor_choque_patrulla: float = 2.5    ## por chocar una patrulla
@export var calor_empuje_patrulla: float = 1.5    ## por segundo empujando una patrulla
@export var calor_robar_patrulla: float = 5.0     ## por subirse a una patrulla
@export var velocidad_choque_transito: float = 25.0  ## km/h de acercamiento del jugador para que cuente
@export var velocidad_choque_patrulla: float = 10.0  ## km/h de acercamiento del jugador contra una patrulla
@export var acelerador_empuje: float = 0.3        ## acelerador mínimo del jugador para "empujar"
@export var calor_baja_seg: float = 0.25          ## calor que se pierde por segundo bajo la 1ª estrella

@export_group("Escapar")
@export var segundos_escape: float = 10.0         ## sin que ninguna patrulla te vea → empiezan a bajar
@export var segundos_por_estrella: float = 5.0    ## luego, una estrella menos cada tanto
@export var parpadeo_hz: float = 3.0              ## parpadeo de las estrellas mientras bajan
@export var radio_vision: float = 110.0           ## más lejos de esto una patrulla no te ve
@export var cada_cuadros_vista: int = 6           ## cada patrulla lanza su rayo de vista cada N cuadros

@export_group("Patrullas")
@export var modelo: PackedScene                   ## escenas/vehiculos/modelos/patrulla.tscn
@export var config_carro: ConfigCarro             ## recursos/vehiculos/config_patrulla.tres
@export var patrullas_por_estrella: PackedInt32Array = PackedInt32Array([1, 2, 3, 4, 5])
@export var max_patrullas: int = 5                ## tope (rendimiento)
@export var radio_aparicion_min: float = 80.0
@export var radio_aparicion_max: float = 150.0
@export var intervalo_aparicion: float = 0.8      ## cada cuánto intenta poner una patrulla que falte
@export var intentos_aparicion: int = 24          ## tramos de calle que prueba por intento
@export var separacion_aparicion: float = 10.0    ## m libres alrededor de donde aparece
@export var altura_aparicion: float = 0.35        ## y sobre la calle al aparecer (cae en su suspensión)
@export var radio_reciclar: float = 230.0         ## más lejos (y fuera de la vista) → aparece de nuevo más cerca
@export var segundos_retirada: float = 20.0       ## tras escaparte / agarrarte se van (se borran fuera de la vista o al pasar esto)

@export_group("Red de calles")
## Tipos de calle por los que persiguen (más que el tránsito: el jugador se mete a andadores).
@export var tipos_calles: PackedStringArray = PackedStringArray(["motorway", "trunk", "primary", "secondary",
	"tertiary", "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link",
	"residential", "unclassified", "living_street", "service", "pedestrian"])
## Donde pueden aparecer (calles de carros).
@export var tipos_aparicion: PackedStringArray = PackedStringArray(["primary", "secondary", "tertiary",
	"residential", "unclassified", "trunk", "primary_link", "secondary_link", "tertiary_link"])
@export var radio_red_cuadros: int = 1            ## cuadros de la red alrededor del jugador (1 = 3×3)
@export var cuadros_red_por_vez: int = 1          ## cuadros de la red que se leen por cuadro de física (reparte el costo)

@export_group("Persecución")
@export var velocidad_max: float = 115.0          ## km/h persiguiendo
@export var velocidad_vuelta: float = 32.0        ## km/h en una esquina de 90°
@export var desaceleracion: float = 8.0           ## m/s² con que planean frenar
@export var ganancia_acelerador: float = 0.5      ## acelerador por m/s de diferencia
@export var distancia_directo: float = 45.0       ## con línea de vista y más cerca que esto van directo (no por calles)
@export var distancia_embestir: float = 14.0      ## más cerca que esto van derecho a ti
@export var anticipacion_seg: float = 1.0         ## apuntan a donde vas a estar (te cierran el paso)
@export var replanear_seg: float = 1.2            ## cada cuánto recalculan la ruta por calles
@export var radio_punto: float = 8.0              ## m: pasan al siguiente tramo un poco antes del cruce (× 0.25)
@export var mirada_min: float = 6.0               ## m: punto que siguen sobre la ruta ("pure pursuit")…
@export var mirada_por_velocidad: float = 0.45    ## … más esto × su velocidad (m/s)
@export var distancia_parar: float = 5.0          ## a pie: se paran a esto de ti (no te atropellan)
@export var esquive_min: float = 6.0              ## m: ve carros enfrente a esto…
@export var esquive_seg: float = 0.9              ## … más esto × su velocidad (m/s)
@export var esquive_margen: float = 0.7           ## m libres al pasar junto a otro carro
@export var velocidad_esquive: float = 40.0       ## km/h máx. mientras rebasa
@export var cada_cuadros_esquive: int = 4         ## cada cuántos cuadros revisa lo de enfrente
@export var velocidad_giro_cerrado: float = 18.0  ## km/h si lo que sigue está a más de 70° (radio de giro chico)
@export var angulo_reversa: float = 115.0         ## grados: si lo que sigue queda tan atrás…
@export var distancia_reversa: float = 25.0       ## … y más cerca que esto, da la vuelta en tres tiempos
@export var segundos_atorado: float = 1.2         ## empujando sin avanzar → reversa
@export var segundos_reversa: float = 1.3
@export var segundos_sin_avance: float = 12.0     ## sin acercarse a ti esto (y fuera de la vista) → reaparece en otro lado
@export var avance_min: float = 6.0               ## m que cuentan como "se acercó"

@export_group("Te agarran")
@export var distancia_atrapar: float = 4.0        ## m de la patrulla a ti
@export var segundos_atrapar: float = 3.0         ## a pie o parado junto a una patrulla
@export var velocidad_parado: float = 6.0         ## km/h: en carro más lento que esto cuenta como parado
@export var multa_base: int = 200
@export var multa_por_estrella: int = 150
@export var radio_banqueta: float = 120.0         ## busca la banqueta más cercana hasta aquí

@export_group("Policías a pie")
## Con estrellas, los patrulleros se bajan cerca de ti: con menos de
## `estrellas_disparan` te persiguen y te someten a golpes (con poca vida te
## arrestan); desde ahí disparan (pistola hitscan, más dispersión de lejos).
@export var policias_a_pie := true
## Interruptor: ¿la policía dispara en modos sin "combate" (Mundo Protagonista)?
## Las armas del jugador NO dependen de esto (ConfigCombate / Modo).
@export var policia_dispara_en_mundo := true
@export var estrellas_disparan: int = 3
@export var config_policia: ConfigEnemigo          ## recursos/busqueda/policia.tres
@export var arma_policia: ConfigArma               ## la pistola (alcance, cadencia)
@export var policias_por_patrulla: int = 2
@export var max_policias: int = 10                 ## a pie a la vez (rendimiento)
@export var distancia_bajarse: float = 20.0        ## m de la patrulla a ti para bajarse…
@export var velocidad_bajarse: float = 12.0        ## … ya casi parada (km/h)
@export var distancia_regresar: float = 45.0       ## te fuiste en carro más lejos que esto: se suben
@export var dispersion_base: float = 5.0           ## grados del tiro a quemarropa…
@export var dispersion_por_m: float = 0.35         ## … más esto por metro de distancia
@export var dano_disparo_carro: float = 9.0        ## por balazo a tu carro (Caos)
@export_range(0, 1) var vida_arresto: float = 0.3  ## a golpes: con menos vida que esto te arrestan
@export var calor_golpe_policia: float = 1.5       ## pegarle a un policía
@export var calor_matar_policia: float = 4.0

@export_group("Retenes (4+ estrellas)")
@export var estrellas_retenes: int = 4
@export var retenes_max: int = 1
@export var distancia_reten_min: float = 70.0      ## adelante de ti, sobre una calle
@export var distancia_reten_max: float = 130.0
@export var intervalo_reten: float = 8.0
@export var separacion_reten: float = 0.4          ## m entre las puntas de las dos patrullas atravesadas
@export var policias_por_reten: int = 2
@export var radio_quitar_reten: float = 220.0

@export_group("Tropa (5 estrellas)")
## Camioneta táctica genérica (sin escudos ni nombres reales) con más policías.
@export var estrellas_tropa: int = 5
@export var modelo_tropa: PackedScene              ## escenas/vehiculos/modelos/pickup.tscn
@export var config_carro_tropa: ConfigCarro
@export var color_tropa: Color = Color(0.13, 0.15, 0.13)
@export var config_tropa: ConfigEnemigo            ## recursos/busqueda/tropa.tres
@export var policias_por_tropa: int = 4
@export var max_tropa: int = 2

@export_group("Sirena")
@export var sirena_hz: float = 2.5                ## cambios rojo/azul por segundo
@export var sirena_emision: float = 6.0           ## brillo de la torreta encendida
@export var luz_omni: bool = true                 ## una OmniLight por patrulla (rojo/azul); apágala en equipos lentos
@export var luz_energia: float = 2.5
@export var luz_rango: float = 9.0
@export var torreta_tamano: Vector3 = Vector3(0.37, 0.15, 0.27)
@export var torreta_altura: float = 1.56          ## y del centro de la torreta (modelo patrulla)
@export var torreta_separacion: float = 0.18      ## x de cada mitad (azul −, roja +)

@export_group("Interfaz")
@export var tamano_estrella: float = 0.045        ## fracción del alto de la pantalla
@export var color_estrella: Color = Color(1.0, 0.85, 0.25)
@export var color_vacia: Color = Color(0.15, 0.15, 0.15, 0.55)
@export var color_borde: Color = Color(0.05, 0.05, 0.05, 0.9)
@export var margen: float = 0.02                  ## fracción del alto, desde la esquina
