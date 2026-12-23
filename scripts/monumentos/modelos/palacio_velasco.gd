extends RefCounted
## Palacio de Velasco (esquina suroriente de la Plaza de Armas: Pedro Moreno y
## Av. Ramón Corona, junto al Palacio de Gobierno). Proyecto de 1908 del arq.
## Luis Ugarte Vizcaíno, terminado en 1910: el mejor ejemplo de art nouveau de
## la ciudad sobre una planta haussmaniana, con desplante OCHAVADO (esquina en
## chaflán), recubierto de cantera rosa con herrería francesa; después se le
## puso una marquesina de acero y vidrio alrededor. Comercio abajo y
## departamentos arriba; hoy Secretaría de la Hacienda Pública (Wikipedia).
## La huella ML del mapa (hc6ec5e58) es la manzana entera (~70 × 57 m): el
## palacio va en su esquina noroeste (~1,000 m², x0..x0+33, z0..z0+31) y el
## resto de la huella es una masa baja de aplanado (lo que había). Número de
## niveles (4, con los entrepisos de 1978) y vanos: aproximados.

const C := Color(0.9, 0.7, 0.62)
const ALTO := 17.0
const LADO_X := 33.0
const LADO_Z := 31.0
const OCHAVE := 6.0


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	# resto de la manzana (lo que había: dos niveles de aplanado)
	EdificioHistorico.masa(k, pol, 9.0, "liso", Color(0.88, 0.85, 0.78), 0.35)
	var x0 := INF
	var z0 := INF
	for p in pol:
		x0 = minf(x0, p.x)
		z0 = minf(z0, p.y)
	x0 -= 0.3
	z0 -= 0.3
	var planta := PackedVector2Array([Vector2(x0 + OCHAVE, z0), Vector2(x0 + LADO_X, z0), Vector2(x0 + LADO_X, z0 + LADO_Z),
		Vector2(x0, z0 + LADO_Z), Vector2(x0, z0 + OCHAVE)])
	k.prisma(planta, -3.0, ALTO, "cantera_rosa", C, 3.0, "liso", Color(0.6, 0.55, 0.5))
	k.col_muros(planta, -1.0, ALTO)
	var est := {"paso": 3.4, "margen": 1.2, "col": Color(0.93, 0.76, 0.68), "impostas": [4.8, 8.6, 12.4],
		"niveles": [{"y": 2.3, "h": 3.6, "w": 2.6, "cas": "vidrio", "marco": false},
			{"y": 6.7, "h": 2.6, "w": 1.5, "cas": "ventana_arco", "balcon": true},
			{"y": 10.5, "h": 2.6, "w": 1.5, "cas": "ventana_arco", "balcon": true},
			{"y": 14.3, "h": 2.2, "w": 1.4, "cas": "ventana_arco"}]}
	for e in EdificioHistorico.bordes(planta):
		var largo: float = e["largo"]
		var calle := (e["n"] as Vector3).dot(Vector3(-1, 0, -1).normalized()) > -0.2  # norte, poniente y el ochave
		if not calle:
			continue
		if largo > 7.0:
			EdificioHistorico.fachada(k, e, est)
		k.con(e["xf"], func() -> void:
			# cornisa curva art nouveau y marquesina de acero y vidrio a 4.2 m
			k.caja(Vector3(largo * 0.5, ALTO - 0.3, 0.35), Vector3(largo + 0.6, 0.6, 0.9), "liso", C.lightened(0.08), 2.0)
			k.caja(Vector3(largo * 0.5, 4.3, 1.4), Vector3(largo, 0.12, 2.8), "vidrio", Color(1, 1, 1), 2.0)
			if not k.lejos:
				k.caja(Vector3(largo * 0.5, 4.42, 2.75), Vector3(largo, 0.25, 0.1), "metal", Color(0.15, 0.18, 0.16), 1.0)
				var n := int(largo / 3.4)
				for i in n + 1:
					k.barra(Vector3(largo * (i + 0.5) / (n + 1), 4.3, 0.05), Vector3(largo * (i + 0.5) / (n + 1), 4.3, 2.7), 0.04, 3,
						"metal", Color(0.15, 0.18, 0.16))
			if largo < 7.0:
				# el ochave: puerta de la esquina y remate con cúpula (mansarda)
				k.vano(Vector3(largo * 0.5, 2.2, 0.08), Vector3.BACK, 2.4, 3.8, "puerta", C)
				k.vano(Vector3(largo * 0.5, 7.0, 0.08), Vector3.BACK, 1.8, 2.8, "ventana_arco", C)
				k.vano(Vector3(largo * 0.5, 10.8, 0.08), Vector3.BACK, 1.8, 2.8, "ventana_arco", C)
				k.vano(Vector3(largo * 0.5, 14.4, 0.08), Vector3.BACK, 1.6, 2.4, "ventana_arco", C)
		)
	# remate de la esquina: torreón con cupulín de pizarra (mansarda)
	var esq := Vector3(x0 + OCHAVE * 0.5 + 1.2, ALTO, z0 + OCHAVE * 0.5 + 1.2)
	k.con(Transform3D(Basis.IDENTITY, esq), func() -> void:
		k.torno([Vector2(3.4, 0.0), Vector2(3.4, 2.4), Vector2(3.7, 2.6), Vector2(3.0, 2.8), Vector2(2.4, 4.6), Vector2(1.0, 5.6),
			Vector2(0.3, 6.0), Vector2(0.0, 6.0)], k.lados(8), "metal", Color(0.32, 0.36, 0.38), 2.0, 22.5, false)
		k.barra(Vector3(0, 6.0, 0), Vector3(0, 7.4, 0), 0.06, 4, "metal", Color(0.2, 0.2, 0.2))
	)
	# mansarda corrida sobre las dos fachadas a la calle
	k.caja(Vector3(x0 + LADO_X * 0.5 + 3.0, ALTO + 1.0, z0 + 2.0), Vector3(LADO_X - 6.0, 2.0, 3.0), "metal", Color(0.32, 0.36, 0.38), 2.0)
	k.caja(Vector3(x0 + 2.0, ALTO + 1.0, z0 + LADO_Z * 0.5 + 3.0), Vector3(3.0, 2.0, LADO_Z - 6.0), "metal", Color(0.32, 0.36, 0.38), 2.0)
