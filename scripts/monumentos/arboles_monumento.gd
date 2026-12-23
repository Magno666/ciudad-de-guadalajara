extends MultiMeshInstance3D
## Árboles realistas de un monumento (los de las jardineras-banca de las plazas):
## pieza "malla" de hornear_monumentos.gd. Arma la MultiMesh al cargar con la
## malla y las transformaciones guardadas como meta (con --headless la MultiMesh
## horneada se guardaría vacía) y asienta cada árbol en el piso REAL de su punto:
## el monumento es plano y su parte baja la pega al terreno el shader de
## monumentos (DesnivelMonumento), pero esta malla usa el shader del árbol.
## Vuelve a asentar cada `cada_s` (en la web el relieve llega después).

var cada_s := 1.5
var _xfs: Array = []
var _t := 0.0
var _vueltas := 0


func _ready() -> void:
	var malla := load(str(get_meta("malla", ""))) as Mesh
	_xfs = get_meta("instancias", [])
	if malla == null or _xfs.is_empty():
		set_process(false)
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = malla
	mm.instance_count = _xfs.size()
	for i in _xfs.size():
		mm.set_instance_transform(i, _xfs[i])
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	multimesh = mm
	var lod := float(get_meta("lod_m", 350.0))
	visibility_range_end = lod
	visibility_range_end_margin = 10.0
	_asentar()


func _process(delta: float) -> void:
	_t += delta
	if _t < cada_s:
		return
	_t = 0.0
	_asentar()
	_vueltas += 1
	if _vueltas > 40:  # ~1 min: el relieve y el desnivel ya llegaron
		cada_s = 10.0


func _asentar() -> void:
	var mon := get_parent().get_parent() as Monumentos if get_parent() else null
	if mon == null or mon.ciudad == null or multimesh == null:
		return
	var g := global_transform
	for i in _xfs.size():
		var t: Transform3D = _xfs[i]
		var p := g * t.origin
		var piso := mon.ciudad.altura_escena(p)
		# el tronco nace un poco abajo (dentro de la jardinera): sin ranura si el piso varía
		var y := (g.affine_inverse() * Vector3(p.x, piso, p.z)).y + t.origin.y
		multimesh.set_instance_transform(i, Transform3D(t.basis, Vector3(t.origin.x, y, t.origin.z)))
