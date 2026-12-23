extends Node
## Autoload "Salud": la vida del jugador para las demás mecánicas, sin buscar
## nodos. El componente de verdad es ComponenteSalud (scripts/combate/
## componente_salud.gd); lo crea y registra Combate cuando el combate está
## prendido. Sin combate, todo regresa 0/null y no pasa nada.
##     Salud.curar(30)        # la fonda, un botiquín, una misión → lo que sí curó
##     Salud.vida()           # vida actual (0 si no hay combate)
##     Salud.del_jugador()    # el ComponenteSalud del jugador (o null)

var _jugador: ComponenteSalud = null


func registrar_jugador(c: ComponenteSalud) -> void:
	_jugador = c


func del_jugador() -> ComponenteSalud:
	return _jugador if is_instance_valid(_jugador) else null


func curar(cantidad: float) -> float:
	var c := del_jugador()
	return c.sanar(cantidad) if c else 0.0


func vida() -> float:
	var c := del_jugador()
	return c.vida if c else 0.0
