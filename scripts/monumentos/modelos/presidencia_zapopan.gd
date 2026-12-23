extends RefCounted
## Presidencia Municipal de Zapopan (antiguo palacio municipal, Av. Hidalgo,
## Centro de Zapopan, junto a la Plaza de las Américas). Huella OSM relation
## 20776804 ("Palacio Municipal de Zapopan", ~47 × 57 m).
## Lo que la distingue (fotos públicas de Wikimedia Commons): dos pisos con
## muros aplanados AMARILLO ocre, marcos de cantera gris oscura en puertas y
## ventanas, balcones de hierro en la planta alta, cornisa gris con perillones
## y una portada central de cantera gris que sobresale: puerta, balcón corrido,
## puerta-balcón arriba y un remate curvo con RELOJ coronado por una espadaña
## chica con su campana. Cuatro crujías alrededor de un patio.
## Local: fachada en +z (al sur, a la Av. Hidalgo); rot = -8.9 la alinea con
## la calle. Proporciones aproximadas.

const AMARILLO := Color(0.9, 0.7, 0.33)
const GRIS := Color(0.5, 0.5, 0.47)
const GRIS_CLARO := Color(0.6, 0.6, 0.56)
const HIERRO := Color(0.12, 0.12, 0.12)

const X0 := -23.5
const X1 := 23.5
const Z0 := -28.5
const Z1 := 28.6
const ALA := 11.0
const ALTO := 11.5


func construir(k: KitMonumento) -> void:
	var alas := [[X0, Z1 - ALA, X1, Z1], [X0, Z0, X1, Z0 + ALA], [X0, Z0 + ALA, X0 + ALA, Z1 - ALA], [X1 - ALA, Z0 + ALA, X1, Z1 - ALA]]
	for a: Array in alas:
		var c := Vector3((a[0] + a[2]) * 0.5, 0, (a[1] + a[3]) * 0.5)
		var t := Vector3(a[2] - a[0], 0, a[3] - a[1])
		k.caja(c + Vector3(0, (ALTO - 3.0) * 0.5, 0), t + Vector3(0, ALTO + 3.0, 0), "liso", AMARILLO, 3.0, false, "liso")
		k.col_caja(c + Vector3(0, ALTO * 0.5, 0), t + Vector3(0, ALTO, 0))
		# cornisa gris y pretil
		k.caja(c + Vector3(0, ALTO + 0.3, 0), t + Vector3(0.6, 0.6, 0.6), "liso", GRIS, 2.0)
	# zócalo gris alrededor
	k.caja(Vector3(0, 0.1, (Z0 + Z1) * 0.5), Vector3(X1 - X0 + 0.3, 1.6, Z1 - Z0 + 0.3), "sillar", GRIS, 2.0)
	_portada(k)
	if k.lejos:
		return
	# ventanas: fachada (sur) y costados; arriba con balcón de hierro
	var caras := [[Vector3(X0, 0, Z1), Vector3(X1, 0, Z1), Vector3.BACK], [Vector3(X1, 0, Z0), Vector3(X0, 0, Z0), Vector3.FORWARD],
		[Vector3(X0, 0, Z0), Vector3(X0, 0, Z1), Vector3.LEFT], [Vector3(X1, 0, Z1), Vector3(X1, 0, Z0), Vector3.RIGHT]]
	for cara: Array in caras:
		var a: Vector3 = cara[0]
		var b: Vector3 = cara[1]
		var n: Vector3 = cara[2]
		var largo := a.distance_to(b)
		var paso := 5.6
		var cuantos := int(largo / paso)
		var d := (b - a) / largo
		for i in cuantos:
			var p := a + d * ((largo - cuantos * paso) * 0.5 + paso * (i + 0.5))
			if n == Vector3.BACK and absf(p.x) < 7.5:
				continue  # la portada
			_ventana(k, p, n, d, 3.0, 1.5, 2.3, false)
			_ventana(k, p, n, d, 8.0, 1.5, 2.6, true)
		# perillones sobre la cornisa en las esquinas y a medio paño
		for t: float in [0.0, 0.5]:
			var q := a.lerp(b, t)
			k.cilindro(q + Vector3(0, ALTO + 0.6, 0) - n * 0.3, 0.3, 0.12, 0.0, 0.9, 6, "liso", GRIS_CLARO, 1.0)
			k.esfera(q + Vector3(0, ALTO + 1.7, 0) - n * 0.3, 0.26, 6, "liso", GRIS_CLARO)


## Ventana con marco de cantera (y balcón de hierro si `balcon`).
func _ventana(k: KitMonumento, p: Vector3, n: Vector3, d: Vector3, y: float, ancho: float, alto: float, balcon: bool) -> void:
	var c := p + Vector3(0, y, 0)
	k.vano(c + n * 0.02, n, ancho + 0.7, alto + 0.8, "liso", GRIS)
	k.vano(c + n * 0.06, n, ancho, alto, "vidrio", Color(0.75, 0.6, 0.5))
	# cornisilla sobre la ventana
	k.caja(c + Vector3(0, alto * 0.5 + 0.55, 0) + n * 0.2, (d * (ancho + 1.1)).abs() + n.abs() * 0.4 + Vector3(0, 0.25, 0), "liso", GRIS, 1.0)
	if balcon:
		k.caja(c + Vector3(0, -alto * 0.5 - 0.1, 0) + n * 0.35, (d * (ancho + 0.8)).abs() + n.abs() * 0.7 + Vector3(0, 0.18, 0), "liso", GRIS, 1.0)
		var a := c + Vector3(0, -alto * 0.5 - 0.1, 0) + n * 0.65 - d * (ancho * 0.5 + 0.35)
		var b := a + d * (ancho + 0.7)
		k.barra(a + Vector3(0, 0.95, 0), b + Vector3(0, 0.95, 0), 0.035, 4, "metal", HIERRO)
		for i in 6:
			var q := a.lerp(b, i / 5.0)
			k.barra(q, q + Vector3(0, 0.95, 0), 0.02, 3, "metal", HIERRO)
	else:
		# reja de la planta baja
		var a2 := c + n * 0.12 - d * ancho * 0.5 + Vector3(0, -alto * 0.5, 0)
		for i in 5:
			var q := a2 + d * ancho * (i + 0.5) / 5.0
			k.barra(q, q + Vector3(0, alto, 0), 0.02, 3, "metal", HIERRO)


## Portada central de cantera gris con balcón, reloj y espadaña.
func _portada(k: KitMonumento) -> void:
	var w := 12.6
	var z := Z1
	k.caja(Vector3(0, ALTO * 0.5 + 0.4, z + 0.5), Vector3(w, ALTO + 0.8, 1.0), "sillar", GRIS, 2.0)
	k.col_caja(Vector3(0, ALTO * 0.5, z + 0.5), Vector3(w, ALTO, 1.0))
	# remate curvo con el reloj
	var p := PackedVector2Array()
	p.append(Vector2(-5.0, 0))
	p.append(Vector2(5.0, 0))
	var s := 3 if k.lejos else 8
	for i in s + 1:
		var a := PI * i / s
		p.append(Vector2(cos(a) * 3.8 + (1.2 if i == 0 else (-1.2 if i == s else cos(a) * 1.2)), 0.8 + sin(a) * 3.0))
	k.extruir(p, Transform3D(Basis.IDENTITY, Vector3(0, ALTO + 0.8, z)), 0.8, "sillar", GRIS, 2.0)
	# espadaña chica con campana
	var hueco := [[0.0, 1.2, 1.4]]
	k.muro_arcos(Vector3(0, ALTO + 4.6, z + 0.4), 0.0, 2.4, 2.4, 0.5, hueco, "sillar", GRIS, 1.0)
	k.fronton(Vector3(0, ALTO + 7.0, z + 0.4), 0.0, 2.6, 0.9, 0.5, "sillar", GRIS)
	k.barra(Vector3(0, ALTO + 7.9, z + 0.4), Vector3(0, ALTO + 9.0, z + 0.4), 0.05, 4, "metal", HIERRO)
	k.barra(Vector3(0, ALTO + 4.0, z - 3.0), Vector3(0, ALTO + 10.5, z - 3.0), 0.07, 4, "metal", Color(0.85, 0.85, 0.85))
	if k.lejos:
		k.vano(Vector3(0, 2.8, z + 1.02), Vector3.BACK, 3.0, 5.0, "puerta", GRIS)
		return
	k.esfera(Vector3(0, ALTO + 5.3, z + 0.4), 0.45, 8, "bronce", KitMonumento.BRONCE)
	k.vano(Vector3(0, ALTO + 2.8, z + 0.82), Vector3.BACK, 1.8, 1.8, "reloj", GRIS)
	var n := Vector3.BACK
	var zf := z + 1.0
	# puerta, balcón corrido y puerta-balcón arriba
	k.vano(Vector3(0, 2.7, zf + 0.02), n, 3.0, 5.0, "puerta", GRIS_CLARO)
	k.caja(Vector3(0, 5.9, zf + 0.5), Vector3(8.0, 0.3, 1.0), "liso", GRIS_CLARO, 1.0)
	TemploColonial.reja(k, Vector3(-4.0, 0, zf + 0.95), Vector3(4.0, 0, zf + 0.95), 6.05, 1.0, 0.3)
	k.vano(Vector3(0, 8.0, zf + 0.02), n, 2.6, 3.6, "puerta", GRIS_CLARO)
	# pilastras y cornisas de la portada
	for sx: float in [-1.0, 1.0]:
		for x: float in [2.4, 5.6]:
			k.caja(Vector3(x * sx, ALTO * 0.5, zf + 0.15), Vector3(0.7, ALTO, 0.3), "liso", GRIS_CLARO, 1.0)
		k.vano(Vector3(4.0 * sx, 2.6, zf + 0.02), n, 1.2, 2.2, "vidrio", Color(0.75, 0.6, 0.5))
		k.vano(Vector3(4.0 * sx, 8.0, zf + 0.02), n, 1.2, 2.2, "vidrio", Color(0.75, 0.6, 0.5))
		k.cilindro(Vector3(5.6 * sx, ALTO + 0.8, z + 0.5), 0.35, 0.15, 0.0, 1.1, 6, "liso", GRIS_CLARO, 1.0)
		k.esfera(Vector3(5.6 * sx, ALTO + 2.1, z + 0.5), 0.3, 6, "liso", GRIS_CLARO)
	k.caja(Vector3(0, ALTO + 0.6, zf + 0.1), Vector3(w + 0.6, 0.45, 0.6), "liso", GRIS_CLARO, 1.0)
	k.caja(Vector3(0, 5.6, zf + 0.1), Vector3(w + 0.3, 0.35, 0.5), "liso", GRIS_CLARO, 1.0)
	# escalón de la entrada
	k.caja(Vector3(0, 0.15, zf + 1.0), Vector3(5.0, 0.3, 1.2), "sillar", GRIS, 1.0)
