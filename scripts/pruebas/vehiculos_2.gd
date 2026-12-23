extends Node3D

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var nombre := args[0] if not args.is_empty() else "camion_urbano"
	var modelo: Node3D = load("res://escenas/vehiculos/modelos/fuente/" + nombre + ".tscn").instantiate()
	add_child(modelo)
	var suelo := MeshInstance3D.new()
	var piso := BoxMesh.new()
	piso.size = Vector3(40, 0.1, 40)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("78817e")
	piso.material = mat
	suelo.mesh = piso
	suelo.position.y = -0.05
	add_child(suelo)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, -35, 0)
	add_child(luz)
	var ambiente := WorldEnvironment.new()
	ambiente.environment = Environment.new()
	ambiente.environment.background_mode = Environment.BG_COLOR
	ambiente.environment.background_color = Color("a4bac3")
	ambiente.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiente.environment.ambient_light_color = Color.WHITE
	ambiente.environment.ambient_light_energy = 0.8
	add_child(ambiente)
	var cam := Camera3D.new()
	add_child(cam)
	var escala := 12.0 if nombre == "tren_ligero" else (7.0 if nombre == "camion_urbano" else 2.2)
	cam.position = Vector3(escala * 1.05, escala * 0.65, -escala * 1.35)
	cam.look_at(Vector3(0, escala * 0.13, 0))
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = escala * 1.8
	cam.current = true
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/" + nombre + ".png")
	get_tree().quit()
