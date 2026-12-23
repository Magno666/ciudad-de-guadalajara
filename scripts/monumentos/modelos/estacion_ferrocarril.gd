extends RefCounted
## Estación de Ferrocarril de Guadalajara (la inauguró Adolfo López Mateos en
## 1960; edificio moderno de 1957–1960 con muros de cristal y pilastras —eran de
## mosaico, hoy de cemento rústico—; 1 andén y 1 vía; enfrente, una locomotora
## de vapor de los años 1920 sobre base de cantera; de aquí sale el tren
## turístico a Tequila; Wikipedia, Azteca Jalisco). Remate de la Av. 16 de
## Septiembre, junto al Parque Agua Azul. Huella OSM way 149816275 (~93 × 50 m),
## rot = -26.2: frente a -z local (noreste, la explanada), vías atrás (+z).
## Losa plana con vuelo, letrero «GUADALAJARA» (nombre de la estación).
## Alturas y vuelo: aproximados.

const C := Color(0.86, 0.85, 0.8)
const ALTO := 8.0


func construir(k: KitMonumento) -> void:
	var pol := k.huella()
	EdificioHistorico.masa(k, pol, ALTO, "concreto", C, 2.6, Color(0.62, 0.62, 0.6))
	var est := {"paso": 4.6, "margen": 1.0, "col": Color(0.78, 0.74, 0.66), "pilastras": [0.0, ALTO - 0.4],
		"niveles": [{"y": 3.6, "h": 6.4, "w": 3.8, "cas": "vidrio", "marco": false}]}
	for e in EdificioHistorico.bordes(pol):
		if e["largo"] > 6.0:
			EdificioHistorico.fachada(k, e, est)
	var frente := EdificioHistorico.borde_hacia(pol, Vector3.FORWARD)
	if frente.is_empty():
		return
	var m: float = frente["largo"] * 0.5
	k.con(frente["xf"], func() -> void:
		# letrero sobre el vuelo de la losa
		k.caja(Vector3(m, ALTO + 0.9, 2.2), Vector3(24.0, 1.4, 0.3), "liso", Color(0.95, 0.95, 0.92), 2.0)
		k.texto(Vector3(m, ALTO + 0.9, 2.37), Vector3.BACK, "GUADALAJARA", 1.0, Color(0.1, 0.25, 0.45))
		# explanada de cantera y la locomotora de vapor sobre su base
		k.caja(Vector3(m, 0.05, 14.0), Vector3(frente["largo"], 0.2, 24.0), "cantera_gris_piso", C, 4.0)
		_locomotora(k, Vector3(m + 18.0, 0, 16.0))
	)


## Locomotora de vapor (años 1920) con su ténder, sobre base de cantera.
func _locomotora(k: KitMonumento, c: Vector3) -> void:
	var negro := Color(0.12, 0.12, 0.13)
	k.caja(c + Vector3(0, 0.5, 0), Vector3(15.0, 1.0, 3.6), "sillar", KitMonumento.CANTERA, 2.0)
	k.col_caja(c + Vector3(0, 1.5, 0), Vector3(15.0, 3.0, 3.6))
	var y := 1.0
	# vía corta
	for s: float in [-0.72, 0.72]:
		k.caja(c + Vector3(0, y + 0.08, s), Vector3(14.6, 0.16, 0.12), "metal", Color(0.4, 0.38, 0.36), 1.0)
	# caldera, chimenea, domo y cabina
	k.barra(c + Vector3(-6.0, y + 2.3, 0), c + Vector3(1.0, y + 2.3, 0), 0.85, 10, "metal", negro, 2.0)
	k.cilindro(c + Vector3(-5.2, y + 3.0, 0), 0.35, 0.45, 0.0, 1.4, 8, "metal", negro, 1.0)
	k.cupula(c + Vector3(-2.4, 0, 0), 0.45, 0.4, y + 3.1, 8, 3, "metal", negro, 1.0)
	k.caja(c + Vector3(2.4, y + 2.3, 0), Vector3(2.6, 3.0, 2.6), "metal", negro, 1.0)
	k.caja(c + Vector3(2.4, y + 3.9, 0), Vector3(3.0, 0.2, 3.0), "metal", negro, 1.0)
	k.caja(c + Vector3(-6.4, y + 1.2, 0), Vector3(0.4, 1.0, 2.4), "metal", Color(0.6, 0.1, 0.1), 1.0)
	# ténder
	k.caja(c + Vector3(5.8, y + 1.6, 0), Vector3(3.6, 2.2, 2.6), "metal", negro, 1.0)
	if k.lejos:
		return
	k.caja(c + Vector3(0, y + 1.0, 0), Vector3(13.0, 0.4, 2.2), "metal", negro, 1.0)
	for x: float in [-4.6, -2.8, -1.0, 0.8]:
		for s: float in [-1.0, 1.0]:
			k.con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(x, y + 0.75, 0.78 * s)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.75, 0.75, -0.08, 0.08, 12, "metal", Color(0.55, 0.12, 0.1), 1.0)
			)
	for x: float in [4.8, 6.8]:
		for s: float in [-1.0, 1.0]:
			k.con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(x, y + 0.45, 0.78 * s)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.45, 0.45, -0.08, 0.08, 10, "metal", Color(0.55, 0.12, 0.1), 1.0)
			)
