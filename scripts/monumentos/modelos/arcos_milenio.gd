extends RefCounted
## Arcos del Milenio (escultura de Sebastián, 2000–2001), glorieta de Av. Mariano
## Otero y López Mateos. Estilizada: cinco arcos amarillos de sección cuadrada,
## de ~24 a ~52 m de alto, que se cruzan girados sobre la glorieta.

const AM := KitMonumento.AMARILLO


func construir(k: KitMonumento) -> void:
	var arcos := [[30.0, 52.0, 0.0, 1.9], [26.0, 45.0, 36.0, 1.7], [22.0, 38.0, 72.0, 1.5], [18.0, 31.0, 108.0, 1.3], [14.0, 24.0, 144.0, 1.1]]
	for a in arcos:
		_arco(k, a[0], a[1], a[2], a[3])


## Arco parabólico de medio claro `r` y alto `h`, girado `giro` grados.
func _arco(k: KitMonumento, r: float, h: float, giro: float, g: float) -> void:
	var n := 8 if k.lejos else 28
	var camino := []
	var radios := []
	for i in n + 1:
		var t := -1.0 + 2.0 * i / n
		camino.append(Vector3(t * r, h * (1.0 - t * t), 0))
		radios.append(g * (1.0 - 0.35 * (1.0 - absf(t))))
	k.con(KitMonumento.giro_y(giro), func() -> void:
		k.tubo(camino, radios, 4, "metal", AM, 3.0, 45.0)
		for s: float in [-1.0, 1.0]:
			k.col_caja(Vector3(s * r, 2.0, 0), Vector3(g * 1.6, 4.0, g * 1.6))
	)
