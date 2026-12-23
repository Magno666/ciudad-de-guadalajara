class_name Portal
extends RefCounted
## Edificios con PORTAL (soportal de arcos en planta baja) frente a las plazas
## del Centro: la planta baja se mete `prof` m en los bordes con portal y los
## pisos de arriba vuelan encima; en la línea de la fachada queda la arcada
## (pilares o columnas redondas con arcos de medio punto). Se camina por debajo:
## la colisión es la de los pilares/columnas y la del muro de los locales.
##
##   Portal.edificio(k, pol, [8, 9], {"alto": 25.8, "alto_portal": 5.4, "prof": 4.0, …})
##
## `pol` = planta local (x, z); los bordes se cuentan de pol[i] a pol[i + 1].
## Opciones: "alto", "alto_portal", "prof", "paso" (m entre ejes de arcos),
## "arranque" (alto donde empieza el arco), "pilar" (ancho), "columnas" (true =
## columnas redondas toscanas delante de cada pilar), "col", "col_arcada",
## "cas" (casilla de los muros), "azotea" (color), "niveles" (vanos de los pisos
## de arriba, formato de EdificioHistorico.fachada), "paso_vanos", "impostas",
## "cornisa", "locales" (vanos de puertas/vitrinas al fondo del portal).


static func edificio(k: KitMonumento, pol: PackedVector2Array, con_portal: Array, o: Dictionary) -> void:
	var alto := float(o.get("alto", 14.0))
	var ap := float(o.get("alto_portal", 5.5))
	var prof := float(o.get("prof", 4.0))
	var col: Color = o.get("col", KitMonumento.CANTERA)
	var cas: String = o.get("cas", "sillar")
	var azotea: Color = o.get("azotea", Color(0.66, 0.63, 0.58))
	var dentro := adentro(pol, con_portal, prof)
	# pisos de arriba sobre toda la huella (volando sobre el portal) y su plafón
	k.prisma(pol, ap, alto, cas, col, 3.0, "liso", azotea)
	k.tapa_plana(pol, ap, "liso", col.darkened(0.25), 3.0, true)
	k.col_muros(pol, ap, alto)
	# planta baja metida en los bordes con portal (locales al fondo)
	k.prisma(dentro, -3.0, ap, cas, col.darkened(0.06), 3.0)
	k.col_muros(dentro, -1.0, ap)
	var cornisa := float(o.get("cornisa", 0.45))
	for i in pol.size():
		var e := marco(pol, i)
		var largo: float = e["largo"]
		if largo < 0.5:
			continue
		k.con(e["xf"], func() -> void:
			if cornisa > 0.0:
				k.caja(Vector3(largo * 0.5, alto - 0.25, 0.0), Vector3(largo + cornisa, 0.5, cornisa * 2.0), "liso",
					col.lightened(0.08), 2.0)
			# imposta sobre el portal (marca el arranque de los pisos)
			k.caja(Vector3(largo * 0.5, ap + 0.2, 0.0), Vector3(largo, 0.4, 0.5), "liso", col.lightened(0.05), 2.0)
		)
		# vanos de los pisos de arriba
		var estilo := {"paso": float(o.get("paso_vanos", 3.4)), "margen": 1.2, "col": col.lightened(0.07),
			"niveles": o.get("niveles", []), "impostas": o.get("impostas", [])}
		EdificioHistorico.fachada(k, {"largo": largo, "xf": e["xf"]}, estilo)
		if i in con_portal:
			arcada(k, e, ap, prof, o)
		elif not k.lejos:
			# planta baja sin portal: puertas de local en la calle
			var fila := {"paso": 4.5, "margen": 1.5, "col": col.darkened(0.1),
				"niveles": [{"y": 1.6, "h": 3.0, "w": 2.2, "cas": "puerta", "marco": false}]}
			EdificioHistorico.fachada(k, {"largo": largo, "xf": e["xf"]}, fila)


## Arcada en la línea de fachada del borde `e` (marco: x a lo largo, z afuera),
## sus colisiones (pilares) y los locales al fondo del portal.
static func arcada(k: KitMonumento, e: Dictionary, ap: float, prof: float, o: Dictionary) -> void:
	var largo: float = e["largo"]
	var paso := float(o.get("paso", 4.2))
	var n := maxi(1, int(round(largo / paso)))
	paso = largo / n
	var pilar := float(o.get("pilar", 0.8))
	var columnas: bool = o.get("columnas", false)
	var col_a: Color = o.get("col_arcada", o.get("col", KitMonumento.CANTERA))
	var arranque := float(o.get("arranque", ap - (paso - pilar) * 0.5 - 0.5))
	var grosor := 0.7
	var huecos := []
	for j in n:
		huecos.append([-largo * 0.5 + paso * (j + 0.5), paso - pilar, arranque])
	k.con(e["xf"], func() -> void:
		k.muro_arcos(Vector3(largo * 0.5, 0.0, -grosor * 0.5), 0.0, largo, ap, grosor, huecos, "sillar", col_a, 2.0)
		for j in n + 1:
			var u := paso * j
			# las puntas van pegadas al edificio vecino: pilar entero
			var w := pilar if (j > 0 and j < n) else pilar * 0.5
			var uc := clampf(u, w * 0.5, largo - w * 0.5)
			k.col_caja(Vector3(uc, arranque * 0.5, -grosor * 0.5), Vector3(w, arranque, grosor))
			if columnas and j > 0 and j < n:
				k.columna(Vector3(u, 0.0, 0.05), arranque, pilar * 0.48, "sillar", col_a)
				k.col_cilindro(Vector3(u, 0.0, 0.05), pilar * 0.48, arranque)
		if k.lejos:
			return
		# piso del portal (losa de cantera) y locales al fondo
		k.tapa_plana(KitMonumento.rect(0.0, -prof, largo, 0.0), 0.04, "piso", col_a.darkened(0.15), 2.0)
		if o.get("locales", true):
			for j in n:
				var u := paso * (j + 0.5)
				k.vano(Vector3(u, 1.65, -prof), Vector3.BACK, minf(paso - 1.2, 2.6), 3.1, "puerta" if j % 3 == 1 else "vidrio",
					Color(0.9, 0.9, 0.9))
	)


## Marco de fachada del borde i (pol[i] → pol[i+1]): x a lo largo, y arriba,
## z hacia afuera; origen en el extremo donde empieza x.
static func marco(pol: PackedVector2Array, i: int) -> Dictionary:
	var a := pol[i]
	var b := pol[(i + 1) % pol.size()]
	var d := b - a
	var horario := KitMonumento._area(pol) < 0.0
	var n2 := Vector2(d.y, -d.x).normalized()
	if horario:
		n2 = -n2
	var n := Vector3(n2.x, 0, n2.y)
	var x := Vector3(d.x, 0, d.y).normalized()
	if x.cross(Vector3.UP).dot(n) < 0.0:
		var t := a
		a = b
		b = t
		x = -x
	return {"a": a, "b": b, "largo": d.length(), "n": n, "xf": Transform3D(Basis(x, Vector3.UP, n), Vector3(a.x, 0, a.y))}


## La planta metida `prof` m hacia adentro en los bordes `con_portal`.
static func adentro(pol: PackedVector2Array, con_portal: Array, prof: float) -> PackedVector2Array:
	var m := pol.size()
	var r := PackedVector2Array()
	for i in m:
		var ia := (i - 1 + m) % m   # borde que llega al vértice i
		var ib := i                  # borde que sale del vértice i
		var ea := marco(pol, ia)
		var eb := marco(pol, ib)
		var na := Vector2(ea["n"].x, ea["n"].z)
		var nb := Vector2(eb["n"].x, eb["n"].z)
		var da := prof if ia in con_portal else 0.0
		var db := prof if ib in con_portal else 0.0
		var pa := pol[ia] - na * da
		var pb := pol[ib] - nb * db
		var va := pol[i] - pol[ia]
		var vb := pol[(ib + 1) % m] - pol[ib]
		var x: Variant = Geometry2D.line_intersects_line(pa, va, pb, vb)
		r.append(x if x != null else pol[i] - na * da - nb * db)
	return r
