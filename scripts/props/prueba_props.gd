extends Node3D

func _ready() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var funciones := [Props.poste_luz, Props.semaforo, Props.banca, Props.tinaco, Props.puesto_tacos, Props.bote_basura, Props.arbol_banqueta]
	for i in funciones.size():
		funciones[i].call(st, Transform3D(Basis.IDENTITY, Vector3((i - 3) * 3.0, 0, 0)), Vector2.ZERO)
	var instancia := MeshInstance3D.new()
	instancia.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	instancia.material_override = material
	add_child(instancia)
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(26, 12)
	suelo.mesh = plano
	var mat_suelo := StandardMaterial3D.new()
	mat_suelo.albedo_color = Color('bab7a9')
	suelo.material_override = mat_suelo
	add_child(suelo)
	var entorno := WorldEnvironment.new()
	entorno.environment = Environment.new()
	entorno.environment.background_mode = Environment.BG_COLOR
	entorno.environment.background_color = Color("aebfc8")
	entorno.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.environment.ambient_light_color = Color.WHITE
	entorno.environment.ambient_light_energy = 0.7
	add_child(entorno)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, -30, 0)
	luz.shadow_enabled = true
	add_child(luz)
	var camara := Camera3D.new()
	camara.position = Vector3(8, 10, -24)
	add_child(camara)
	camara.look_at(Vector3(0, 2.5, 0))
	camara.projection = Camera3D.PROJECTION_ORTHOGONAL
	camara.size = 25
	camara.current = true
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png("res://docs/arte/prueba_props.png")
	get_tree().quit()
