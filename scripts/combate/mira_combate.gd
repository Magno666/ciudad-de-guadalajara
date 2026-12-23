extends Control
## Mira al centro de la pantalla (pistola): cuatro rayitas y un punto.

var abierta := 6.0  ## px del centro a las rayitas (crece al disparar)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not visible:
		return
	abierta = move_toward(abierta, 6.0, delta * 40.0)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var largo := 7.0
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var a := c + d * abierta
		draw_line(a, a + d * largo, Color(0, 0, 0, 0.8), 4.0)
		draw_line(a, a + d * largo, Color(1, 1, 1, 0.95), 2.0)
	draw_circle(c, 2.0, Color(1, 1, 1, 0.9))
