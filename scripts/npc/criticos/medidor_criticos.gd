extends Node
## Mide el costo de las criticos con el juego corriendo (lo crea CriticoNPC.crear
## cuando el juego corre con `-- --criticos-medir`). Cada segundo imprime:
##   CRÍTICOS_MEDIR t=… criticos=N fps=… cuadro_ms=… proceso_ms=… draw=… prim=… obj=…
## y al salir un resumen por número de criticos en pantalla (0, 1, 2, 3…), para
## comparar el mismo recorrido con y sin criticos (`-- --sin-criticos` deja las
## cápsulas de antes).

var _t := 0.0
var _cuadros := 0
var _suma_ms := 0.0
var _suma_proc := 0.0
var _por_n := {}   ## n criticos → [segundos, suma fps, suma cuadro_ms, suma draw]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_t += delta
	_cuadros += 1
	_suma_ms += delta * 1000.0
	_suma_proc += Performance.get_monitor(Performance.TIME_PROCESS)  # ya viene en ms (Godot 4.7)
	if _t < 1.0:
		return
	var n := _cuantas()
	var fps := _cuadros / _t
	var ms := _suma_ms / _cuadros
	var draw := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	print("CRÍTICOS_MEDIR t=%.0f criticos=%d fps=%.1f cuadro_ms=%.1f proceso_ms=%.2f draw=%d prim=%d obj=%d" % [
		Time.get_ticks_msec() / 1000.0, n, fps, ms, _suma_proc / _cuadros, draw,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	var a: Array = _por_n.get(n, [0, 0.0, 0.0, 0.0])
	_por_n[n] = [a[0] + 1, a[1] + fps, a[2] + ms, a[3] + draw]
	_t = 0.0
	_cuadros = 0
	_suma_ms = 0.0
	_suma_proc = 0.0


## Criticos de la misión (con cuerpo de critico o cápsula); si no hay misiones,
## las criticos sueltas.
func _cuantas() -> int:
	var m := get_tree().current_scene.get_node_or_null("Misiones") if get_tree().current_scene else null
	if m and "_criticos" in m:
		return (m._criticos as Array).size()
	return get_tree().get_nodes_in_group("criticos").size()


func _exit_tree() -> void:
	var ns := _por_n.keys()
	ns.sort()
	for n in ns:
		var a: Array = _por_n[n]
		print("CRÍTICOS_RESUMEN criticos=%d segundos=%d fps=%.1f cuadro_ms=%.1f draw=%.0f" % [n, a[0], a[1] / a[0], a[2] / a[0], a[3] / a[0]])
