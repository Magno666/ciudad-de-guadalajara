class_name ComponenteSalud
extends Node
## Componente de vida reutilizable: jugador, EnemigoNPC (pandillas/zombies
## futuros) y carros (lo crea Combate al dañarlos). Va como hijo llamado
## "Salud" del nodo al que pertenece; `ComponenteSalud.de(nodo)` lo encuentra.
##
## Los peatones NO usan nodos (son datos en arreglos de peatones.gd): su vida
## es la clave "vida" de cada persona; ver Combate.danar_peaton().
##
## Para otras mecánicas (economía, fonda, misiones) está el autoload `Salud`
## (scripts/combate/salud.gd): `Salud.curar(30)`, `Salud.del_jugador()`.

signal cambio(vida: float, vida_max: float)
signal dano_recibido(cantidad: float, origen: Vector3, autor: Node)
signal murio(autor: Node)
signal revivio

@export var vida_max: float = 100.0
## Multiplica todo el daño recibido (0 = invencible).
@export var resistencia: float = 1.0

var vida: float = -1.0
var muerto := false
var ultimo_autor: Node = null


func _ready() -> void:
	if vida < 0.0:
		vida = vida_max


## Quita vida. `origen` = de dónde vino el golpe (para empujar o voltear),
## `autor` = quién (para la búsqueda o para "quién lo mató"). Devuelve el
## daño aplicado.
func danar(cantidad: float, origen := Vector3.INF, autor: Node = null) -> float:
	if muerto or cantidad <= 0.0:
		return 0.0
	var d := minf(cantidad * resistencia, vida)
	vida -= d
	ultimo_autor = autor
	dano_recibido.emit(d, origen, autor)
	cambio.emit(vida, vida_max)
	if vida <= 0.0:
		vida = 0.0
		muerto = true
		murio.emit(autor)
	return d


## Suma vida (sin pasar de vida_max). Devuelve lo que sí curó.
func sanar(cantidad: float) -> float:
	if muerto or cantidad <= 0.0:
		return 0.0
	var antes := vida
	vida = minf(vida + cantidad, vida_max)
	if vida != antes:
		cambio.emit(vida, vida_max)
	return vida - antes


func matar(autor: Node = null) -> void:
	danar(vida / maxf(resistencia, 0.0001) + 1.0, Vector3.INF, autor)


## Vuelve a la vida con `fraccion` de vida_max (reaparición).
func revivir(fraccion := 1.0) -> void:
	muerto = false
	vida = vida_max * clampf(fraccion, 0.01, 1.0)
	cambio.emit(vida, vida_max)
	revivio.emit()


func fraccion() -> float:
	return vida / vida_max if vida_max > 0.0 else 0.0


# ---------------------------------------------------------------- estático

## El componente "Salud" de `nodo` (o null).
static func de(nodo: Node) -> ComponenteSalud:
	if nodo == null or not is_instance_valid(nodo):
		return null
	if nodo is ComponenteSalud:
		return nodo
	return nodo.get_node_or_null("Salud") as ComponenteSalud


## Lo busca y, si no tiene, se lo crea con `vida_max`.
static func de_o_nueva(nodo: Node, vida_max_nueva: float) -> ComponenteSalud:
	var s := de(nodo)
	if s == null:
		s = ComponenteSalud.new()
		s.name = "Salud"
		s.vida_max = vida_max_nueva
		nodo.add_child(s)
	return s
