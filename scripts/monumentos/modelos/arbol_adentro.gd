extends RefCounted
## «Árbol adentro», José Fors (con Gilberto Ortega), develada el 15 de diciembre
## de 2017 en el Paseo Alcalde, a una cuadra al norte de la Rotonda (OSM node
## 13657108549: artist_name=José Fors, material=bronze, year 2017). Inspirada en
## el poema de Octavio Paz «Creció en mi frente un árbol».
## Una cabeza humana de bronce cortada a la altura de la frente, con los ojos
## cerrados, hundida en el piso hasta el labio, y un roble que le crece adentro.
## Medidas (en.wikipedia «Árbol adentro»; Commons «Árbol adentro.jpg»): 4–5 m de
## alto sin el árbol, 4 a 8 t; ~5 m de ancho (proporción de las fotos). Pátina
## verde azulada; la punta de la nariz y el labio, pulidos (dorados) de tanto
## tocarlos. Por detrás, una escalerita para asomarse arriba; los niños se meten
## en las orejas.
## Hacia dónde mira: al SUR (+z, hacia la Rotonda y la Catedral). Evidencia: en la
## foto de Commons tomada el 9 de enero a las 14:28 la cara está al sol (sol al
## sur-suroeste) y al fondo, detrás de la cabeza, sale una torre de cantera gris
## sobre el eje de Alcalde (el Santuario de Guadalupe, al norte).

const PATINA := Color(0.3, 0.52, 0.47)
const PATINA_OSCURA := Color(0.16, 0.3, 0.28)
const ORO := Color(0.86, 0.66, 0.3)
const TIERRA := Color(0.3, 0.22, 0.15)
const TRONCO := Color(0.36, 0.3, 0.24)
const HOJA := Color(0.33, 0.42, 0.22)

const H := 4.1  # alto de la cabeza sobre el piso (corte de la frente)
const W := 2.55  # medio ancho (x), sin orejas
const D := 2.3  # medio fondo (z)
const ABAJO := -0.6  # la cabeza sigue bajo el piso (el relieve no es plano)
const GROSOR := 0.2  # pared de bronce en el corte


func construir(k: KitMonumento) -> void:
	var nt := 20 if k.lejos else 72
	var ny := 6 if k.lejos else 30
	_cascaron(k, nt, ny)
	k.col_cilindro(Vector3(0, ABAJO, 0), 2.55, H - ABAJO)
	# orejas (grandes: los niños se meten en ellas)
	for sx: float in [-1.0, 1.0]:
		var c := Vector3(sx * (W + 0.05), 1.45, 0.25)
		k.con(Transform3D(Basis.from_scale(Vector3(0.42, 1.0, 0.62)), c), func() -> void:
			k.esfera(Vector3.ZERO, 1.0, 10, "bronce", PATINA)
		)
		if not k.lejos:
			# concha de la oreja, más oscura
			k.con(Transform3D(Basis.from_scale(Vector3(0.2, 0.72, 0.4)), c + Vector3(sx * 0.28, 0.05, 0.05)), func() -> void:
				k.esfera(Vector3.ZERO, 1.0, 8, "bronce", PATINA_OSCURA)
			)
	# tierra adentro y el roble
	var pol := _anillo(nt, -GROSOR)
	k.tapa_plana(pol, H - 0.35, "pasto", TIERRA, 2.0)
	_roble(k)
	if k.lejos:
		return
	# línea de los párpados cerrados y las cejas (tubos finos sobre la cara)
	for sx: float in [-1.0, 1.0]:
		var lid := []
		var ceja := []
		for i in 7:
			var t := float(i) / 6.0
			var x := sx * (0.5 + 1.25 * t)
			lid.append(_punto(x, 2.02 - 0.12 * sin(t * PI) + 0.06 * t, 0.03))
			ceja.append(_punto(x, 2.72 + 0.1 * sin(t * PI) - 0.1 * t, 0.06))
		k.tubo(lid, [0.035, 0.04, 0.045, 0.045, 0.045, 0.04, 0.03], 4, "bronce", PATINA_OSCURA.darkened(0.3))
		k.tubo(ceja, [0.06, 0.11, 0.13, 0.13, 0.12, 0.1, 0.06], 5, "bronce", PATINA.darkened(0.1))
	# fosas nasales
	for sx: float in [-1.0, 1.0]:
		k.esfera(_punto(sx * 0.3, 0.3, -0.08), 0.15, 6, "bronce", Color(0.2, 0.13, 0.06))
	# escalerita por detrás (al norte) para asomarse al árbol
	k.escalones(Vector3(0.9, 0.0, -D + 0.15), 0.0, 0.9, 0.28, 0.27, 14, "metal", Color(0.38, 0.39, 0.37))


## Superficie de la cabeza: radio base (superelipse) + rasgos de la cara (que
## mira a +z). Pared exterior, borde del corte y pared interior.
func _cascaron(k: KitMonumento, nt: int, ny: int) -> void:
	var cas := k.casilla("bronce")
	var ext := []  # [iy][it] = Vector3
	for iy in ny + 1:
		var y := ABAJO + (H - ABAJO) * iy / ny
		var fila := []
		for it in nt:
			var th := TAU * it / nt
			fila.append(_superficie(th, y, k.lejos))
		ext.append(fila)
	for iy in ny:
		for it in nt:
			var j := (it + 1) % nt
			var a: Vector3 = ext[iy][it]
			var b: Vector3 = ext[iy][j]
			var c: Vector3 = ext[iy + 1][j]
			var d: Vector3 = ext[iy + 1][it]
			var na := _normal(ext, iy, it, nt, ny)
			var nb := _normal(ext, iy, j, nt, ny)
			var nc := _normal(ext, iy + 1, j, nt, ny)
			var nd := _normal(ext, iy + 1, it, nt, ny)
			var uva := Vector2(it * 0.25, -a.y * 0.6)
			var uvb := Vector2((it + 1) * 0.25, -b.y * 0.6)
			var uvc := Vector2((it + 1) * 0.25, -c.y * 0.6)
			var uvd := Vector2(it * 0.25, -d.y * 0.6)
			k.tri([a, b, c], [na, nb, nc], [uva, uvb, uvc], cas, _color((a + b + c) / 3.0))
			k.tri([a, c, d], [na, nc, nd], [uva, uvc, uvd], cas, _color((a + c + d) / 3.0))
	# borde del corte y pared interior (oscura)
	var arriba: Array = ext[ny]
	var adentro := _anillo(nt, -GROSOR)
	var yi := H - 0.35
	for it in nt:
		var j := (it + 1) % nt
		var a: Vector3 = arriba[it]
		var b: Vector3 = arriba[j]
		var ia := Vector3(adentro[it].x, H, adentro[it].y)
		var ib := Vector3(adentro[j].x, H, adentro[j].y)
		k.quad(a, b, ib, ia, Vector3.UP, Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.2), Vector2(0, 0.2), cas, PATINA.lightened(0.1))
		var n := Vector3(-ia.x, 0, -ia.z).normalized()
		k.quad(ia, ib, Vector3(ib.x, yi, ib.z), Vector3(ia.x, yi, ia.z), n, Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.3),
			Vector2(0, 0.3), cas, PATINA_OSCURA)


## Punto de la superficie exterior en el ángulo th (0 = +z, la cara) y alto y.
func _superficie(th: float, y: float, lejos: bool) -> Vector3:
	var s := sin(th)
	var c := cos(th)
	var e := 2.6  # superelipse: frente y nuca algo planos
	var r := pow(pow(absf(s) / W, e) + pow(absf(c) / D, e), -1.0 / e)
	# la cabeza se ensancha un poco hacia la frente y se angosta hacia la quijada
	var t := clampf((y - ABAJO) / (H - ABAJO), 0.0, 1.0)
	r *= 0.86 + 0.16 * sqrt(t)
	var p := Vector3(s * r, y, c * r)
	if not lejos and c > 0.0:
		p.z += _relieve_cara(p.x, y) * smoothstep(0.0, 0.55, c)
	elif lejos and c > 0.0:
		# nariz sola, para la silueta
		p.z += 0.8 * maxf(0.0, 1.0 - (y - 0.2) / 2.0) * exp(-pow(p.x / 0.5, 2.0)) * float(y > -0.1 and y < 2.2)
	return p


## Lo que sale de la cara (en z) en el punto (x, y) de la cara.
func _relieve_cara(x: float, y: float) -> float:
	var z := 0.0
	# nariz: ancha y salida abajo, puente fino arriba
	if y > 0.15 and y < 2.35:
		var u := (y - 0.15) / 2.2  # 0 abajo, 1 arriba
		var sale := 0.3 + 0.95 * pow(1.0 - u, 0.9)
		var ancho := 0.28 + 0.42 * pow(1.0 - u, 1.6)
		z += sale * exp(-pow(absf(x) / ancho, 3.0)) * smoothstep(0.12, 0.5, y) * (1.0 - smoothstep(1.9, 2.35, y))
	# aletas de la nariz
	for sx: float in [-1.0, 1.0]:
		z += 0.45 * exp(-pow((x - sx * 0.5) / 0.28, 2.0) - pow((y - 0.55) / 0.3, 2.0))
	# labio de arriba (lo de abajo está bajo el piso)
	z += 0.38 * exp(-pow(x / 1.0, 2.0) - pow((y - 0.05) / 0.3, 2.0))
	# mejillas
	for sx: float in [-1.0, 1.0]:
		z += 0.22 * exp(-pow((x - sx * 1.35) / 0.75, 2.0) - pow((y - 1.05) / 0.7, 2.0))
		# párpados cerrados (abultados) y la cuenca arriba
		z += 0.26 * exp(-pow((x - sx * 1.12) / 0.62, 2.0) - pow((y - 2.05) / 0.3, 2.0))
		z -= 0.12 * exp(-pow((x - sx * 1.12) / 0.7, 2.0) - pow((y - 2.4) / 0.15, 2.0))
		# arco de la ceja
		z += 0.2 * exp(-pow((x - sx * 1.15) / 0.85, 2.0) - pow((y - 2.72) / 0.22, 2.0))
	# entrecejo hundido
	z -= 0.08 * exp(-pow(x / 0.3, 2.0) - pow((y - 2.55) / 0.3, 2.0))
	return z


func _normal(ext: Array, iy: int, it: int, nt: int, ny: int) -> Vector3:
	var p: Vector3 = ext[iy][it]
	var dx: Vector3 = ext[iy][(it + 1) % nt] - ext[iy][(it - 1 + nt) % nt]
	var dy: Vector3 = ext[mini(iy + 1, ny)][it] - ext[maxi(iy - 1, 0)][it]
	var n := dy.cross(dx).normalized()
	if n.dot(Vector3(p.x, 0, p.z)) < 0.0:
		n = -n
	return n


## Nariz y labio pulidos (dorados); el resto, pátina con vetas por la altura.
func _color(p: Vector3) -> Color:
	if p.z > 2.0:
		var nariz := p.y > 0.15 and p.y < 1.1 and p.z > 2.9
		var labio := p.y < 0.2 and p.y > -0.25 and absf(p.x) < 0.6 and p.z > 2.25
		if nariz or labio:
			return ORO
	var v := 0.05 * sin(p.x * 3.1 + p.y * 1.7) + 0.04 * sin(p.z * 4.3 - p.y * 2.9)
	return PATINA.lightened(v) if v > 0.0 else PATINA.darkened(-v)


## Anillo horizontal del corte (superelipse sin rasgos), metido `dentro` metros.
func _anillo(nt: int, dentro: float) -> PackedVector2Array:
	var pol := PackedVector2Array()
	var e := 2.6
	for it in nt:
		var th := TAU * it / nt
		var q := Vector2(sin(th), cos(th))
		var r := pow(pow(absf(q.x) / W, e) + pow(absf(q.y) / D, e), -1.0 / e) * 1.02
		pol.append(q * (r + dentro))
	return pol


## Punto de la cara en (x, y), salido `fuera` metros (para tubos sobre la cara).
func _punto(x: float, y: float, fuera: float) -> Vector3:
	var a := -PI * 0.5
	var b := PI * 0.5
	for i in 24:
		var m := (a + b) * 0.5
		if _superficie(m, y, false).x < x:
			a = m
		else:
			b = m
	var p := _superficie((a + b) * 0.5, y, false)
	return p + Vector3(0, 0, fuera)


## El roble que crece adentro: tronco que sale del corte y copa ancha e
## irregular (~12 m sobre el piso, como en las fotos).
func _roble(k: KitMonumento) -> void:
	var base := Vector3(0.15, H - 0.4, -0.2)
	k.cilindro(base, 0.32, 0.22, 0.0, 4.6, 7, "liso", TRONCO, 1.0, false)
	if not k.lejos:
		for r in 3:
			var a := TAU * r / 3.0 + 0.6
			var p0 := base + Vector3(0, 3.6, 0)
			k.barra(p0, p0 + Vector3(cos(a) * 1.6, 2.0, sin(a) * 1.6), 0.12, 5, "liso", TRONCO)
	var copas := [[Vector3(0.2, H + 6.2, -0.1), 3.0, 3.4], [Vector3(-1.4, H + 5.0, 0.6), 2.0, 2.4],
		[Vector3(1.6, H + 5.4, -0.8), 2.1, 2.6], [Vector3(0.0, H + 8.4, 0.3), 2.0, 2.2]]
	for cp: Array in copas:
		var c: Vector3 = cp[0]
		var rr: float = cp[1]
		var hh: float = cp[2]
		k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
			k.torno([Vector2(0.2, -hh * 0.5), Vector2(rr * 0.85, -hh * 0.3), Vector2(rr, 0.05),
				Vector2(rr * 0.7, hh * 0.35), Vector2(0.0, hh * 0.5)], 7, "liso", HOJA.lightened(0.04 * rr), 2.0, 0.3, false)
		)
	k.col_cilindro(base, 0.32, 4.0)
