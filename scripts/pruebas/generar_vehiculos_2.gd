extends SceneTree
# Modelos originales en metros; frente -Z. No ejecuta el horneador.
var grupos: Dictionary
var colores := {"Pintura": Color("ebeee6"), "Verde": Color("288451"), "Vidrio": Color("263f4a"), "Oscuro": Color("262b30"), "Metal": Color("a8b2b3"), "Rojo": Color("b93232"), "Luz": Color("f9e7a8"), "Azul": Color("287eae")}
var raiz: Node3D

func _initialize() -> void:
	for nombre in ["camion_urbano", "tren_ligero", "moto_reparto", "bici_publica"]:
		crear(nombre)
	quit()

func caja(grupo: String, tam: Vector3, pos: Vector3, giro := 0.0) -> void:
	var m := BoxMesh.new()
	m.size = tam
	grupos[grupo].append_from(m, 0, Transform3D(Basis(Vector3.RIGHT, giro), pos))

func barra(grupo: String, a: Vector3, b: Vector3, grosor: float) -> void:
	var dif := b - a
	var m := BoxMesh.new()
	m.size = Vector3(grosor, dif.length(), grosor)
	var base := Basis(Quaternion(Vector3.UP, dif.normalized()))
	grupos[grupo].append_from(m, 0, Transform3D(base, (a + b) / 2))

func rueda(nombre: String, pos: Vector3, radio: float, ancho: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radio
	mesh.bottom_radius = radio
	mesh.height = ancho
	mesh.radial_segments = 12
	mesh.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colores.Oscuro
	mesh.material = mat
	var n := MeshInstance3D.new()
	n.name = nombre
	n.mesh = mesh
	n.position = pos
	n.rotation.z = PI / 2
	raiz.add_child(n)
	n.owner = raiz

func crear(nombre: String) -> void:
	raiz = Node3D.new()
	raiz.name = nombre
	grupos = {}
	for grupo in colores:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		grupos[grupo] = st
	var r := 0.34
	var masa := 150.0
	var asiento := Vector3(0, 0.9, 0)
	if nombre == "camion_urbano":
		r = 0.48
		masa = 10500.0
		asiento = Vector3(-0.65, 1.35, -3.7)
		caja("Pintura", Vector3(2.45, 2.55, 9.8), Vector3(0, 1.8, 0))
		caja("Verde", Vector3(2.48, 0.42, 9.82), Vector3(0, 0.85, 0))
		caja("Oscuro", Vector3(2.38, 0.25, 9.5), Vector3(0, 0.48, 0))
		caja("Vidrio", Vector3(2.2, 0.9, 0.04), Vector3(0, 2.12, -4.92))
		for x in [-1.23, 1.23]:
			for z in [-3.4, -2.1, -0.8, 0.5, 1.8, 3.1, 4.2]:
				caja("Vidrio", Vector3(0.04, 0.9, 1.05), Vector3(x, 2.15, z))
		caja("Oscuro", Vector3(1.0, 0.3, 0.05), Vector3(0, 2.85, -4.93))
		# Ruta inventada 47, trazada con segmentos.
		for x in [-0.24, 0.05]:
			caja("Luz", Vector3(0.035, 0.19, 0.02), Vector3(x, 2.85, -4.97))
		caja("Luz", Vector3(0.12, 0.035, 0.02), Vector3(-0.2, 2.85, -4.97))
		caja("Luz", Vector3(0.13, 0.035, 0.02), Vector3(0.1, 2.93, -4.97))
		for x in [-0.85, 0.85]:
			caja("Luz", Vector3(0.35, 0.16, 0.06), Vector3(x, 0.85, -4.94))
			caja("Rojo", Vector3(0.25, 0.25, 0.06), Vector3(x, 1.0, 4.94))
		for eje in [["D", -3.25], ["T", 3.2]]:
			for lado in [["I", -1], ["D", 1]]:
				rueda("Rueda_" + eje[0] + lado[0], Vector3(lado[1] * 1.15, r, eje[1]), r, 0.28)
	elif nombre == "tren_ligero":
		masa = 0.0
		asiento = Vector3(-0.65, 1.3, -7.2)
		for zc in [-4.35, 4.35]:
			caja("Pintura", Vector3(2.55, 2.8, 8.25), Vector3(0, 1.8, zc))
			caja("Verde", Vector3(2.58, 0.35, 8.27), Vector3(0, 0.95, zc))
			caja("Oscuro", Vector3(2.4, 0.4, 7.9), Vector3(0, 0.4, zc))
			for x in [-1.28, 1.28]:
				for dz in [-3.1, -1.85, -0.6, 0.65, 1.9, 3.15]:
					caja("Vidrio", Vector3(0.035, 0.95, 1.05), Vector3(x, 2.2, zc + dz))
		caja("Oscuro", Vector3(2.15, 2.5, 0.6), Vector3(0, 1.8, 0))
		for z in [-8.49, 8.49]:
			caja("Vidrio", Vector3(2.15, 1.1, 0.04), Vector3(0, 2.25, z))
			for x in [-0.85, 0.85]:
				caja("Luz", Vector3(0.25, 0.18, 0.05), Vector3(x, 0.95, z))
	else:
		var bici := nombre == "bici_publica"
		r = 0.34 if bici else 0.32
		masa = 25.0 if bici else 130.0
		asiento = Vector3(0, 1.05, 0.15)
		for eje in [["D", -0.8], ["T", 0.8]]:
			rueda("Rueda_" + eje[0] + "I", Vector3(0, r, eje[1]), r, 0.035 if bici else 0.12)
		barra("Pintura", Vector3(0, 0.4, 0.8), Vector3(0, 1.0, 0.25), 0.08)
		barra("Pintura", Vector3(0, 1.0, 0.25), Vector3(0, 0.42, -0.05), 0.08)
		barra("Pintura", Vector3(0, 0.42, -0.05), Vector3(0, 0.4, 0.8), 0.08)
		barra("Pintura", Vector3(0, 1.0, 0.25), Vector3(0, 0.95, -0.65), 0.08)
		barra("Metal", Vector3(0, 0.35, -0.8), Vector3(0, 1.15, -0.62), 0.07)
		caja("Metal", Vector3(0.65, 0.06, 0.06), Vector3(0, 1.17, -0.62))
		caja("Oscuro", Vector3(0.28, 0.1, 0.42), Vector3(0, 1.06, 0.25))
		if bici:
			caja("Azul", Vector3(0.48, 0.28, 0.35), Vector3(0, 0.95, -0.92))
			caja("Verde", Vector3(0.10, 0.34, 0.38), Vector3(0, 0.58, 0.28))
		else:
			caja("Pintura", Vector3(0.36, 0.32, 0.55), Vector3(0, 0.75, -0.3))
			caja("Oscuro", Vector3(0.4, 0.38, 0.48), Vector3(0, 0.52, 0.18))
			caja("Verde", Vector3(0.64, 0.55, 0.6), Vector3(0, 1.22, 0.85))
			caja("Luz", Vector3(0.22, 0.2, 0.08), Vector3(0, 0.9, -0.82))
	var mesh := ArrayMesh.new()
	for grupo in grupos:
		var st: SurfaceTool = grupos[grupo]
		var mat := StandardMaterial3D.new()
		mat.resource_name = grupo
		mat.albedo_color = colores[grupo]
		st.set_material(mat)
		st.commit(mesh)
	var cuerpo := MeshInstance3D.new()
	cuerpo.name = "Carroceria"
	cuerpo.mesh = mesh
	raiz.add_child(cuerpo)
	cuerpo.owner = raiz
	var marker := Marker3D.new()
	marker.name = "Asiento"
	marker.position = asiento
	raiz.add_child(marker)
	marker.owner = raiz
	raiz.set_meta("radio_rueda", r)
	raiz.set_meta("masa_kg", masa)
	raiz.set_meta("tipo", nombre)
	if nombre in ["moto_reparto", "bici_publica"]:
		# raíz del cuerpo sentado (carro.gd/jugador.gd): el conductor se ve montado
		raiz.set_meta("asiento_visible", Vector3(0, 0.6, 0.2))
	var escena := PackedScene.new()
	escena.pack(raiz)
	ResourceSaver.save(escena, "res://escenas/vehiculos/modelos/fuente/" + nombre + ".tscn")
	var total := mesh.get_faces().size() / 3
	for hijo in raiz.get_children():
		if hijo.name.begins_with("Rueda_"):
			total += hijo.mesh.get_faces().size() / 3
	print(nombre, ": ", total, " triángulos; superficies cuerpo: ", mesh.get_surface_count())
	raiz.free()
