extends RefCounted
## Inmolación de Quetzalcóatl (Víctor Manuel Contreras, 1982), en Plaza Tapatía.
## Escultura de bronce estilizada: cinco piezas en espiral que suben hasta ~24 m
## (la central) sobre la fuente en cruz (huella OSM way 105867466).
##
## La escultura está sobre la LOSA de la Plaza Tapatía, encima de la Calzada
## Independencia y el Macrobús (estación San Juan de Dios), que pasan por abajo
## (OSM: ways 912522733/737 y 912522734/738, tunnel=yes, layer=-1). Datos de la
## losa en monumentos.json ("losa"): marco propio girado `giro` grados (x' a lo
## ancho, + = oriente; z' a lo largo de la Calzada, + = sur), piso a `alto_m`
## sobre el ancla; muros a los lados de la Calzada, columnas entre la Calzada
## poniente y el carril del Macrobús, pretiles y escalinatas al poniente (hacia
## el Degollado) y al oriente (hacia el Cabañas). Las vías de abajo las mete al
## mapa mapa/tunel_losa.py. Ver docs/monumentos.md («Plaza Tapatía sobre la Calzada»).

## Bronce con pátina café dorada (no verde): así se ve la escultura.
const BR := Color(0.46, 0.36, 0.22)
const BR_CLARO := Color(0.62, 0.5, 0.3)
## Cantera del piso y pretiles de la plaza; concreto del túnel.
const PISO := Color(1.0, 0.98, 0.95)
const CANTERA := Color(1.0, 0.95, 0.9)
const TUNEL := Color(0.66, 0.65, 0.62)
const PRETIL := 1.1         ## alto del pretil sobre el piso de la losa
const GRUESO_PRETIL := 0.35
const MURO := 0.8           ## grueso de los muros de los lados (bajo la losa)
const ABAJO := -1.5         ## los muros bajan hasta aquí (el terreno varía ±0.9 m)
const PERALTE := 0.16       ## escalón de la escalinata
const HUELLA_ESC := 0.32
const DESPEJE := 2.1        ## cabeza libre bajo la losa al bajar la escalera de la estación
const ALFARDA := 0.6        ## grueso de las alfardas (a cada lado de una escalera)

## Marco de la losa en el mundo (para leer el relieve: el piso bajo la losa no es plano)
var _ancla := Vector2.ZERO
var _h0 := 0.0
var _giro := 0.0
## Casilla y color de los muros, pilastras y trabes ("muro" en los datos)
var _cas_muro := "cantera_rosa"
var _col_muro := CANTERA


func construir(k: KitMonumento) -> void:
	var l: Dictionary = k.datos.get("losa", {})
	var alto := float(l.get("alto_m", 0.0))
	if not l.is_empty():
		k.con(KitMonumento.giro_y(float(l["giro"])), func() -> void: _losa(k, l))
	# la escultura y su fuente, sobre el piso de la losa
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, alto, 0)), func() -> void: _inmolacion(k))


func _inmolacion(k: KitMonumento) -> void:
	var fuente := k.huella(0)
	if fuente.size() >= 3:
		k.prisma(fuente, -0.5, 0.45, "liso", KitMonumento.CANTERA_GRIS, 2.0, "agua")
		k.col_muros(fuente, 0.0, 0.6)
	k.cilindro(Vector3.ZERO, 3.4, 2.9, 0.0, 1.6, 16, "sillar", KitMonumento.CANTERA_GRIS, 2.0)
	k.col_cilindro(Vector3.ZERO, 3.4, 1.6)
	# pieza central: la más alta (~25 m), una flama torcida que se cierra arriba
	_flama(k, Vector3(0, 1.6, 0), 23.5, 0.0, 2.5, 0.7, 0.0, 0.0)
	# cuatro piezas alrededor, más bajas, que suben girando y se abren hacia
	# afuera en la punta (lenguas de fuego / serpiente emplumada)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var h := 15.0 + 2.5 * float(i % 2)
		_flama(k, Vector3(cos(a) * 4.4, 0.6, sin(a) * 4.4), h, a, 2.0, 0.85, 3.8, 1.0)


# ------------------------------------------------------------------ losa

## Todo en el marco de la losa (x' a lo ancho, z' a lo largo, y = 0 el ancla).
func _losa(k: KitMonumento, l: Dictionary) -> void:
	var x0 := float(l["x0"])
	var x1 := float(l["x1"])
	var z0 := float(l["z0"])
	var z1 := float(l["z1"])
	var alto := float(l["alto_m"])
	var grueso := float(l.get("grueso_m", 0.9))
	var abre := float(l.get("escalinata_ancho_m", 12.0)) * 0.5
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var ancho := x1 - x0
	var largo := z1 - z0
	_ancla = Vector2(float(k.datos.get("x", 0.0)), float(k.datos.get("z", 0.0)))
	_giro = deg_to_rad(float(k.datos.get("rot", 0.0)) + float(l["giro"]))
	_h0 = Relieve.altura(_ancla.x, _ancla.y)
	var muro: Dictionary = l.get("muro", {})
	_cas_muro = str(muro.get("casilla", "cantera_rosa"))
	_col_muro = _color(muro.get("color", []), CANTERA)
	# escaleras de la estación del Macrobús: huecos en la losa y cortes del pretil norte
	var escaleras := _escaleras_estacion(l, alto, grueso, z0)
	var huecos: Array[Rect2] = []
	var cortes_norte: Array = []  # [x desde, x hasta] sin pretil en la boca norte
	if not k.lejos:
		for e: Dictionary in escaleras:
			if e.has("hueco"):
				huecos.append(e["hueco"])
			else:
				cortes_norte.append([e["x"] - e["medio"], e["x"] + e["medio"]])
	# losa: piso de cantera arriba, concreto abajo (el techo del túnel), en trozos alrededor de los huecos
	for r: Rect2 in _partir(Rect2(x0, z0, ancho, largo), huecos):
		var c_r := Vector3(r.get_center().x, alto - grueso * 0.5, r.get_center().y)
		k.caja(c_r, Vector3(r.size.x, grueso, r.size.y), "concreto", TUNEL, 3.0, true, "cantera_gris_piso")
		k.col_caja(c_r, Vector3(r.size.x, grueso, r.size.y))
	# trabe de borde en las bocas del túnel (norte y sur) y su cornisa
	for z: float in [z0 + 0.3, z1 - 0.3]:
		k.caja(Vector3(cx, alto - grueso - 0.35, z), Vector3(ancho, 0.7, 0.6), _cas_muro, _col_muro, 2.0, true)
		k.col_caja(Vector3(cx, alto - grueso - 0.35, z), Vector3(ancho, 0.7, 0.6))
		if not k.lejos:
			k.caja(Vector3(cx, alto - 0.12, z + (-0.25 if z < cz else 0.25)), Vector3(ancho + 0.3, 0.24, 0.5),
				_cas_muro, _col_muro.darkened(0.06), 2.0, true)
	# muros a los lados de la Calzada: del piso del túnel al de la losa
	var h_muro := alto - grueso - ABAJO
	for lado: float in [-1.0, 1.0]:
		var x := (x0 + MURO * 0.5) if lado < 0.0 else (x1 - MURO * 0.5)
		k.caja(Vector3(x, ABAJO + h_muro * 0.5, cz), Vector3(MURO, h_muro, largo), _cas_muro, _col_muro, 2.5)
		k.col_caja(Vector3(x, ABAJO + h_muro * 0.5, cz), Vector3(MURO, h_muro, largo))
		if not k.lejos:
			# guardapolvo de concreto del lado del túnel y pilastras del lado de la plaza
			var adentro := x - lado * (MURO * 0.5 + 0.05)
			k.caja(Vector3(adentro, ABAJO + 1.25, cz), Vector3(0.1, 2.5, largo - 0.2), "concreto", TUNEL.darkened(0.15), 2.0)
			var afuera := x + lado * (MURO * 0.5 + 0.15)
			var z := z0 + 4.0
			while z < z1 - 3.0:
				if absf(z) > abre + 1.5:
					k.caja(Vector3(afuera, ABAJO + h_muro * 0.5, z), Vector3(0.3, h_muro, 0.9), _cas_muro,
						_col_muro.darkened(0.08), 2.0)
				z += 8.0
	# columnas entre la Calzada poniente y el carril del Macrobús (en OSM hay
	# 0.6–2.7 m entre sus orillas; x' de la línea media, según z')
	var h_col := alto - grueso - ABAJO
	var z_col := z0 + 6.0
	while z_col < z1 - 2.0:
		var x_col := lerpf(-6.57, -6.2, clampf((z_col + 36.0) / 90.0, 0.0, 1.0))
		var c_col := Vector3(x_col, ABAJO + h_col * 0.5, z_col)
		k.caja(c_col, Vector3(0.5, h_col, 0.5), "concreto", TUNEL, 2.0)
		k.col_caja(c_col, Vector3(0.5, h_col, 0.5))
		z_col += 12.0
	# pretiles: completos en las bocas; en los lados, con el hueco de la escalinata
	var yp := alto + PRETIL * 0.5
	for tramo: Array in _restar([x0, x1], cortes_norte):
		_pretil(k, Vector3((tramo[0] + tramo[1]) * 0.5, yp, z0 + GRUESO_PRETIL * 0.5),
			Vector3(tramo[1] - tramo[0], PRETIL, GRUESO_PRETIL))
	_pretil(k, Vector3(cx, yp, z1 - GRUESO_PRETIL * 0.5), Vector3(ancho, PRETIL, GRUESO_PRETIL))
	# barandal alrededor de cada hueco (se entra a la escalera por el lado sur, +z')
	for h: Rect2 in huecos:
		var g := GRUESO_PRETIL
		for xb: float in [h.position.x - g * 0.5, h.end.x + g * 0.5]:
			_pretil(k, Vector3(xb, yp, (h.position.y - g + h.end.y) * 0.5), Vector3(g, PRETIL, h.size.y + g))
		_pretil(k, Vector3(h.get_center().x, yp, h.position.y - g * 0.5), Vector3(h.size.x, PRETIL, g))
	if not k.lejos:
		for e: Dictionary in escaleras:
			_escalinata(k, Vector3(e["x"], e["y_pie"], e["z_arriba"]), 0.0, e["ancho"], alto)
		_banquetas(k, l.get("banquetas", {}))
	for x: float in [x0 + GRUESO_PRETIL * 0.5, x1 - GRUESO_PRETIL * 0.5]:
		var l1 := -abre - z0
		var l2 := z1 - abre
		_pretil(k, Vector3(x, yp, z0 + l1 * 0.5), Vector3(GRUESO_PRETIL, PRETIL, l1))
		_pretil(k, Vector3(x, yp, z1 - l2 * 0.5), Vector3(GRUESO_PRETIL, PRETIL, l2))
	# escalinatas: poniente (baja hacia -x') y oriente (hacia +x')
	_escalinata(k, Vector3(x0, float(l.get("pie_poniente_m", 0.0)), 0.0), 90.0, abre * 2.0, alto)
	_escalinata(k, Vector3(x1, float(l.get("pie_oriente_m", 0.0)), 0.0), -90.0, abre * 2.0, alto)
	# bancas de cantera sobre la losa, junto a los pretiles
	if not k.lejos:
		for z: float in [-30.0, -22.0, 22.0, 30.0, 38.0]:
			for x: float in [x0 + 2.0, x1 - 2.0]:
				k.caja(Vector3(x, alto + 0.23, z), Vector3(0.6, 0.46, 3.0), "cantera_rosa", CANTERA, 2.0)
				k.col_caja(Vector3(x, alto + 0.23, z), Vector3(0.6, 0.46, 3.0))


## Altura del terreno en (x', z') del marco de la losa, relativa al ancla (el
## monumento se asienta en el terreno del ancla). 0 si no hay relieve.
func _h(x: float, z: float) -> float:
	var w := Basis(Vector3.UP, _giro) * Vector3(x, 0.0, z)
	return Relieve.altura(_ancla.x + w.x, _ancla.y + w.z) - _h0


static func _color(a: Variant, si_no: Color) -> Color:
	if a is Array and (a as Array).size() >= 3:
		return Color(float(a[0]), float(a[1]), float(a[2]))
	return si_no


## Escaleras de la losa a la estación del Macrobús ("escaleras_estacion"): suben
## hacia +z'. Con "pie_z" el pie está abajo, en el camellón, y arriba se abre un
## hueco en la losa (desde donde ya hay DESPEJE de cabeza hasta la orilla de
## arriba); con "arriba_z" (la orilla norte) bajan por fuera de la losa.
## Devuelve [{x, ancho, medio, y_pie, z_pie, z_arriba, [hueco: Rect2]}].
func _escaleras_estacion(l: Dictionary, alto: float, grueso: float, z0: float) -> Array:
	var datos: Dictionary = l.get("escaleras_estacion", {})
	var ancho := float(datos.get("ancho_m", 2.4))
	var out := []
	for e: Dictionary in datos.get("lista", []):
		var x := float(e["x"])
		var sobre := float(e.get("pie_sobre_m", 0.0))
		var r := {"x": x, "ancho": ancho, "medio": ancho * 0.5 + ALFARDA}
		if e.has("pie_z"):
			var zp := float(e["pie_z"])
			var y_pie := _h(x, zp) + sobre
			var largo := HUELLA_ESC * maxi(4, roundi((alto - y_pie) / PERALTE))
			var za := zp + largo
			# desde aquí la escalera ya va DESPEJE abajo del plafón: ahí empieza el hueco
			var t := clampf((alto - grueso - DESPEJE - y_pie) / (alto - y_pie), 0.0, 1.0)
			var zh := zp + largo * t
			r.merge({"y_pie": y_pie, "z_pie": zp, "z_arriba": za,
				"hueco": Rect2(x - r["medio"], zh, r["medio"] * 2.0, za - zh)})
		else:
			var za := float(e.get("arriba_z", z0))
			var y_pie := sobre
			var zp := za
			for i in 3:  # el pie depende del terreno donde cae, y viceversa
				zp = za - HUELLA_ESC * maxi(4, roundi((alto - y_pie) / PERALTE))
				y_pie = _h(x, zp) + sobre
			r.merge({"y_pie": y_pie, "z_pie": zp, "z_arriba": za})
		out.append(r)
	return out


## Parte el rectángulo r en rectángulos que no tocan los huecos.
static func _partir(r: Rect2, huecos: Array[Rect2]) -> Array[Rect2]:
	var trozos: Array[Rect2] = [r]
	for h in huecos:
		var nuevos: Array[Rect2] = []
		for t in trozos:
			var i := t.intersection(h)
			if i.size.x <= 0.0 or i.size.y <= 0.0:
				nuevos.append(t)
				continue
			# norte y sur del hueco (todo lo ancho), luego poniente y oriente (lo largo del hueco)
			if i.position.y > t.position.y:
				nuevos.append(Rect2(t.position.x, t.position.y, t.size.x, i.position.y - t.position.y))
			if i.end.y < t.end.y:
				nuevos.append(Rect2(t.position.x, i.end.y, t.size.x, t.end.y - i.end.y))
			if i.position.x > t.position.x:
				nuevos.append(Rect2(t.position.x, i.position.y, i.position.x - t.position.x, i.size.y))
			if i.end.x < t.end.x:
				nuevos.append(Rect2(i.end.x, i.position.y, t.end.x - i.end.x, i.size.y))
		trozos = nuevos
	return trozos


## El intervalo [a, b] menos los cortes [[c0, c1], …] (ordenados o no).
static func _restar(ab: Array, cortes: Array) -> Array:
	var out := [ab]
	for c: Array in cortes:
		var sig := []
		for t: Array in out:
			if c[1] <= t[0] or c[0] >= t[1]:
				sig.append(t)
				continue
			if c[0] > t[0]:
				sig.append([t[0], c[0]])
			if c[1] < t[1]:
				sig.append([c[1], t[1]])
		out = sig
	return out


## Banquetas y camellones bajo la losa ("banquetas"): franjas de `alto_m` sobre
## el terreno (que bajo la losa sube y baja), con guarnición a los lados y en
## las puntas, partidas cada ~8 m para seguir el relieve; colisión por trozo.
func _banquetas(k: KitMonumento, b: Dictionary) -> void:
	if b.is_empty():
		return
	var alto := float(b.get("alto_m", 0.18))
	var cas := k.casilla(str(b.get("casilla", "concreto")))
	var cas_g := k.casilla("liso")
	var col := _color(b.get("color", []), KitMonumento.CONCRETO)
	var col_g := _color(b.get("guarnicion", []), KitMonumento.CONCRETO.lightened(0.1))
	for f: Dictionary in b.get("franjas", []):
		var za := float(f["z"][0])
		var zb := float(f["z"][1])
		var n := maxi(1, ceili((zb - za) / 8.0))
		var orilla := func(t: float, i: int) -> Vector2:
			return Vector2(lerpf(float(f["a"][i]), float(f["b"][i]), t), lerpf(za, zb, t))
		for s in n:
			var t0 := float(s) / n
			var t1 := float(s + 1) / n
			var p := [orilla.call(t0, 0), orilla.call(t0, 1), orilla.call(t1, 1), orilla.call(t1, 0)]
			var arriba := []
			var abajo := []
			for q: Vector2 in p:
				var hq := _h(q.x, q.y)
				arriba.append(Vector3(q.x, hq + alto, q.y))
				abajo.append(Vector3(q.x, hq - 0.3, q.y))
			k.quad(arriba[0], arriba[1], arriba[2], arriba[3], Vector3.UP, Vector2(p[0].x, p[0].y) / 2.0,
				Vector2(p[1].x, p[1].y) / 2.0, Vector2(p[2].x, p[2].y) / 2.0, Vector2(p[3].x, p[3].y) / 2.0, cas, col)
			# guarniciones a lo largo (poniente: 3-0, oriente: 1-2) y en las puntas
			var caras := [[3, 0, Vector3.LEFT], [1, 2, Vector3.RIGHT]]
			if s == 0:
				caras.append([0, 1, Vector3.FORWARD])
			if s == n - 1:
				caras.append([2, 3, Vector3.BACK])
			for c: Array in caras:
				var i: int = c[0]
				var j: int = c[1]
				var lu := Vector2(p[i]).distance_to(p[j]) / 2.0
				k.quad(abajo[i], abajo[j], arriba[j], arriba[i], c[2], Vector2(0, 0.25), Vector2(lu, 0.25),
					Vector2(lu, 0), Vector2(0, 0), cas_g, col_g)
			var y_min: float = minf(minf(abajo[0].y, abajo[1].y), minf(abajo[2].y, abajo[3].y))
			var y_max: float = maxf(maxf(arriba[0].y, arriba[1].y), maxf(arriba[2].y, arriba[3].y))
			var ancho_m: float = ((p[1].x - p[0].x) + (p[2].x - p[3].x)) * 0.5
			var centro: Vector2 = (Vector2(p[0]) + Vector2(p[1]) + Vector2(p[2]) + Vector2(p[3])) * 0.25
			# la tapa de la colisión va a la altura media de arriba (el relieve bajo un trozo varía cm)
			var y_top: float = (arriba[0].y + arriba[1].y + arriba[2].y + arriba[3].y) * 0.25
			k.col_caja(Vector3(centro.x, (y_min + y_top) * 0.5, centro.y), Vector3(ancho_m, y_top - y_min, p[2].y - p[1].y))
			if y_max - y_top > 0.3:
				push_warning("quetzalcoatl: banqueta con desnivel de %.2f m en un trozo" % (y_max - y_top))


func _pretil(k: KitMonumento, c: Vector3, t: Vector3) -> void:
	k.caja(c, t, "cantera_rosa", CANTERA, 2.0)
	k.col_caja(c, t)
	if not k.lejos:
		k.caja(c + Vector3(0, t.y * 0.5 + 0.04, 0), Vector3(t.x + 0.1, 0.08, t.z + 0.1), "cantera_rosa",
			CANTERA.lightened(0.08), 2.0)


## Escalinata que sube del pie (`pie`: orilla de la losa en planta, y = terreno
## al pie) al piso de la losa; `giro` = hacia dónde baja (90 = -x'). Con zoclo
## de un metro abajo (el terreno no es plano) y alfardas con colisión.
func _escalinata(k: KitMonumento, pie: Vector3, giro: float, ancho: float, alto: float) -> void:
	var sube := alto - pie.y
	var n_fino := maxi(4, roundi(sube / PERALTE))
	var largo := HUELLA_ESC * n_fino
	var n := maxi(4, n_fino / 6) if k.lejos else n_fino
	var huella := largo / n
	var peralte := sube / n
	k.escalones(pie, giro, ancho, huella, peralte, n, "cantera_gris_piso", PISO)
	k.con(KitMonumento.giro_y(giro, pie), func() -> void:
		k.caja(Vector3(0, -0.5, -largo * 0.5), Vector3(ancho + 1.2, 1.0, largo), "cantera_rosa", CANTERA, 2.0)
		for lado: float in [-1.0, 1.0]:
			var x := lado * (ancho * 0.5 + 0.3)
			_alfarda(k, Vector3(x, 0.0, -largo), Vector3(x, sube, 0.0), 0.6, 0.9)
	)


## Murete inclinado de a (pie) a b (arriba), de `grueso` y `sobre` m arriba de la
## línea a-b; por abajo llega a y = -1. Colisión: una caja inclinada.
func _alfarda(k: KitMonumento, a: Vector3, b: Vector3, grueso: float, sobre: float) -> void:
	var cas := k.casilla("cantera_rosa")
	var g := grueso * 0.5
	var col := CANTERA.darkened(0.04)
	var ta := a + Vector3.UP * sobre
	var tb := b + Vector3.UP * sobre
	var fa := Vector3(a.x, -1.0, a.z)
	var fb := Vector3(b.x, -1.0, b.z)
	for s: float in [-1.0, 1.0]:
		var o := Vector3(s * g, 0, 0)
		k.quad(fa + o, fb + o, tb + o, ta + o, Vector3(s, 0, 0), Vector2(a.z / 2.0, 0.5), Vector2(b.z / 2.0, 0.5),
			Vector2(b.z / 2.0, -tb.y / 2.0), Vector2(a.z / 2.0, -ta.y / 2.0), cas, col)
	var n := (tb - ta).cross(Vector3.RIGHT).normalized()
	if n.y < 0.0:
		n = -n
	var lt := (tb - ta).length() / 2.0
	k.quad(ta + Vector3(-g, 0, 0), ta + Vector3(g, 0, 0), tb + Vector3(g, 0, 0), tb + Vector3(-g, 0, 0), n,
		Vector2(0, 0), Vector2(grueso / 2.0, 0), Vector2(grueso / 2.0, lt), Vector2(0, lt), cas, col.lightened(0.06))
	k.quad(fa + Vector3(g, 0, 0), fa + Vector3(-g, 0, 0), ta + Vector3(-g, 0, 0), ta + Vector3(g, 0, 0), Vector3(0, 0, -1),
		Vector2(0, 0.5), Vector2(grueso / 2.0, 0.5), Vector2(grueso / 2.0, -ta.y / 2.0), Vector2(0, -ta.y / 2.0), cas, col)
	# colisión: caja a lo largo de la diagonal (su eje z local sobre a→b)
	var d := b - a
	var medio := (a + b) * 0.5 + Vector3.UP * (sobre - 0.3) * 0.5
	k.col_caja_xf(Transform3D(Basis(Vector3.RIGHT, -atan2(d.y, d.z)), medio), Vector3(grueso, sobre + 0.3, d.length()))


## Una pieza: listón ancho y delgado (aplanado) que sube girando ~3/4 de vuelta
## sobre sí mismo y se adelgaza a punta. `abre` = cuánto se va hacia afuera
## (dirección `giro`) en la parte alta.
func _flama(k: KitMonumento, base: Vector3, h: float, giro: float, ancho: float, vueltas: float, abre: float,
		torsion: float) -> void:
	var n := 10 if k.lejos else 28
	var afuera := Vector3(cos(giro), 0, sin(giro))
	var lado := Vector3(-afuera.z, 0, afuera.x)
	for cara in 2:
		# dos listones cruzados dan volumen sin verse como tubo
		var camino := []
		var radios := []
		for i in n + 1:
			var t := float(i) / n
			var curva := afuera * abre * t * t + lado * sin(t * PI * vueltas * 2.0 + torsion) * ancho * 0.35 * t
			camino.append(base + Vector3(0, h * t, 0) + curva)
			radios.append(lerpf(ancho * 0.5, 0.05, pow(t, 1.3)))
		_liston(k, camino, radios, giro + PI * 0.5 * cara, vueltas, BR if cara == 0 else BR_CLARO)
	if not k.lejos:
		k.esfera(base + Vector3(0, h * 0.02, 0), ancho * 0.55, 8, "bronce", BR)


## Listón: sección plana (ancho = radio*2, grueso 0.25) que rota sobre el camino.
func _liston(k: KitMonumento, camino: Array, radios: Array, giro0: float, vueltas: float, col: Color) -> void:
	var n := camino.size() - 1
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var a0 := giro0 + TAU * vueltas * t0
		var a1 := giro0 + TAU * vueltas * t1
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var g0 := Vector3(-d0.z, 0, d0.x) * 0.14
		var g1 := Vector3(-d1.z, 0, d1.x) * 0.14
		var p0: Vector3 = camino[i]
		var p1: Vector3 = camino[i + 1]
		var r0: float = radios[i]
		var r1: float = radios[i + 1]
		# dos caras anchas y dos cantos
		for s: float in [1.0, -1.0]:
			var a := p0 - d0 * r0 + g0 * s
			var b := p0 + d0 * r0 + g0 * s
			var c := p1 + d1 * r1 + g1 * s
			var d := p1 - d1 * r1 + g1 * s
			var nrm := (g0 * s).normalized()
			if s > 0:
				k.quad(a, b, c, d, nrm, Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1), k.casilla("bronce"), col)
			else:
				k.quad(b, a, d, c, nrm, Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1), k.casilla("bronce"), col)
		for s: float in [1.0, -1.0]:
			var e0 := p0 + d0 * r0 * s
			var e1 := p1 + d1 * r1 * s
			k.quad(e0 - g0, e0 + g0, e1 + g1, e1 - g1, (d0 * s).normalized(), Vector2(0, t0), Vector2(0.1, t0),
				Vector2(0.1, t1), Vector2(0, t1), k.casilla("bronce"), col.darkened(0.1))
