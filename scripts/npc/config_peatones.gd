extends Resource
class_name ConfigPeatones

@export var cantidad: int = 30
@export var velocidad: float = 1.3
@export var radio_aparicion: float = 35.0
@export var distancia_jugador: float = 1.2
@export var union_esquinas: float = 3.0
@export var intervalo_reposicion: float = 1.0
## Modelo de TODOS los peatones: script con construir_piezas() (cuerpo por
## piezas articuladas; una MultiMesh por pieza).
@export var modelo_script: Script = preload("res://scripts/npc/modelo_vecino.gd")
## Resolución de la malla (fracción de lados de perfiles y esferas; 1 = la del
## NPC de la Catedral, 5,732 triángulos). Medido en docs/peatones.md.
@export_range(0.3, 1.0) var resolucion_modelo: float = 0.6
## Animación de caminar/correr/parado (compartida con el jugador).
@export var andar: ConfigAndar = preload("res://recursos/config_andar.tres")
@export var variacion_ritmo: float = 0.08      ## ± fracción de velocidad por persona (que no vayan sincronizados)
## Más lejos que esto (m) del jugador, la pose se recalcula cada 2 cuadros.
@export var distancia_lod: float = 15.0
@export var alto_tumbado: float = 0.14         ## m que se alza el cuerpo tumbado (grosor de la espalda)

## Los más cercanos se ven como el jugador (MakeHuman con esqueleto; ver
## scripts/npc/peatones_realistas.gd). null = todos de piezas.
@export var realistas: ConfigPeatonesRealistas = preload("res://recursos/peatones/config_realistas.tres")
## Que no se traspasen entre sí, con el jugador, carros parados y mobiliario
## (scripts/npc/separacion_peatones.gd). null = sin separación.
@export var separacion: ConfigSeparacionPeatones = preload("res://recursos/peatones/config_separacion.tres")

@export_group("Tipos (reparto y ropa)")
## Tipos de peatón y su peso en el reparto (TipoPeaton, en recursos/peatones/tipos/).
## Todos comparten las 9 MultiMesh del cuerpo + 2 de accesorios. Vacío = todos
## con el uniforme original.
@export var tipos: Array[TipoPeaton] = []
## Filas de paleta por tipo (combinaciones de colores distintas).
@export var variantes_por_tipo: int = 12
## Tonos de piel y pelo para los tipos que no traen los suyos.
@export var tonos_piel := PackedColorArray([Color("f0c8a4"), Color("dfab85"), Color("cf9a74"),
	Color("bd8866"), Color("a8734f"), Color("94603f"), Color("7a4c31")])
@export var tonos_pelo := PackedColorArray([Color("16120f"), Color("221a14"), Color("2e231b"),
	Color("3b2a1e"), Color("4b3423"), Color("5f4129")])

@export_group("Carros (esquivar y caer)")
## Un carro que viene hacia el peatón y llegaría en menos de esto (s) → se aparta.
@export var tiempo_reaccion: float = 1.4
@export var margen_esquivar: float = 0.9          ## m a los lados del carro que cuentan como "en su camino"
@export var velocidad_esquivar: float = 3.2       ## m/s al hacerse a un lado
@export var velocidad_carro_min: float = 1.0      ## m/s: carros más lentos no asustan (solo empujan)
@export var altura_rayo: float = 1.0             ## m sobre el piso a la que se buscan paredes
@export var radio_cuerpo: float = 0.3             ## m del peatón (para tocar la caja del carro)
## Un tramo de banqueta que pasa más de esto (m) adentro de un edificio no se usa
## (huellas encimadas en la banqueta; ver scripts/npc/banquetas_dentro.gd).
@export var margen_dentro_edificio: float = 0.3
@export var velocidad_atropello: float = 3.0      ## m/s: a más de esto, el carro lo tumba; a menos, lo empuja
@export var segundos_caer: float = 0.35
@export var segundos_tirado: float = 2.5
@export var segundos_levantarse: float = 0.8
@export var probabilidad_irse: float = 0.35       ## tras caer, a veces se levanta y desaparece (en vez de seguir)
@export var empuje_caida: float = 0.45            ## fracción de la velocidad del carro con que se desliza al caer
@export var distancia_carros: float = 45.0        ## solo se revisan carros a menos de esto del jugador + radio_aparicion
