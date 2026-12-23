extends SceneTree

# Generador reproducible de las escenas visuales; -Z es el frente.
var materiales := {}
var partes := {}

func _initialize() -> void:
	for datos in [
		["compacto", 1.7, 3.7, 1.42, 0.31, 1100.0, Color("d45d39")],
		["sedan", 1.8, 4.5, 1.45, 0.33, 1350.0, Color("aabac6")],
		["taxi", 1.8, 4.5, 1.45, 0.33, 1400.0, Color("e6b633")],
		["pickup", 1.9, 5.0, 1.7, 0.37, 1900.0, Color("8d4839")],
		["patrulla", 1.8, 4.5, 1.45, 0.33, 1550.0, Color("e5e9e9")],
		["combi", 1.95, 5.0, 2.25, 0.36, 2200.0, Color("d4cbb0")],
	]:
		crear_modelo(datos)
	quit()

func material(nombre: String, color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = nombre
	m.albedo_color = color
	m.roughness = 0.7
	return m

func caja(grupo: String, tam: Vector3, pos: Vector3) -> void:
	var m := BoxMesh.new()
	m.size = tam
	var st: SurfaceTool = partes[grupo]
	st.append_from(m, 0, Transform3D(Basis.IDENTITY, pos))

func panel(grupo: String, puntos: Array, uv: Array = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]) -> void:
	var st: SurfaceTool = partes[grupo]
	var normal: Vector3 = (puntos[1] - puntos[0]).cross(puntos[2] - puntos[0]).normalized()
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_uv(uv[i])
		st.add_vertex(puntos[i])

func crear_modelo(d: Array) -> void:
	var nombre: String = d[0]
	var w: float = d[1]
	var l: float = d[2]
	var h: float = d[3]
	var r: float = d[4]
	materiales = {
		"Pintura": material("Pintura", d[6]),
		"Vidrio": material("Vidrio", Color("233b48")),
		"Oscuro": material("Oscuro", Color("252a2d")),
		"Faros": material("Faros", Color("fff2ba")),
		"Calaveras": material("Calaveras", Color("bd3430")),
		"Azul": material("Azul", Color("2457a1")),
		"Rojo": material("Rojo", Color("e7433d")),
		"Blanco": material("Blanco", Color("ededdf")),
	}
	materiales["Vidrio"].cull_mode = BaseMaterial3D.CULL_DISABLED
	var detalles := material("Detalles", Color.WHITE)
	detalles.albedo_texture = load("res://recursos/vehiculos/%s/detalles.png" % nombre)
	detalles.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	detalles.cull_mode = BaseMaterial3D.CULL_DISABLED
	materiales["Detalles"] = detalles
	partes = {}
	for k in materiales:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		partes[k] = st
	var raiz := Node3D.new()
	raiz.name = nombre
	raiz.set_meta("radio_rueda", r)
	raiz.set_meta("masa_kg", d[5])
	raiz.set_meta("tipo", nombre)
	# Perfil de cabina trapezoidal: parabrisas y medallón inclinados.
	caja("Pintura", Vector3(w * 0.94, 0.50, l * 0.96), Vector3(0, 0.62, 0))
	caja("Oscuro", Vector3(w * 0.98, 0.10, l * 0.94), Vector3(0, 0.36, 0))
	var cab_l: float = l * (0.75 if nombre == "combi" else (0.43 if nombre == "pickup" else 0.52))
	var cab_z: float = -0.2 if nombre != "pickup" else -0.95
	var cab_h: float = h - 0.88
	var low_front := cab_z - cab_l * 0.5
	var low_back := cab_z + cab_l * 0.5
	var top_front := low_front + (0.23 if nombre == "combi" else 0.55)
	var top_back := low_back - (0.12 if nombre == "combi" else 0.36)
	var a := w * 0.43
	var b := w * 0.37
	panel("Vidrio", [Vector3(-a,0.88,low_front), Vector3(a,0.88,low_front), Vector3(b,h,top_front), Vector3(-b,h,top_front)])
	panel("Vidrio", [Vector3(a,0.88,low_back), Vector3(-a,0.88,low_back), Vector3(-b,h,top_back), Vector3(b,h,top_back)])
	for side in [-1.0, 1.0]:
		panel("Vidrio", [Vector3(side*a,0.88,low_front), Vector3(side*a,0.88,low_back), Vector3(side*b,h,top_back), Vector3(side*b,h,top_front)])
		panel("Detalles", [Vector3(side*w*0.471,0.40,-l*0.46), Vector3(side*w*0.471,0.40,l*0.46), Vector3(side*w*0.471,0.85,l*0.46), Vector3(side*w*0.471,0.85,-l*0.46)])
		caja("Pintura", Vector3(0.06, cab_h, 0.07), Vector3(side * w * 0.40, 0.88 + cab_h / 2, cab_z))
		caja("Oscuro", Vector3(0.16, 0.10, 0.22), Vector3(side * w * 0.52, 0.99, low_front + 0.14))
		caja("Faros", Vector3(w * 0.22, 0.13, 0.025), Vector3(side * w * 0.32, 0.72, -l / 2 * 0.96 - 0.015))
		caja("Calaveras", Vector3(w * 0.18, 0.13, 0.025), Vector3(side * w * 0.32, 0.72, l / 2 * 0.96 + 0.015))
	caja("Pintura", Vector3(w * 0.76, 0.08, top_back - top_front), Vector3(0, h, (top_front + top_back) / 2))
	caja("Oscuro", Vector3(w * 0.42, 0.16, 0.03), Vector3(0, 0.62, -l * 0.485))
	for z in [-l * 0.49, l * 0.49]:
		caja("Oscuro", Vector3(w * 0.95, 0.10, 0.08), Vector3(0, 0.39, z))
	if nombre == "pickup":
		caja("Oscuro", Vector3(w * 0.76, 0.08, l * 0.38), Vector3(0, 0.91, l * 0.25))
		for x in [-1.0, 1.0]:
			caja("Pintura", Vector3(0.13, 0.38, l * 0.4), Vector3(x * w * 0.45, 1.04, l * 0.25))
		caja("Pintura", Vector3(w, 0.38, 0.12), Vector3(0, 1.04, l * 0.48))
	if nombre == "patrulla":
		for x in [-1.0, 1.0]:
			caja("Azul", Vector3(0.025, 0.22, l * 0.67), Vector3(x * (w / 2 + 0.015), 0.62, 0))
		caja("Azul", Vector3(0.35, 0.13, 0.24), Vector3(-0.18, h + 0.11, 0))
		caja("Rojo", Vector3(0.35, 0.13, 0.24), Vector3(0.18, h + 0.11, 0))
	if nombre == "taxi":
		caja("Oscuro", Vector3(0.58, 0.25, 0.25), Vector3(0, h + 0.17, 0))
	# Rótulos como geometría de letras simples, sin nodos extra.
	if nombre == "taxi" or nombre == "patrulla":
		var texto := "TAXI" if nombre == "taxi" else "POLICIA"
		var y: float = h + 0.18 if nombre == "taxi" else 0.62
		var z: float = -0.131 if nombre == "taxi" else -0.7
		rotulo(texto, y, z, w, nombre == "taxi")
	var mesh := ArrayMesh.new()
	for k in partes:
		var st: SurfaceTool = partes[k]
		st.set_material(materiales[k])
		st.commit(mesh)
	var cuerpo := MeshInstance3D.new()
	cuerpo.name = "Carroceria"
	cuerpo.mesh = mesh
	raiz.add_child(cuerpo)
	cuerpo.owner = raiz
	var llanta := CylinderMesh.new()
	llanta.top_radius = r
	llanta.bottom_radius = r
	llanta.height = 0.22
	llanta.radial_segments = 12
	llanta.material = materiales["Oscuro"]
	var rueda_st := SurfaceTool.new()
	rueda_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	rueda_st.append_from(llanta, 0, Transform3D.IDENTITY)
	var rin := CylinderMesh.new()
	rin.top_radius = r * 0.55
	rin.bottom_radius = r * 0.55
	rin.height = 0.228
	rin.radial_segments = 12
	rueda_st.set_material(materiales["Oscuro"])
	var rueda_mesh := rueda_st.commit()
	var rin_st := SurfaceTool.new()
	rin_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	rin_st.append_from(rin, 0, Transform3D.IDENTITY)
	rin_st.set_material(material("Rin", Color("b6bdbe")))
	rin_st.commit(rueda_mesh)
	for eje in [["D", -l * 0.30], ["T", l * 0.30]]:
		for lado in [["I", -1.0], ["D", 1.0]]:
			var rueda := MeshInstance3D.new()
			rueda.name = "Rueda_" + eje[0] + lado[0]
			rueda.mesh = rueda_mesh
			rueda.position = Vector3(lado[1] * w * 0.49, r, eje[1])
			rueda.rotation.z = PI / 2
			raiz.add_child(rueda)
			rueda.owner = raiz
	var asiento := Marker3D.new()
	asiento.name = "Asiento"
	asiento.position = Vector3(-w * 0.23, 0.9, cab_z - cab_l * 0.18)
	raiz.add_child(asiento)
	asiento.owner = raiz
	var escena := PackedScene.new()
	escena.pack(raiz)
	# Fuente editable; los modelos del juego se hornean con scripts/herramientas/hornear_carros.gd
	var ruta := "res://escenas/vehiculos/modelos/fuente/" + nombre + ".tscn"
	ResourceSaver.save(escena, ruta)
	print(nombre, ": ", mesh.get_faces().size() / 3, " triángulos de carrocería")
	raiz.free()

func rotulo(texto: String, y: float, z: float, ancho: float, frente: bool) -> void:
	# Letras de segmentos para letreros legibles, geometría integrada en la malla.
	var glifos := {"T":["111","010","010","010","010"], "A":["010","101","111","101","101"], "X":["101","101","010","101","101"], "I":["111","010","010","010","111"], "P":["110","101","110","100","100"], "O":["111","101","101","101","111"], "L":["100","100","100","100","111"], "C":["111","100","100","100","111"]}
	var paso: float = 0.025 if frente else 0.035
	for i in texto.length():
		var filas: Array = glifos[texto[i]]
		for fila in 5:
			for col in 3:
				if filas[fila][col] == "1":
					if frente:
						caja("Blanco", Vector3(paso, paso, 0.008), Vector3((i * 4 + col - texto.length() * 2) * paso, y + (2 - fila) * paso, z))
					else:
						caja("Blanco", Vector3(0.008, paso, paso), Vector3(-ancho / 2 - 0.032, y + (2 - fila) * paso, z + (i * 4 + col) * paso))
