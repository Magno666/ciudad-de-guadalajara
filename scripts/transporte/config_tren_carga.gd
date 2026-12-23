class_name ConfigTrenCarga
extends Resource
## Parámetros del TREN DE CARGA que circula por las vías de OSM
## (scripts/transporte/tren_carga.gd, docs/transporte.md § Tren de carga).
## El recurso del proyecto es recursos/transporte/tren_carga.tres.
## Empresa y colores INVENTADOS (la real es privada: nada de su nombre, logos
## ni colores). Distancias en m, tiempos en s, velocidades en m/s.

@export_group("Datos")
## Lo genera mapa/transporte/extraer_tren_carga.py desde ferrocarril.json.
@export_file("*.json") var datos := "res://mapa/transporte/tren_carga.json"
## Se recorta a `radio_ferrocarril` del transporte menos esto (ahí acaban las vías dibujadas).
@export var margen_radio: float = 150.0

@export_group("Empresa (inventada)")
@export var nombre_empresa := "Ferrocarril Tapatío de Carga"
@export var siglas := "FTC"
@export var numero_base: int = 4400          ## número económico de las locomotoras (base + n)

@export_group("Horario")
@export var velocidad: float = 9.0           ## ~32 km/h: carga dentro de la ciudad
## El tren va de una punta a la otra (entra y sale entero por la orilla de las
## vías dibujadas), espera esto fuera de la vista y regresa. Uno por recorrido:
## la vía es sencilla y no se cruzan de frente.
@export var espera_punta: float = 240.0
## Fracción del ciclo al arrancar el juego (0.25 = a medio camino de ida).
@export_range(0.0, 1.0) var fase: float = 0.25

@export_group("Composición")
@export var locomotoras: int = 2
@export var min_carros: int = 12
@export var max_carros: int = 22
@export var largo_locomotora: float = 21.0
@export var largo_carro: float = 17.5        ## igual que los del patio (ferrocarril.gd)
@export var hueco: float = 1.2               ## entre carros (enganches)
@export var alto_riel: float = 0.49          ## del terreno a la cara del riel (terraplén + riel de ferrocarril.gd)

@export_group("Visibilidad y física")
@export var radio_visible: float = 1300.0    ## se dibuja si algún carro está a menos de esto
@export var radio_colision: float = 260.0    ## carros con cuerpo (AnimatableBody3D, capa 1)
@export var radio_letrero: float = 90.0      ## número de la locomotora (Label3D)
@export var sombras := true
@export var dano_atropello: float = 90.0
@export var empuje_atropello: float = 10.0
@export var velocidad_min_dano: float = 2.0

@export_group("Cruces a nivel (tránsito)")
## La pluma «baja» (los carros del tránsito se paran antes de la vía) cuando la
## punta del tren está a menos de esto del cruce, hasta que la cola lo libra
## por `despeje_cruce`.
@export var aviso_cruce: float = 220.0
@export var despeje_cruce: float = 25.0
@export var media_ancho_pluma: float = 4.0   ## a lo ancho de la vía (lo que el carro ve de fondo)
@export var medio_largo_pluma: float = 16.0  ## a lo largo de la vía (cubre la calle)

@export_group("Celular (PerfilCelular.activo())")
@export var cel_radio_visible: float = 700.0
@export var cel_max_carros: int = 12
@export var cel_sombras := false

@export_group("Colores (inventados, sin marcas)")
@export var color_locomotora := Color(0.13, 0.32, 0.25)   ## verde botella
@export var color_franja := Color(0.86, 0.80, 0.62)       ## crema
@export var color_techo := Color(0.30, 0.31, 0.32)
@export var color_chasis := Color(0.12, 0.12, 0.12)
@export var colores_furgon := PackedColorArray([Color(0.45, 0.2, 0.12), Color(0.55, 0.32, 0.16), Color(0.62, 0.5, 0.25), Color(0.35, 0.38, 0.42), Color(0.3, 0.22, 0.16), Color(0.2, 0.3, 0.4)])
@export var colores_gondola := PackedColorArray([Color(0.18, 0.18, 0.19), Color(0.4, 0.22, 0.14), Color(0.3, 0.32, 0.3)])
@export var colores_tolva := PackedColorArray([Color(0.72, 0.72, 0.7), Color(0.6, 0.62, 0.64), Color(0.66, 0.6, 0.48), Color(0.78, 0.76, 0.7)])
@export var colores_tanque := PackedColorArray([Color(0.1, 0.1, 0.11), Color(0.75, 0.75, 0.74), Color(0.3, 0.3, 0.32)])
