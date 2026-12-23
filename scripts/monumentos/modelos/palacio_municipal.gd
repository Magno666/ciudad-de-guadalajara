extends RefCounted
## Palacio Municipal de Guadalajara (Av. Hidalgo, 1949–1952, estilo neocolonial
## de cantera). Huella OSM relation 11709582 (~52 × 55 m). En el modelo la
## fachada va en -z; rot = 180 en monumentos.json la pone al sur, hacia la Av.
## Hidalgo y la Plaza Guadalajara. Tres niveles alrededor de un patio, portales
## de arcos en planta baja, balcones y remate central con el escudo.
## Proporciones aproximadas.

const C := Color(0.82, 0.74, 0.6)
const ALTO := 16.0


func construir(k: KitMonumento) -> void:
	var x0 := -26.0
	var x1 := 26.0
	var z0 := -27.5
	var z1 := 27.5
	var ala := 12.0
	var alas := [[x0, z0, x1, z0 + ala], [x0, z1 - ala, x1, z1], [x0, z0 + ala, x0 + ala, z1 - ala], [x1 - ala, z0 + ala, x1, z1 - ala]]
	for a in alas:
		var c := Vector3((a[0] + a[2]) * 0.5, 0, (a[1] + a[3]) * 0.5)
		var t := Vector3(a[2] - a[0], 0, a[3] - a[1])
		k.caja(c + Vector3(0, (ALTO - 3.0) * 0.5, 0), t + Vector3(0, ALTO + 3.0, 0), "sillar", C, 3.0, false, "liso")
		k.col_caja(c + Vector3(0, ALTO * 0.5, 0), t + Vector3(0, ALTO, 0))
		k.caja(c + Vector3(0, ALTO + 0.35, 0), t + Vector3(0.7, 0.7, 0.7), "liso", C.lightened(0.06), 2.0)
	# portal de arcos al frente (planta baja), con su techo
	var huecos := []
	for i in 9:
		huecos.append([-20.0 + i * 5.0, 3.6, 3.4])
	k.muro_arcos(Vector3(0, 0, z0 - 4.0), 0.0, 52.0, 6.4, 0.8, huecos, "sillar", C.lightened(0.04), 2.0)
	k.caja(Vector3(0, 6.6, z0 - 2.0), Vector3(52.0, 0.4, 4.8), "liso", C.lightened(0.06), 2.0)
	for i in 10:
		k.col_caja(Vector3(-22.5 + i * 5.0, 3.2, z0 - 4.0), Vector3(1.2, 6.4, 0.8))
	# remate central con escudo y asta
	var remate := PackedVector2Array([Vector2(-6, 0), Vector2(6, 0), Vector2(6, 1.0), Vector2(3.5, 2.0), Vector2(2.0, 3.6),
		Vector2(-2.0, 3.6), Vector2(-3.5, 2.0), Vector2(-6, 1.0)])
	k.extruir(remate, Transform3D(Basis.IDENTITY, Vector3(0, ALTO + 0.7, z0 - 0.4)), 1.0, "sillar", C.lightened(0.04), 2.0)
	k.barra(Vector3(0, ALTO + 4.3, z0), Vector3(0, ALTO + 10.0, z0), 0.08, 4, "metal", Color(0.85, 0.85, 0.85))
	if k.lejos:
		return
	k.vano(Vector3(0, ALTO + 2.4, z0 - 0.48), Vector3.FORWARD, 2.0, 2.0, "azulejo_azul")
	# puertas y ventanas: planta baja (tras el portal) y dos pisos de balcones
	var caras := [[Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3.FORWARD], [Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3.BACK],
		[Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3.LEFT], [Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.RIGHT]]
	for c in caras:
		k.fila_vanos(c[0], c[1], 2.6, c[2], 5.0, 2.0, 3.6, "puerta" if c[2] == Vector3.FORWARD else "ventana_arco", C)
		k.fila_vanos(c[0], c[1], 8.8, c[2], 5.0, 1.8, 3.4, "ventana_arco", C)
		k.fila_vanos(c[0], c[1], 13.4, c[2], 5.0, 1.8, 3.0, "ventana_arco", C)
	# balcón corrido del primer piso al frente
	k.caja(Vector3(0, 7.2, z0 - 0.5), Vector3(40.0, 0.25, 1.0), "liso", C.lightened(0.06), 1.0)
	TemploColonial.reja(k, Vector3(-20.0, 0, z0 - 0.95), Vector3(20.0, 0, z0 - 0.95), 7.3, 0.9, 0.5)
