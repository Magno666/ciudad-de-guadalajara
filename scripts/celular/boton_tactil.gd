class_name BotonTactil
extends Resource
## Un botón de los controles táctiles (recursos/celular/config_tactil.tres).
## Lo dibuja y atiende scripts/celular/controles_tactiles.gd.

enum Tipo {
	ACCION,       ## aprieta la acción `accion` mientras se tiene el dedo encima (manda el evento, como una tecla)
	INTERACTUAR,  ## la «E»: manda la tecla del aviso que esté en pantalla (E, F…; sin aviso, `tecla`)
	MAPA,         ## agranda / achica el minimapa
	PAUSA,        ## abre el menú de opciones (pausa)
}
enum Ancla { ABAJO_DERECHA, ARRIBA_DERECHA, ARRIBA_IZQUIERDA, ABAJO_IZQUIERDA }

@export var id: String = ""
@export var texto: String = ""
@export var tipo: Tipo = Tipo.ACCION
@export var accion: String = ""
## Solo INTERACTUAR: tecla por omisión si no hay aviso en pantalla.
@export var tecla: Key = KEY_E
@export var ancla: Ancla = Ancla.ABAJO_DERECHA
## Del rincón del ancla al centro del botón, en fracciones del alto de la pantalla.
@export var posicion: Vector2 = Vector2(0.15, 0.2)
## Radio en fracciones del alto de la pantalla.
@export var radio: float = 0.08
@export var color: Color = Color(1, 1, 1, 1)
## Solo INTERACTUAR: sale únicamente si hay un aviso con tecla en pantalla
## (en carro / bici: iniciar misión, carrera, tienda, tren…).
@export var solo_con_aviso := false
