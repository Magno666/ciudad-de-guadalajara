class_name TanqueGas
extends RigidBody3D
## Tanque de gas LP (cilindro de ~1.2 m) junto a la banqueta. Tiene Salud:
## los balazos (Combate lo trata como cualquier nodo con Salud), un carro que lo
## choca rápido o una explosión cercana lo revientan → explota (Caos.explotar
## con `potencia_tanque`). Grupo "explosivos". Lo pone Caos (crear_tanque).

var caos: Caos
var salud: ComponenteSalud
var _mecha := -1.0
var _autor: Node = null

static var _malla: CylinderMesh
static var _mat: StandardMaterial3D
static var _mat_tapa: StandardMaterial3D
static var _malla_tapa: CylinderMesh


func _ready() -> void:
	add_to_group("explosivos")
	mass = 45.0
	continuous_cd = true
	if _malla == null:
		_malla = CylinderMesh.new()
		_malla.top_radius = 0.33
		_malla.bottom_radius = 0.33
		_malla.height = 1.15
		_malla.radial_segments = 12
		_malla.rings = 1
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.86, 0.85, 0.8)
		_mat.roughness = 0.55
		_malla.material = _mat
		_malla_tapa = CylinderMesh.new()
		_malla_tapa.top_radius = 0.12
		_malla_tapa.bottom_radius = 0.16
		_malla_tapa.height = 0.16
		_malla_tapa.radial_segments = 8
		_malla_tapa.rings = 1
		_mat_tapa = StandardMaterial3D.new()
		_mat_tapa.albedo_color = Color(0.75, 0.12, 0.1)
		_malla_tapa.material = _mat_tapa
	var m := MeshInstance3D.new()
	m.mesh = _malla
	add_child(m)
	var tapa := MeshInstance3D.new()
	tapa.mesh = _malla_tapa
	tapa.position = Vector3(0, 0.65, 0)
	add_child(tapa)
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = 0.33
	forma.height = 1.15
	col.shape = forma
	add_child(col)
	salud = ComponenteSalud.new()
	salud.name = "Salud"
	salud.vida_max = caos.config.vida_tanque if caos else 25.0
	add_child(salud)
	salud.murio.connect(_al_morir)
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(_al_chocar)


func _al_chocar(cuerpo: Node) -> void:
	if not cuerpo is RigidBody3D or caos == null:
		return
	var v := ((cuerpo as RigidBody3D).linear_velocity - linear_velocity).length()
	if v >= caos.config.velocidad_golpe_tanque:
		var autor: Node = null
		if cuerpo is Carro and (cuerpo as Carro).conductor:
			autor = (cuerpo as Carro).conductor
		salud.danar(v * caos.config.dano_golpe_tanque, global_position, autor)


func _al_morir(autor: Node) -> void:
	_autor = autor
	_mecha = caos.config.segundos_mecha_tanque if caos else 0.2
	_mat_tapa_rojo()


func _mat_tapa_rojo() -> void:
	# chispa: el tanque se pone al rojo un instante antes de reventar
	var m := get_child(0) as MeshInstance3D
	if m:
		var caliente := StandardMaterial3D.new()
		caliente.albedo_color = Color(1.0, 0.45, 0.2)
		caliente.emission_enabled = true
		caliente.emission = Color(1.0, 0.4, 0.1)
		m.material_override = caliente


func _physics_process(delta: float) -> void:
	if _mecha < 0.0:
		return
	_mecha -= delta
	if _mecha <= 0.0:
		_mecha = -1.0
		var pos := global_position
		var autor := _autor if is_instance_valid(_autor) else null
		remove_from_group("explosivos")
		queue_free()
		if caos:
			caos.explotar(pos, caos.config.potencia_tanque, autor, self)
