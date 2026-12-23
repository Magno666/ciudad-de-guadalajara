class_name LugarEconomia
extends Resource
## Lugar fijo de la economía (guarida, soborno, agencia fija) en coordenadas
## REALES del mapa (origen = Catedral; ver docs/interfaz_mapa.md). Lugares
## genéricos: lotes del relleno o espacios públicos, nunca domicilios reales.

@export var id: String = ""
## "guarida", "soborno" o un tipo de GiroTienda ("agencia", "taller"…).
@export var tipo: String = ""
@export var nombre: String = ""
@export var colonia: String = ""
## Punto (x, z) real en la banqueta, frente a la puerta.
@export var posicion: Vector2 = Vector2.ZERO
## Hacia dónde queda la calle desde la puerta (grados; 0 = +Z, 90 = +X).
@export var rumbo_grados: float = 0.0
@export var precio: int = 0
