class_name DesnivelMonumento
extends RefCounted
## Asienta lo bajo de un monumento (pisos de plaza, jardines, rejas, bancas,
## pedestales, rampas) sobre el relieve real, en tiempo de juego y sin volver a
## hornear: cada monumento es plano (y = 0 local = su ancla, ver
## Monumentos._base) y el terreno de los cuadros no. Antes, en una plaza grande
## (la Rotonda: 72 × 64 m, ~1 m de desnivel) el piso dibujado quedaba hasta 1 m
## ARRIBA del piso físico (el HeightMapShape3D del cuadro) y el jugador se veía
## hundido hasta la cintura; en el lado alto, enterrado.
## - Dibujo: el shader de monumentos (recursos/monumentos.gdshader, vertex())
##   sube o baja cada vértice según una textura chica de desnivel (terreno −
##   ancla, en metros, una por malla), completo hasta `alto_lleno_m` y nada desde
##   `alto_cero_m`: el piso coincide con el terreno y lo alto no se deforma.
## - Física: las formas bajas (bancas, pedestales, faroles, rampas peatonales)
##   se mueven con el terreno; las altas (muros) se alargan hacia abajo donde el
##   terreno baja, para no dejar rendija.
## El piso que se pisa sigue siendo el del cuadro (mismo relieve), así que lo
## que se ve y lo que se pisa quedan juntos.
## Parámetros: recursos/fisica/config_desnivel.tres.

const RUTA_CONFIG := "res://recursos/fisica/config_desnivel.tres"
const SHADER := preload("res://recursos/monumentos.gdshader")

static var _config: ConfigDesnivel
## Con --sin-desnivel no se ajusta nada (pruebas: medir el antes).
static var apagado := OS.get_cmdline_user_args().has("--sin-desnivel")


static func config() -> ConfigDesnivel:
	if _config == null:
		_config = load(RUTA_CONFIG) as ConfigDesnivel
		if _config == null:
			_config = ConfigDesnivel.new()
	return _config


## Ajusta el monumento `nodo` (raíz de su escena, ya en su lugar) cuya ancla
## está a la altura REAL `base`. false = falta relieve (web): reintentar luego.
static func aplicar(nodo: Node3D, id: String, base: float, ciudad: Ciudad) -> bool:
	var cfg := config()
	if apagado or nodo.has_meta("desnivel_base") or cfg.excluidos.has(id) or not Relieve.activo():
		return true
	var origen := ciudad.origen if ciudad else Vector3.ZERO
	var mallas: Array[MeshInstance3D] = []
	_mallas(nodo, mallas)
	# primero: ¿ya está todo el relieve que hace falta?
	var cajas: Array[Dictionary] = []
	for mi in mallas:
		var c := _rejilla(mi, cfg)
		var g := mi.global_transform
		for q in [Vector3(c.x0, 0, c.z0), Vector3(c.x1, 0, c.z0), Vector3(c.x0, 0, c.z1), Vector3(c.x1, 0, c.z1)]:
			var r: Vector3 = g * q + origen
			if not Relieve.lista(r.x, r.z, 40.0):
				return false
		cajas.append(c)
	var raiz_inv := nodo.global_transform.affine_inverse()
	for i in mallas.size():
		var mi := mallas[i]
		var c: Dictionary = cajas[i]
		var n: int = c.n
		var img := Image.create_empty(n, n, false, Image.FORMAT_RH)
		var g := mi.global_transform
		for fz in n:
			for fx in n:
				var q := Vector3(lerpf(c.x0, c.x1, float(fx) / (n - 1)), 0.0, lerpf(c.z0, c.z1, float(fz) / (n - 1)))
				var r: Vector3 = g * q + origen
				img.set_pixel(fx, fz, Color(_t(r.x, r.z, base, cfg), 0, 0))
		var mat := (mi.get_active_material(0) as ShaderMaterial).duplicate() as ShaderMaterial
		mat.set_shader_parameter("desnivel", ImageTexture.create_from_image(img))
		mat.set_shader_parameter("desnivel_caja", Vector4(c.x0, c.z0, c.x1 - c.x0, c.z1 - c.z0))
		mat.set_shader_parameter("desnivel_n", float(n))
		mat.set_shader_parameter("desnivel_alto", Vector3(cfg.alto_lleno_m, cfg.alto_cero_m, (raiz_inv * g).origin.y))
		mat.set_shader_parameter("desnivel_activo", true)
		mi.material_override = mat
		mi.extra_cull_margin = maxf(mi.extra_cull_margin, cfg.limite_m)
	_colisiones(nodo, nodo, raiz_inv, base, origen, cfg)
	nodo.set_meta("desnivel_base", base)
	return true


## Desnivel (m) que se le aplica a un punto de la escena `p` (sin desnivel) de
## un monumento ya ajustado: el mismo cálculo que la textura (para pruebas).
static func desplazamiento(nodo: Node3D, p: Vector3, ciudad: Ciudad) -> float:
	if not nodo.has_meta("desnivel_base"):
		return 0.0
	var cfg := config()
	var r := p + (ciudad.origen if ciudad else Vector3.ZERO)
	var y_local := (nodo.global_transform.affine_inverse() * p).y
	var peso := 1.0 - smoothstep(cfg.alto_lleno_m, cfg.alto_cero_m, y_local)
	return _t(r.x, r.z, float(nodo.get_meta("desnivel_base")), cfg) * peso


static func _t(x: float, z: float, base: float, cfg: ConfigDesnivel) -> float:
	return clampf(Relieve.altura(x, z) - base, -cfg.limite_m, cfg.limite_m)


## Mallas con el material de monumentos (sin las piezas con script: el carrusel gira).
static func _mallas(n: Node, lista: Array[MeshInstance3D]) -> void:
	for h in n.get_children():
		var mi := h as MeshInstance3D
		if mi and mi.mesh and mi.get_script() == null:
			var mat := mi.get_active_material(0) as ShaderMaterial
			if mat and mat.shader == SHADER:
				lista.append(mi)
		_mallas(h, lista)


static func _rejilla(mi: MeshInstance3D, cfg: ConfigDesnivel) -> Dictionary:
	var a := mi.mesh.get_aabb().grow(0.5)
	var lado := maxf(a.size.x, a.size.z)
	var n := clampi(ceili(lado / cfg.paso_m) + 1, 2, cfg.max_muestras)
	return {"x0": a.position.x, "x1": a.end.x, "z0": a.position.z, "z1": a.end.z, "n": n}


static func _colisiones(n: Node, raiz: Node3D, raiz_inv: Transform3D, base: float, origen: Vector3, cfg: ConfigDesnivel) -> void:
	for h in n.get_children():
		_colisiones(h, raiz, raiz_inv, base, origen, cfg)
		var cs := h as CollisionShape3D
		if cs == null or cs.shape == null:
			continue
		var g := cs.global_transform
		var r := g.origin + origen
		var t := _t(r.x, r.z, base, cfg)
		if absf(t) < 0.02:
			continue
		var loc := raiz_inv * g
		var b := loc.basis
		var medio := 0.0
		var alto := 0.0
		if cs.shape is BoxShape3D:
			var s := (cs.shape as BoxShape3D).size
			medio = 0.5 * (absf(b.x.y) * s.x + absf(b.y.y) * s.y + absf(b.z.y) * s.z)
			alto = s.y
		elif cs.shape is CylinderShape3D:
			medio = 0.5 * (cs.shape as CylinderShape3D).height
			alto = (cs.shape as CylinderShape3D).height
		else:
			continue
		if loc.origin.y + medio < cfg.alto_mueble_m:
			cs.global_position += Vector3(0, t, 0)
		elif t < 0.0 and b.y.normalized().y > 0.99:
			# muro alto: se alarga hacia abajo hasta el terreno (forma propia: la
			# del .scn se comparte entre instancias y con la caché de recursos)
			var forma := cs.shape.duplicate() as Shape3D
			if forma is BoxShape3D:
				(forma as BoxShape3D).size.y = alto - t / b.y.length()
			else:
				(forma as CylinderShape3D).height = alto - t / b.y.length()
			cs.shape = forma
			cs.global_position += Vector3(0, t * 0.5, 0)
