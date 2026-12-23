class_name TemploGenerico
extends RefCounted
## Templo paramétrico para los templos de OSM sin modelo propio
## (mapa/monumentos/templos.json, ver mapa/monumentos/templos_osm.py).
## Marco local: nave a lo largo de z, centrada; FACHADA en z = -largo/2 mirando
## a -z (la convención de TemploColonial). Se dibuja ENCIMA de la caja que ya
## está en los cuadros del mapa (misma huella): los muros son la huella inflada
## un poco y más altos que la caja, así que la tapan; la colisión es la de la
## caja (no se agrega otra).

const INFLA_CERCA := 0.3   # m que crece la huella en la versión de cerca
const INFLA_LEJOS := 0.15  # …y en la lejana (queda adentro de la de cerca)


static func construir(k: KitMonumento, t: Dictionary) -> void:
	var col := Color(t["rgb"][0], t["rgb"][1], t["rgb"][2])
	var largo := float(t["largo"])
	var ancho := float(t["ancho"])
	var alto := float(t["alto"])
	var infla := INFLA_LEJOS if k.lejos else INFLA_CERCA
	var pol := _inflar(t["huella"], infla)
	var rect: bool = t.get("rectangular", false)
	var esc := 0.99 if k.lejos else 1.0  # lo lejano, apenas más bajo: no se pelea con lo de cerca
	k.con(Transform3D(Basis.from_scale(Vector3(1, esc, 1)), Vector3.ZERO), func() -> void:
		# muros: la huella misma (cualquier forma), con pretil
		k.prisma(pol, -2.5, alto, "sillar", col, 3.0, "liso", col.darkened(0.12))
		if rect:
			_boveda(k, ancho + infla * 2.0, largo + infla * 2.0, alto, col)
			if not k.lejos:
				for s: float in [-1.0, 1.0]:
					k.fila_vanos(Vector3((ancho * 0.5 + infla) * s, 0, -largo * 0.5 + 6.0),
						Vector3((ancho * 0.5 + infla) * s, 0, largo * 0.5 - 4.0), alto * 0.68,
						Vector3(s, 0, 0), 6.5, 1.4, 2.6, "ventana_arco", col)
		var zf := -largo * 0.5 - infla
		var torres := int(t.get("torres", 1))
		var lado := clampf(ancho * 0.3, 3.2, 7.0)
		var ancho_portada := clampf(ancho - (lado * 2.0 if torres == 2 else lado if torres == 1 else 0.0) - 0.6, 4.0, 12.0)
		ancho_portada = minf(ancho_portada, ancho * 0.9)
		var alto_portada := clampf(alto * 0.8, 6.0, 15.0)
		var x_portada := 0.0
		if torres == 1:
			x_portada = -float(t.get("torre_lado", 1)) * lado * 0.5
		TemploColonial.portada(k, Vector3(x_portada, 0, zf), 0.0, ancho_portada, alto_portada, col, bool(t.get("salomonicas", false)))
		var cupulin := "cupulin" if int(t.get("torre_remate", 0)) == 0 else "piramide"
		var cas_cupula: String = t.get("casilla_cupula", "liso")
		var tinte := Color.WHITE if cas_cupula.begins_with("azulejo") else col.lightened(0.08)
		var cuerpos := 2 if lado >= 4.5 and alto >= 10.0 else 1
		var xs: Array[float] = []
		if torres == 2:
			xs = [-(ancho * 0.5 - lado * 0.5), ancho * 0.5 - lado * 0.5]
		elif torres == 1:
			xs = [float(t.get("torre_lado", 1)) * (ancho * 0.5 - lado * 0.5)]
		for x in xs:
			TemploColonial.torre(k, Vector3(x, 0, zf + lado * 0.5 - (0.0 if k.lejos else 0.15)), lado + (0.3 if not k.lejos else 0.0),
				alto + 3.0, cuerpos, col, cupulin, cas_cupula, tinte)
		if torres == 0:
			_espadana(k, Vector3(0, alto, zf + 0.6), minf(ancho * 0.6, 8.0), col)
		if bool(t.get("cupula", false)):
			var r := clampf(ancho * 0.28, 3.0, 8.5)
			TemploColonial.cupula(k, Vector3(0, alto, largo * 0.5 - maxf(r * 1.6, largo * 0.22)), r, r * 0.55, cas_cupula, col, tinte)
		TemploColonial.cruz(k, Vector3(x_portada, alto_portada + 3.3, zf - 0.35), 1.6)
	)


## Bóveda de cañón aplanada sobre la nave (como TemploColonial.nave, sin muros).
static func _boveda(k: KitMonumento, ancho: float, largo: float, alto: float, col: Color) -> void:
	var perfil := PackedVector2Array()
	var n := 3 if k.lejos else 6
	for i in n + 1:
		var a := PI * i / n
		perfil.append(Vector2(cos(a) * ancho * 0.42, sin(a) * ancho * 0.16))
	k.extruir(perfil, Transform3D(Basis.IDENTITY, Vector3(0, alto, -largo * 0.5 + 1.0)), largo - 2.0, "liso", col.darkened(0.06), 3.0)


## Espadaña: muro de campanas con dos o tres arcos sobre la fachada.
static func _espadana(k: KitMonumento, c: Vector3, ancho: float, col: Color) -> void:
	var alto := 4.5
	var huecos := 3 if ancho >= 6.0 else 2
	if k.lejos:
		k.caja(c + Vector3(0, alto * 0.5, 0), Vector3(ancho, alto, 0.8), "sillar", col, 2.0)
		return
	var hs := []
	for i in huecos:
		var x := -ancho * 0.5 + ancho * (i + 0.5) / huecos
		hs.append([x, 0.9, minf(1.5, ancho / huecos * 0.55), 2.3])
	k.muro_arcos(c, 180.0, ancho, alto, 0.8, hs, "sillar", col)
	TemploColonial.remate_fachada(k, c + Vector3(0, alto, 0), ancho * 0.6, 1.6, 0.8, col)
	for h in hs:
		k.cupula(c + Vector3(h[0], 0, 0), 0.45, 0.6, 1.6, 8, 2, "bronce", Color(0.55, 0.45, 0.25), 1.0)


## Inflar la huella (local, antihoraria o no) `d` metros hacia afuera.
static func _inflar(h: Array, d: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q in h:
		p.append(Vector2(float(q[0]), float(q[1])))
	var r := Geometry2D.offset_polygon(p, d, Geometry2D.JOIN_MITER)
	if r.is_empty():
		return p
	var mejor: PackedVector2Array = r[0]
	for q: PackedVector2Array in r:
		if q.size() > mejor.size():
			mejor = q
	return mejor
