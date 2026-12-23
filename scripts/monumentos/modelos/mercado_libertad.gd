extends RefCounted
## Mercado San Juan de Dios / Libertad (Alejandro Zohn, inaugurado el 30 de
## diciembre de 1958; el mercado techado más grande de Latinoamérica). Huella
## OSM relation 11654088: en coordenadas locales (rot = -13.9) ~235 × 103 m,
## x -118..117, z -54..55, con salientes de escaleras en los costados.
## Lo reconocible (Zohn: "las formas piramidales" y "los cascarones alabeados de
## la sala central"):
##   - tres niveles escalonados de concreto (cada uno remetido, con terraza y
##     pretil alrededor), el tercero el más nuevo;
##   - la sala central de triple altura techada con una serie de paraboloides
##     hiperbólicos de concreto separados entre sí para dejar entrar luz cenital
##     ("una serie de picos que salen del techo");
##   - el resto de la azotea cubierto de tragaluces piramidales en retícula;
##   - escaleras exteriores en los salientes de la huella.
## Medidas de niveles, módulos de cascarón y retícula: aproximadas.

const CO := Color(0.6, 0.58, 0.54)
const CO_OSC := Color(0.46, 0.45, 0.42)
const CO_CLARO := Color(0.72, 0.7, 0.66)

## Núcleo de cada nivel [x0, z0, x1, z1] y altura de su azotea.
const N1 := [-118.0, -48.0, 116.0, 49.0]
const Y1 := 6.2
const N2 := [-112.0, -42.5, 110.0, 43.5]
const Y2 := 11.0
const N3 := [-98.0, -31.0, 96.0, 31.0]
const Y3 := 15.6
## Sala central bajo los cascarones.
const SALA := [-85.0, -21.0, 85.0, 21.0]
const MOD_X := 12.0     # módulos de cascarón (14 × 2)
const MOD_Z := 21.0
const HUECO := 1.2      # separación entre cascarones (luz cenital)
const BAJO := 15.9
const ALTO_PICO := 23.5


func construir(k: KitMonumento) -> void:
	# nivel 1: el núcleo de la huella; los salientes de la huella OSM quedan
	# abiertos para las escaleras exteriores y el portal
	var h := KitMonumento.rect(N1[0], N1[1], N1[2], N1[3])
	k.prisma(h, -3.0, Y1, "concreto", CO, 3.0, "piso", CO_CLARO)
	_nivel(k, N2, Y1, Y2, CO.lightened(0.03))
	_nivel(k, N3, Y2, Y3, CO.lightened(0.06))
	k.col_caja(Vector3((N1[0] + N1[2]) * 0.5, Y1 * 0.5, (N1[1] + N1[3]) * 0.5), Vector3(N1[2] - N1[0], Y1, N1[3] - N1[1]))
	k.col_caja(Vector3((N2[0] + N2[2]) * 0.5, (Y1 + Y2) * 0.5, (N2[1] + N2[3]) * 0.5), Vector3(N2[2] - N2[0], Y2 - Y1, N2[3] - N2[1]))
	k.col_caja(Vector3((N3[0] + N3[2]) * 0.5, (Y2 + Y3) * 0.5, (N3[1] + N3[3]) * 0.5), Vector3(N3[2] - N3[0], Y3 - Y2, N3[3] - N3[1]))
	k.col_caja(Vector3((SALA[0] + SALA[2]) * 0.5, Y3 + 2.5, (SALA[1] + SALA[3]) * 0.5), Vector3(SALA[2] - SALA[0], 5.0, SALA[3] - SALA[1]))
	_cascarones(k)
	_pretiles(k)
	_escaleras(k)
	_portico_norte(k)
	if k.lejos:
		return
	_piramides(k)
	_fachadas(k)


## Nivel remetido: prisma de concreto con su losa saliente arriba.
func _nivel(k: KitMonumento, r: Array, y0: float, y1: float, col: Color) -> void:
	var c := Vector3((r[0] + r[2]) * 0.5, 0, (r[1] + r[3]) * 0.5)
	var t := Vector3(r[2] - r[0], 0, r[3] - r[1])
	k.caja(c + Vector3(0, (y0 + y1) * 0.5, 0), t + Vector3(0, y1 - y0, 0), "concreto", col, 3.0, false, "piso")
	# canto de la losa
	k.caja(c + Vector3(0, y1 - 0.25, 0), t + Vector3(1.0, 0.5, 1.0), "concreto", CO_CLARO, 2.0, false, "piso")


## Sala central: serie de paraboloides hiperbólicos (2 esquinas altas y 2 bajas,
## alternadas como tablero), separados por un hueco con vidrio para la luz.
func _cascarones(k: KitMonumento) -> void:
	# muro bajo de la sala (sobre la azotea del nivel 3) y su tapa
	var c := Vector3((SALA[0] + SALA[2]) * 0.5, 0, (SALA[1] + SALA[3]) * 0.5)
	var t := Vector3(SALA[2] - SALA[0], 0, SALA[3] - SALA[1])
	k.caja(c + Vector3(0, (Y3 + BAJO) * 0.5, 0), t + Vector3(0, BAJO - Y3 + 0.01, 0), "concreto", CO_OSC, 2.0, false, "piso")
	var nx := int(round((SALA[2] - SALA[0]) / MOD_X))
	var nz := int(round((SALA[3] - SALA[1]) / MOD_Z))
	var div := 1 if k.lejos else 5
	for i in nx:
		for j in nz:
			var x0: float = SALA[0] + i * MOD_X + HUECO * 0.5
			var x1: float = SALA[0] + (i + 1) * MOD_X - HUECO * 0.5
			var z0: float = SALA[1] + j * MOD_Z + HUECO * 0.5
			var z1: float = SALA[1] + (j + 1) * MOD_Z - HUECO * 0.5
			var par := (i + j) % 2 == 0
			# alturas de las esquinas (x0z0, x1z0, x1z1, x0z1)
			var hs := [BAJO, ALTO_PICO, BAJO, ALTO_PICO] if par else [ALTO_PICO, BAJO, ALTO_PICO, BAJO]
			_hypar(k, x0, z0, x1, z1, hs, div)
			if k.lejos:
				continue
			# vidrio bajo los bordes (cierra la sala y deja ver la luz cenital)
			var esq := [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
			var nrm := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
			for e in 4:
				var a: Vector3 = esq[e]
				var b: Vector3 = esq[(e + 1) % 4]
				var ha: float = hs[e]
				var hb: float = hs[(e + 1) % 4]
				var n: Vector3 = nrm[e]
				k.tri([Vector3(a.x, BAJO, a.z), Vector3(b.x, BAJO, b.z), Vector3(b.x, hb - 0.05, b.z)], [n, n, n],
					[Vector2(0, 1), Vector2(3, 1), Vector2(3, 0)], k.casilla("vidrio"), Color(0.75, 0.82, 0.85))
				k.tri([Vector3(a.x, BAJO, a.z), Vector3(b.x, hb - 0.05, b.z), Vector3(a.x, ha - 0.05, a.z)], [n, n, n],
					[Vector2(0, 1), Vector2(3, 0), Vector2(0, 0)], k.casilla("vidrio"), Color(0.75, 0.82, 0.85))
	if k.lejos:
		return
	# canalones de concreto entre cascarones (a lo largo y a lo ancho)
	for i in nx + 1:
		var x: float = SALA[0] + i * MOD_X
		k.caja(Vector3(x, BAJO + 0.15, c.z), Vector3(0.5, 0.3, t.z), "concreto", CO_OSC, 2.0)
	for j in nz + 1:
		var z: float = SALA[1] + j * MOD_Z
		k.caja(Vector3(c.x, BAJO + 0.15, z), Vector3(t.x, 0.3, 0.5), "concreto", CO_OSC, 2.0)


## Paraboloide hiperbólico: superficie bilineal entre 4 esquinas (borde recto),
## con las dos caras (se ve desde abajo entre los huecos) y canto grueso.
func _hypar(k: KitMonumento, x0: float, z0: float, x1: float, z1: float, hs: Array, div: int) -> void:
	var p := func(u: float, v: float) -> Vector3:
		var y: float = lerpf(lerpf(hs[0], hs[1], u), lerpf(hs[3], hs[2], u), v)
		return Vector3(lerpf(x0, x1, u), y, lerpf(z0, z1, v))
	var cas := k.casilla("concreto")
	var grueso := 0.25
	var uv := func(q: Vector3) -> Vector2: return Vector2(q.x, q.z) / 4.0
	for a in div:
		for b in div:
			var u0 := float(a) / div
			var u1 := float(a + 1) / div
			var v0 := float(b) / div
			var v1 := float(b + 1) / div
			var A: Vector3 = p.call(u0, v0)
			var B: Vector3 = p.call(u1, v0)
			var C: Vector3 = p.call(u1, v1)
			var D: Vector3 = p.call(u0, v1)
			var n := (C - A).cross(D - B).normalized()
			if n.y < 0.0:
				n = -n
			k.quad(A, B, C, D, n, uv.call(A), uv.call(B), uv.call(C), uv.call(D), cas, CO_CLARO)
			if not k.lejos:
				var g := Vector3.DOWN * grueso
				k.quad(A + g, B + g, C + g, D + g, -n, uv.call(A), uv.call(B), uv.call(C), uv.call(D), cas, CO_OSC)
	if k.lejos:
		return
	# canto (los 4 bordes rectos del cascarón)
	var esq := [Vector3(x0, hs[0], z0), Vector3(x1, hs[1], z0), Vector3(x1, hs[2], z1), Vector3(x0, hs[3], z1)]
	var nrm := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	for e in 4:
		var a: Vector3 = esq[e]
		var b: Vector3 = esq[(e + 1) % 4]
		k.quad(a + Vector3.DOWN * grueso, b + Vector3.DOWN * grueso, b, a, nrm[e], Vector2(0, 0), Vector2(3, 0), Vector2(3, 0.1),
			Vector2(0, 0.1), cas, CO_CLARO)


## Tragaluces piramidales en retícula sobre las azoteas de los niveles 2 y 3
## (fuera de la sala central). Cada uno: pirámide de 4 caras de concreto.
func _piramides(k: KitMonumento) -> void:
	var paso := 4.4
	var base := 3.4
	var alto := 2.0
	for nivel in 2:
		var r: Array = N2 if nivel == 0 else N3
		var dentro: Array = N3 if nivel == 0 else SALA
		var y: float = Y2 if nivel == 0 else Y3
		var x: float = r[0] + paso * 0.5 + 0.8
		while x < r[2] - 0.8:
			var z: float = r[1] + paso * 0.5 + 0.8
			while z < r[3] - 0.8:
				var fuera: bool = x < dentro[0] - 2.4 or x > dentro[2] + 2.4 or z < dentro[1] - 2.4 or z > dentro[3] + 2.4
				if fuera:
					k.con(Transform3D(Basis.IDENTITY, Vector3(x, y, z)), func() -> void:
						k.torno([Vector2(base * 0.7071, 0.0), Vector2(0.0, alto)], 4, "concreto", CO_CLARO, 2.0, 45.0, false)
					)
				z += paso
			x += paso


## Pretiles de las terrazas (orilla de cada nivel).
func _pretiles(k: KitMonumento) -> void:
	if k.lejos:
		return
	for par in [[N1, Y1], [N2, Y2], [N3, Y3]]:
		var r: Array = par[0]
		var y: float = par[1]
		var cx: float = (r[0] + r[2]) * 0.5
		var cz: float = (r[1] + r[3]) * 0.5
		k.caja(Vector3(cx, y + 0.55, r[1] + 0.12), Vector3(r[2] - r[0], 1.1, 0.25), "concreto", CO_CLARO, 2.0)
		k.caja(Vector3(cx, y + 0.55, r[3] - 0.12), Vector3(r[2] - r[0], 1.1, 0.25), "concreto", CO_CLARO, 2.0)
		k.caja(Vector3(r[0] + 0.12, y + 0.55, cz), Vector3(0.25, 1.1, r[3] - r[1]), "concreto", CO_CLARO, 2.0)
		k.caja(Vector3(r[2] - 0.12, y + 0.55, cz), Vector3(0.25, 1.1, r[3] - r[1]), "concreto", CO_CLARO, 2.0)


## Escaleras exteriores en los salientes de la huella: suben paralelas a la
## fachada a la terraza del nivel 1 y rematan en un descanso.
## [x pie, x arriba, lado (+1 = +z / -1 = -z)]
func _escaleras(k: KitMonumento) -> void:
	if k.lejos:
		return
	var n := 34
	var peralte := Y1 / n
	var huella := 0.3
	var ancho := 3.0
	for e in [[-116.0, -105.8, 1.0], [-17.0, -6.8, 1.0], [30.5, 40.7, 1.0], [44.0, 54.2, -1.0], [111.0, 100.8, -1.0]]:
		var x_pie: float = e[0]
		var x_top: float = e[1]
		var lado: float = e[2]
		var z_borde: float = N1[3] if lado > 0 else N1[1]
		var z: float = z_borde + lado * (ancho * 0.5 + 0.4)
		var giro := 90.0 if x_top > x_pie else -90.0
		# escalones: bajan hacia -Z local; giro 90 → -Z local = -x
		k.escalones(Vector3(x_top, 0, z), giro, ancho, huella, peralte, n, "concreto", CO_CLARO)
		# descanso que llega a la terraza
		var dx := signf(x_top - x_pie)
		var desc_x := x_top + dx * 1.6
		var desc_z := z_borde + lado * (ancho + 0.8) * 0.5
		k.caja(Vector3(desc_x, Y1 - 0.2, desc_z), Vector3(3.2, 0.4, ancho + 0.8), "concreto", CO_OSC, 2.0, true)
		k.col_caja(Vector3(desc_x, Y1 - 0.2, desc_z), Vector3(3.2, 0.4, ancho + 0.8), 0.0, true)
		# pretil inclinado de la escalera (lado de la calle): deja ver los escalones
		var x_fin := x_top + dx * 3.2
		var perfil := PackedVector2Array([Vector2(x_pie, 0.0), Vector2(x_fin, 0.0), Vector2(x_fin, Y1 + 1.1),
			Vector2(x_top, Y1 + 1.1), Vector2(x_pie, 1.1)])
		if dx < 0.0:
			perfil.reverse()
		var zp := z + lado * (ancho * 0.5 + 0.12) - 0.12
		k.extruir(perfil, Transform3D(Basis.IDENTITY, Vector3(0, 0, zp)), 0.25, "concreto", CO_OSC, 2.0)
		k.col_caja(Vector3((x_pie + x_top) * 0.5, Y1 * 0.5, z + lado * (ancho * 0.5 + 0.12)), Vector3(absf(x_top - x_pie), Y1, 0.25))


## Saliente largo del lado -z (z -54..-48, x 42..112): portal con losa volada
## sobre pilares (aproximado: franja de acceso y puestos).
func _portico_norte(k: KitMonumento) -> void:
	var x0 := 58.0
	var x1 := 98.0
	var z := N1[1] - 3.0
	k.caja(Vector3((x0 + x1) * 0.5, 5.2, z), Vector3(x1 - x0, 0.4, 6.0), "concreto", CO_CLARO, 2.0)
	var x := x0 + 2.0
	while x <= x1 - 1.9:
		k.caja(Vector3(x, 2.5, z - 2.4), Vector3(0.6, 5.0, 0.6), "concreto", CO_OSC, 2.0)
		k.col_caja(Vector3(x, 2.5, z - 2.4), Vector3(0.6, 5.0, 0.6))
		x += 6.0


## Fachadas: cortinas de locales y vidrio en planta baja, parteluces verticales
## de concreto y franja de vidrio en los niveles altos.
func _fachadas(k: KitMonumento) -> void:
	var caras := func(r: Array) -> Array:
		return [[Vector3(r[0], 0, r[1]), Vector3(r[2], 0, r[1]), Vector3.FORWARD],
			[Vector3(r[2], 0, r[1]), Vector3(r[2], 0, r[3]), Vector3.RIGHT],
			[Vector3(r[2], 0, r[3]), Vector3(r[0], 0, r[3]), Vector3.BACK],
			[Vector3(r[0], 0, r[3]), Vector3(r[0], 0, r[1]), Vector3.LEFT]]
	# planta baja: accesos (puertas) y franja de vidrio alta
	for c in caras.call(N1):
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var n: Vector3 = c[2]
		k.panel(a + n * 0.07, b + n * 0.07, 3.6, 5.2, n, "vidrio", Color(0.8, 0.85, 0.85), 2.5)
		k.fila_vanos(a, b, 1.7, n, 8.0, 5.0, 3.2, "puerta", Color(0.7, 0.68, 0.62))
	# nivel 2: parteluces verticales y vidrio detrás
	for c in caras.call(N2):
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var n: Vector3 = c[2]
		k.panel(a + n * 0.05, b + n * 0.05, Y1 + 0.6, Y2 - 0.8, n, "vidrio", Color(0.72, 0.78, 0.8), 2.5)
		var largo := (b - a).length()
		var d := (b - a) / largo
		var s := 3.0
		while s < largo - 1.0:
			var p := a + d * s + n * 0.35
			k.caja(Vector3(p.x, (Y1 + Y2) * 0.5, p.z), Vector3(absf(d.x) * 0.3 + absf(n.x) * 0.7, Y2 - Y1, absf(d.z) * 0.3 + absf(n.z) * 0.7),
				"concreto", CO_CLARO, 2.0)
			s += 3.0
	# nivel 3: franja corrida de ventanas
	for c in caras.call(N3):
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var n: Vector3 = c[2]
		k.panel(a + n * 0.05, b + n * 0.05, Y2 + 1.4, Y3 - 1.0, n, "vidrio", Color(0.72, 0.78, 0.8), 2.5)
