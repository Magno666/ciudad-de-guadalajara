class_name ConfigTransporte
extends Resource
## Parámetros del transporte FÍSICO (vías, viaducto, estaciones, Macrobús,
## trenes y camiones circulando) y de los parques con identidad
## (scripts/transporte/transporte_visible.gd, docs/transporte.md).
## El recurso del proyecto es recursos/transporte/config_transporte.tres.
## Distancias en m, tiempos en s, velocidades en m/s.

@export_group("Datos")
## Lo genera mapa/transporte/extraer_transporte.py desde OSM.
@export_file("*.json") var datos := "res://mapa/transporte/transporte.json"
@export_file("*.json") var datos_ferrocarril := "res://mapa/transporte/ferrocarril.json"
@export var con_tren := true
@export var con_macro := true
@export var con_parques := true
@export var con_estadios := true
@export var con_ferrocarril := true   ## vías de carga (troncales, patio, espuelas, cruces a nivel, carros)
@export var radio_ferrocarril := 8500.0
@export var con_tren_carga := true   ## tren de carga circulando por la troncal (TrenCarga)
@export var tren_carga: ConfigTrenCarga
@export var con_plazas := true       ## plazas comerciales (estacionamiento, accesos, tótem; nombre genérico)
@export var con_paradas := true      ## paradas de camión urbano (techito genérico, sin marcas)
## Presupuesto por cuadro de juego para armar piezas (en el hilo principal:
## lee el relieve). Una pieza (tramo de vía, estación, parque) no se parte.
@export_range(0.5, 20.0) var ms_por_frame: float = 3.0

@export_group("Vía")
@export var entre_vias: float = 4.0            ## distancia entre los ejes de las dos vías
@export var trocha: float = 1.435
@export var alto_riel: float = 0.16
@export var ancho_riel: float = 0.08
@export var ancho_balasto: float = 3.0         ## losa/balasto por vía
@export var paso_durmiente: float = 0.75
@export var con_durmientes := true
@export var sobre_calle: float = 0.16          ## la vía a nivel va un poco arriba de la calle
@export var paso_muestreo: float = 4.0         ## m entre cortes de la malla a lo largo de la vía

@export_group("A nivel (camellón)")
@export var alto_barda: float = 1.1
@export var separacion_barda: float = 4.4      ## del eje a cada barda
@export var hueco_cruce_extra: float = 3.0     ## m de más a cada lado de una calle que cruza
@export var angulo_min_cruce: float = 25.0     ## grados: calles más paralelas que esto no cortan la barda
@export var paso_catenaria: float = 45.0
@export var alto_catenaria: float = 6.2        ## sobre el riel

@export_group("Viaducto (L3/L4)")
@export var ancho_tablero: float = 9.6
@export var ancho_fondo_trabe: float = 5.0
@export var peralte_trabe: float = 2.0         ## alto de la trabe cajón
@export var alto_pretil: float = 1.0
@export var paso_columnas: float = 36.0
@export var ancho_columna: float = 1.8
@export var largo_cabezal: float = 7.0         ## la "T" arriba de la columna
@export var alto_cabezal: float = 1.4
@export var alto_min_columnas: float = 3.5     ## por debajo de esto la rampa es terraplén (muros)
@export var lejos_desde: float = 0.0           ## el viaducto lejano se ve siempre (va adentro del detalle)
@export var lejos_hasta: float = 6000.0
@export var lejos_paso: float = 24.0
@export var lejos_paso_columnas: float = 72.0

@export_group("Estaciones del tren")
@export var largo_anden: float = 72.0
@export var ancho_anden: float = 3.2
@export var alto_anden: float = 0.9            ## sobre el riel
@export var alto_techo: float = 3.6            ## sobre el andén
@export var ancho_tablero_estacion: float = 18.0
@export var pixel_letrero: float = 0.02
@export var distancia_letrero: float = 220.0
@export var bocas_reales_solo := false          ## true: sin bocas "supuestas" (estaciones sin subway_entrance en OSM)
@export var paso_ventilas: float = 260.0

@export_group("Macrobús")
@export var ancho_carril: float = 3.4
@export var alto_separador: float = 0.22
@export var largo_anden_macro: float = 42.0
@export var ancho_anden_macro: float = 3.2
@export var alto_anden_macro: float = 0.95
@export var alto_techo_macro: float = 3.2
## Camellón entre los dos sentidos cuando OSM los trae sobre la misma línea (Periférico).
@export var camellon_macro: float = 3.4
@export var ancho_max_anden_macro: float = 6.0

@export_group("Trenes y camiones circulando")
@export var con_vehiculos := true
@export var radio_vehiculos: float = 650.0      ## se dibujan los que estén a menos de esto
@export var max_trenes: int = 6
@export var max_camiones: int = 6
@export var carros_por_tren: int = 2
@export var largo_carro_tren: float = 17.0     ## el modelo (escena_carro_tren) mide esto
@export var escena_carro_tren: PackedScene
@export var velocidad_tren: float = 15.0
@export var aceleracion_tren: float = 1.0
@export var parada_tren: float = 22.0
@export var intervalo_tren: float = 300.0       ## s entre trenes del mismo sentido
@export var velocidad_camion: float = 12.0
@export var aceleracion_camion: float = 1.2
@export var parada_camion: float = 14.0
@export var intervalo_camion: float = 150.0
@export var largo_camion: float = 18.0
@export var dano_atropello: float = 60.0
@export var empuje_atropello: float = 9.0
@export var velocidad_min_dano: float = 3.0

@export_group("Parques")
@export var paso_arboles_bosque: float = 8.0    ## bosques (natural=wood / landuse=forest)
@export var paso_arboles_parque: float = 13.0
@export var max_arboles_cuadro: int = 900
@export var ancho_andador: float = 2.6
@export var paso_bancas: float = 28.0
@export var paso_faroles: float = 34.0
@export var celda_agua: float = 4.0
@export var tinte_bosque := Color(0.85, 0.98, 0.82)
@export var distancia_detalle_parque: float = 300.0
@export var letrero_segundos: float = 3.5

@export_group("Paradas de camión urbano")
@export var largo_parada: float = 4.2
@export var fondo_parada: float = 1.6
@export var alto_parada: float = 2.5
@export var distancia_parada_calle: float = 28.0   ## si la calle más cercana está más lejos, no se pone
@export var color_parada := Color(0.16, 0.34, 0.55)   ## azul genérico (sin logos)

@export_group("Celular (PerfilCelular.activo())")
@export var cel_max_trenes: int = 3
@export var cel_max_camiones: int = 3
@export var cel_radio_vehiculos: float = 420.0
@export var cel_factor_paso_arboles: float = 1.6   ## árboles más espaciados
@export var cel_durmientes := false
@export var cel_ms_por_frame: float = 2.0

@export_group("Colores (arte provisional; ver docs/transporte.md)")
@export var color_concreto := Color(0.70, 0.69, 0.66)
@export var color_concreto_oscuro := Color(0.55, 0.54, 0.52)
@export var color_riel := Color(0.42, 0.40, 0.38)
@export var color_durmiente := Color(0.50, 0.48, 0.45)
@export var color_balasto := Color(0.36, 0.34, 0.32)
@export var color_metal := Color(0.30, 0.32, 0.35)
@export var color_barda := Color(0.80, 0.80, 0.78)
@export var color_techo := Color(0.86, 0.87, 0.88)
@export var color_vidrio := Color(0.55, 0.68, 0.74)
@export var color_hueco := Color(0.04, 0.04, 0.05)
@export var color_carril_macro := Color(0.55, 0.22, 0.20)
@export var color_macro := Color(0.18, 0.62, 0.60)   ## franja genérica del Macrobús (sin logos)
@export var color_andador := Color(0.74, 0.66, 0.54)
@export var color_agua := Color(0.20, 0.38, 0.45)
@export var color_banca := Color(0.45, 0.30, 0.18)
