extends RefCounted
## Monumento a Ramón Corona, en el camellón de la Calzada Independencia Sur donde
## la cruzan Av. Ramón Corona, Av. La Paz y Cuitláhuac. OSM way 1044395638
## (historic=memorial, glorieta de ~18 m) y node 12699031120 (statue). Se colocó
## el 5 de mayo de 1896 en el Jardín de San Francisco y en 1902 se pasó a la
## Calzada (Ciudad Olinka 2022; Gobierno de Guadalajara «Te quiero
## Guadalajara»). Autor: Ignacio Pérez según Ciudad Olinka (el archivo de la
## UNAM registra un «General Ramón Corona» de Jesús F. Contreras, 1898: no se
## pone autor en la placa). Restaurado en 2020–21 (le robaron un águila en 2018).
## Forma (fotos de Commons «Monumento a Ramón Corona - vista frontal/diagonal,
## detalle de la estatua, detalle de una de las águilas», 2024; solo referencia):
## - general de pie en bronce oscuro, uniforme con quepí y capote largo abierto,
##   la izquierda en la empuñadura del sable apoyado en el piso;
## - pedestal de cantera gris en cuerpos: base ancha en talud con un arco
##   polilobulado de cantera roja y una cartela de mármol blanco; un dado con
##   marco rojo y placa de mármol «AL BENEMÉRITO DEL ESTADO / C. GENERAL / RAMÓN
##   CORONA»; fuste con placa de mármol y el águila nacional en relieve oscuro;
##   cornisa roja;
## - plataforma con barda baja y escalinata al frente; cuatro pilares de cantera
##   con águilas de bronce de alas abiertas sobre esferas.
## Medidas: estimadas de la foto frontal (~0.02 m por pixel, total ~13 m);
## orientación: hacia el sur por la Calzada (Ciudad Olinka: «mira a la antigua
## estación del ferrocarril»), girada como el eje de la Calzada (estimado).

const GRIS := Color(0.55, 0.54, 0.5)
const GRIS_OSCURO := Color(0.45, 0.44, 0.41)
const ROJA := Color(0.62, 0.32, 0.25)
const MARMOL := Color(0.93, 0.93, 0.9)
const BRONCE := Color(0.24, 0.27, 0.22)

## plataforma: ancho (x), fondo (z), alto; escalinata
const PLAT := Vector3(9.5, 1.4, 8.0)
const ESCALON := Vector2(0.32, 0.175)  # huella, peralte
const ESCALINATA_ANCHO := 4.4
## cuerpos del pedestal [ancho abajo, ancho arriba, alto, color, casilla]
const CUERPOS := [
	[3.9, 3.2, 3.9, GRIS, "sillar"],  # base en talud con el arco
	[2.5, 2.5, 0.25, ROJA, "liso"],  # moldura roja
	[2.3, 2.3, 0.85, ROJA, "liso"],  # dado con la placa (marco rojo)
	[2.15, 2.0, 0.3, GRIS, "liso"],
	[1.95, 1.95, 2.8, GRIS, "sillar"],  # fuste con el águila nacional
	[2.0, 2.45, 0.55, ROJA, "liso"],  # cornisa roja en talud
	[2.45, 2.45, 0.2, ROJA, "liso"],
	[1.0, 1.0, 0.15, GRIS_OSCURO, "liso"],  # plinto de la estatua
]
const ESTATUA := {"alto": 2.6, "atuendo": "uniforme_militar", "tocado": "kepi", "gesto": "espada",
	"capa": true, "barba": "bigote", "robusto": 0.6, "color": BRONCE}
## pilares de las águilas (x, z locales), alto del pilar, radio de la esfera
const PILARES := [Vector2(-3.7, 3.0), Vector2(3.7, 3.0), Vector2(-3.0, -1.2), Vector2(3.0, -1.2)]
const PILAR := Vector3(1.1, 1.9, 1.1)
const ESFERA_R := 0.33


func construir(k: KitMonumento) -> void:
	var h := PLAT.y
	# plataforma (entra 2 m al piso: el relieve no es plano) con barda baja
	k.caja(Vector3(0, (h - 2.0) * 0.5, 0), Vector3(PLAT.x, h + 2.0, PLAT.z), "sillar", GRIS_OSCURO, 2.0, false, "piso")
	k.col_caja(Vector3(0, h * 0.5 - 0.5, 0), Vector3(PLAT.x, h + 1.0, PLAT.z))
	for s: float in [-1.0, 1.0]:
		k.caja(Vector3(s * (PLAT.x * 0.5 - 0.15), h + 0.3, 0), Vector3(0.3, 0.6, PLAT.z), "sillar", GRIS, 1.5)
	k.caja(Vector3(0, h + 0.3, -PLAT.z * 0.5 + 0.15), Vector3(PLAT.x, 0.6, 0.3), "sillar", GRIS, 1.5)
	var n := int(round(h / ESCALON.y))
	k.escalones(Vector3(0, 0, PLAT.z * 0.5), 180.0, ESCALINATA_ANCHO, ESCALON.x, ESCALON.y, n, "piso", GRIS)
	# pedestal
	var y := h
	var i := 0
	for c: Array in CUERPOS:
		k.con(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), func() -> void:
			k.torno([Vector2(c[0] * 0.7071, 0), Vector2(c[1] * 0.7071, c[2]), Vector2(0, c[2])], 4, c[4], c[3], 1.5, 45.0, false)
		)
		if i == 0:
			_arco(k, y, c)
		elif i == 2:
			_placa(k, y + c[2] * 0.5, c[0] * 0.5, Vector2(1.75, 0.6), true)
		elif i == 4:
			_placa(k, y + c[2] * 0.52, c[0] * 0.5, Vector2(1.3, 1.85), false)
		y += c[2]
		i += 1
	k.col_caja(Vector3(0, h + (y - h) * 0.5, 0), Vector3(3.4, y - h, 3.4))
	Estatua.figura(k, Vector3(0, y, 0), 0.0, ESTATUA)
	# pilares con las águilas
	for p: Vector2 in PILARES:
		_aguila(k, Vector3(p.x, h, p.y))


## Arco polilobulado de cantera roja y la cartela de mármol del cuerpo de abajo.
func _arco(k: KitMonumento, y: float, c: Array) -> void:
	if k.lejos:
		return
	var z: float = (c[0] + c[1]) * 0.25 + 0.03  # cara del talud a media altura, aprox.
	var r := 1.35
	var cy := y + 2.1
	var pts := []
	for j in 9:
		var a := PI * j / 8.0
		pts.append(Vector3(cos(a) * r, cy + sin(a) * r * 0.85, z + 0.1))
	for j in 8:
		k.barra(pts[j], pts[j + 1], 0.13, 4, "liso", ROJA)
	for s: float in [-1.0, 1.0]:
		k.barra(Vector3(s * r, y + 0.2, z + 0.28), Vector3(s * r, cy, z + 0.12), 0.13, 4, "liso", ROJA)
	# cartela de mármol (con su texto en la placa del juego)
	k.caja(Vector3(0, y + 1.35, z + 0.2), Vector3(0.9, 1.7, 0.08), "liso", MARMOL, 1.0)


## Placa de mármol al frente (y en los costados si `lados`), con águila o texto.
func _placa(k: KitMonumento, y: float, medio: float, t: Vector2, texto: bool) -> void:
	k.caja(Vector3(0, y, medio + 0.02), Vector3(t.x, t.y, 0.05), "liso", MARMOL, 1.0)
	if k.lejos:
		return
	if texto:
		k.texto(Vector3(0, y, medio + 0.05), Vector3.BACK, "AL BENEMÉRITO DEL ESTADO\nC. GENERAL\nRAMÓN CORONA", 0.12, Color(0.2, 0.18, 0.14))
		return
	# águila nacional en relieve oscuro: cuerpo, alas abiertas y corona de laurel
	var z := medio + 0.06
	k.caja(Vector3(0, y + 0.15, z), Vector3(0.22, 0.5, 0.04), "bronce", BRONCE, 0.5)
	for s: float in [-1.0, 1.0]:
		k.extruir(PackedVector2Array([Vector2(0, 0.0), Vector2(s * 0.55, 0.32), Vector2(s * 0.5, 0.05), Vector2(s * 0.12, -0.12)]),
			Transform3D(Basis.IDENTITY, Vector3(0, y + 0.2, z - 0.02)), 0.03, "bronce", BRONCE, 0.5)
		var prev := Vector3.ZERO
		for j in 7:
			var a := PI * (1.1 + 0.11 * j)
			var p := Vector3(s * cos(a) * -0.45, y - 0.1 + sin(a) * 0.45, z)
			if j > 0:
				k.barra(prev, p, 0.035, 3, "bronce", BRONCE)
			prev = p


## Pilar de cantera con su esfera y el águila de bronce de alas abiertas.
func _aguila(k: KitMonumento, c: Vector3) -> void:
	k.caja(c + Vector3(0, PILAR.y * 0.5, 0), PILAR, "sillar", GRIS, 1.5)
	k.caja(c + Vector3(0, PILAR.y + 0.08, 0), Vector3(PILAR.x + 0.2, 0.16, PILAR.z + 0.2), "liso", GRIS, 1.5)
	k.col_caja(c + Vector3(0, PILAR.y * 0.5, 0), PILAR)
	var b := c + Vector3(0, PILAR.y + 0.16 + ESFERA_R, 0)
	k.esfera(b, ESFERA_R, 10, "bronce", BRONCE)
	if k.lejos:
		return
	var cu := b + Vector3(0, ESFERA_R + 0.3, 0)
	k.con(Transform3D(Basis.from_scale(Vector3(0.22, 0.38, 0.24)), cu), func() -> void:
		k.esfera(Vector3.ZERO, 1.0, 8, "bronce", BRONCE)
	)
	k.esfera(cu + Vector3(0, 0.42, 0.08), 0.11, 6, "bronce", BRONCE)
	for s: float in [-1.0, 1.0]:
		k.extruir(PackedVector2Array([Vector2(0, 0), Vector2(s * 0.75, 0.55), Vector2(s * 0.7, 0.1), Vector2(s * 0.45, -0.25)]),
			Transform3D(Basis(Vector3.UP, s * -0.35), cu + Vector3(s * 0.12, 0.05, -0.05)), 0.04, "bronce", BRONCE, 0.5)
