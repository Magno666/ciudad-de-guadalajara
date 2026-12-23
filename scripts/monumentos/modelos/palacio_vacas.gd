extends RefCounted
## Palacio de las Vacas (San Felipe 630; ecléctico con matices moriscos,
## construido de 1850 a 1910 para Segundo Díaz; lechería con vacas en los patios,
## de ahí el nombre; luego universidad femenina, 1949; restaurado en 1998;
## propiedad privada, Wikipedia). Dos plantas, 24 habitaciones y DOS patios con
## jardines moriscos y murales atribuidos a Xavier Guerrero. Fachada al sur
## (+z local), a la calle San Felipe; el predio llegaba atrás hasta Reforma.
## OSM pone su huella (way 857008531) una manzana al norte de su dirección:
## aquí va en el punto de Wikidata con exclusión manual (~25 × 49 m). Arcos
## de herradura en los patios; medidas y vanos aproximados.

const C := Color(0.86, 0.78, 0.66)
const ALTO := 10.5
const X0 := -12.5
const X1 := 12.5
const Z0 := -24.5
const Z1 := 24.5


func construir(k: KitMonumento) -> void:
	# crujías: frente, entre patios, fondo y los dos costados
	var alas := [[X0, Z1 - 9.0, X1, Z1], [X0, -3.0, X1, 3.0], [X0, Z0, X1, Z0 + 6.0],
		[X0, Z0 + 6.0, X0 + 5.0, Z1 - 9.0], [X1 - 5.0, Z0 + 6.0, X1, Z1 - 9.0]]
	for a in alas:
		var pol := KitMonumento.rect(a[0], a[1], a[2], a[3])
		k.prisma(pol, -3.0, ALTO, "cantera_rosa", C, 3.0, "liso", Color(0.62, 0.56, 0.5))
		k.col_caja(Vector3((a[0] + a[2]) * 0.5, ALTO * 0.5, (a[1] + a[3]) * 0.5), Vector3(a[2] - a[0], ALTO, a[3] - a[1]))
	# patios (jardín morisco con fuente) y arcos de herradura alrededor
	for pz: Array in [[3.0, Z1 - 9.0], [Z0 + 6.0, -3.0]]:
		var z0: float = pz[0]
		var z1: float = pz[1]
		var cz := (z0 + z1) * 0.5
		if not k.lejos:
			k.tapa_plana(KitMonumento.rect(X0 + 5.0, z0, X1 - 5.0, z1), 0.05, "azulejo_azul", Color(1, 1, 1), 2.0)
			k.tapa_plana(KitMonumento.rect(X0 + 7.0, z0 + 2.0, X1 - 7.0, z1 - 2.0), 0.08, "pasto", Color(0.5, 0.7, 0.4), 2.0)
			k.cilindro(Vector3(0, 0.08, cz), 1.2, 1.2, 0.0, 0.6, 8, "azulejo_aa", Color(1, 1, 1), 1.0)
			k.cilindro(Vector3(0, 0.08, cz), 1.0, 1.0, 0.5, 0.55, 8, "agua", Color(1, 1, 1), 1.0, true)
			k.col_cilindro(Vector3(0, 0, cz), 1.2, 0.7)
		for s: float in [-1.0, 1.0]:
			var x := (X1 - 5.0) * s - 1.2 * s
			_arcada(k, Vector3(x, 0, cz), -90.0 * s, z1 - z0, 4)
	# fachada a San Felipe
	var est := {"paso": 4.0, "margen": 1.6, "col": Color(0.9, 0.82, 0.7), "zocalo": 0.8, "impostas": [5.2],
		"pilastras": [0.0, ALTO - 0.5], "saltar": [[10.5, 14.5]],
		"niveles": [{"y": 2.6, "h": 2.8, "w": 1.5, "cas": "ventana_arco"},
			{"y": 7.8, "h": 2.8, "w": 1.4, "cas": "ventana_arco", "balcon": true}]}
	var e: Dictionary = EdificioHistorico.borde_hacia(KitMonumento.rect(X0, Z0, X1, Z1), Vector3.BACK)
	EdificioHistorico.fachada(k, e, est)
	k.con(e["xf"], func() -> void:
		var m: float = e["largo"] * 0.5
		# portada de arco de herradura con alfiz y almenas escalonadas
		k.muro_arcos(Vector3(m, 0, 0.4), 0.0, 5.0, ALTO - 0.4, 0.8, [[0.0, 3.0, 2.6]], "sillar", C.lightened(0.05), 2.0)
		k.vano(Vector3(m, 2.0, 0.42), Vector3.BACK, 3.0, 4.0, "puerta", C)
		if not k.lejos:
			k.caja(Vector3(m, 5.4, 0.85), Vector3(4.4, 0.25, 0.2), "liso", C.lightened(0.1), 1.0)
			for s: float in [-1.0, 1.0]:
				k.caja(Vector3(m + 2.2 * s, 2.8, 0.85), Vector3(0.25, 5.6, 0.2), "liso", C.lightened(0.1), 1.0)
		for i in 9:
			k.caja(Vector3(e["largo"] * (i + 0.5) / 9.0, ALTO + 0.45, -0.2), Vector3(0.9, 0.9, 0.5), "liso", C.lightened(0.06), 1.0)
	)


## Arcada de arcos de herradura (arco que pasa de medio círculo) a lo largo
## de `largo`, girada `giro` grados.
func _arcada(k: KitMonumento, c: Vector3, giro: float, largo: float, n: int) -> void:
	var paso := largo / n
	var huecos := []
	for i in n:
		huecos.append([-largo * 0.5 + paso * (i + 0.5), paso - 0.9, 2.6])
	k.muro_arcos(c, giro, largo, 4.6, 0.5, huecos, "sillar", C.lightened(0.06), 2.0)
	if k.lejos:
		return
	for i in n + 1:
		var u := -largo * 0.5 + paso * i
		var p := c + KitMonumento.giro_y(giro).basis * Vector3(u, 0, 0)
		k.col_caja(p + Vector3(0, 2.3, 0), Vector3(0.6, 4.6, 0.6), giro)
		# alfiz decorado (azulejo) sobre cada arco
		if i < n:
			var q := c + KitMonumento.giro_y(giro).basis * Vector3(u + paso * 0.5, 4.0, 0.27)
			k.con(Transform3D(KitMonumento.giro_y(giro).basis, q), func() -> void:
				k.vano(Vector3.ZERO, Vector3.BACK, paso - 0.8, 0.5, "azulejo_azul")
			)
