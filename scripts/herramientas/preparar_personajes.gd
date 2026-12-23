extends SceneTree
## Prepara los personajes esqueléticos REALISTAS: humanos de MakeHuman (CC0,
## exportados con herramientas/makehuman/exportar_humano.py a
## recursos/personajes/fuente/humano_<variante>.glb) animados con la Universal
## Animation Library 1 y 2 de Quaternius (CC0). Ver docs/animaciones.md.
##
## Reasignación (retarget) hecha aquí, sin Blender: el esqueleto del juego es
## el de la UAL (mismas convenciones de ejes por hueso, en pose T) pero con las
## articulaciones del humano de MakeHuman (pose A). Cada hueso se arma de
## arriba a abajo: su origen sale de la posición real de la articulación de
## MakeHuman vista desde el padre "girado a pose A", y el giro que lleva la
## pose T a la pose A (swing del hueso hacia su hijo) define el bind de la
## malla. Así la malla queda en pose T en reposo y las rotaciones locales de la
## UAL se aplican directo (solo la posición de la pelvis se escala).
##
## Salidas por variante (VARIANTES):
##   cuerpo_<v>.scn: Node3D + Skeleton3D "Esqueleto" + MeshInstance3D "Malla"
##     (una superficie: cuerpo, ropa, zapatos, pelo, cejas y ojos; 1 draw call)
##   cuerpo_<v>_malla.res / cuerpo_<v>_skin.res
##   cuerpo_<v>_atlas.png: las texturas en un atlas (cuadros por clase; la
##     malla guarda la clase en COLOR.r y la UV original; el shader
##     recursos/personajes/personaje.gdshader elige el cuadro y tiñe la ropa)
## Y la biblioteca animaciones.res (común).
## Correr:  godot --headless --path . --script res://scripts/herramientas/preparar_personajes.gd
## (y luego `godot --headless --path . --import` para importar los atlas).
## Opciones (después de --): --solo=v1,v2 rehace solo esas variantes (las demás
## y su escala no cambian), --sin-animaciones no rehace animaciones.res.
## Las variantes de peatón (PEATONES, prefijo "p_") llevan atlas de 1024.

const F := "res://recursos/personajes/fuente/"
const D := "res://recursos/personajes/"
const VARIANTES := ["vecino", "policia", "pandillero"]
## Cuerpos de los peatones cercanos realistas (scripts/npc/peatones_realistas.gd):
## recetas herramientas/makehuman/p_*.json, con menos triángulos y atlas de 1024.
const PEATONES := ["p_protagonista", "p_hombre", "p_godinez", "p_estudiante", "p_abuelito",
	"p_albanil", "p_senora", "p_muchacha", "p_deportista", "p_nino"]
const ATLAS_PEATON := 1024
## Críticos (propuesta, ver docs/criticos.md): recetas herramientas/makehuman/
## critico*.json y molesto.json con prendas propias (clase EXTRA), atlas de 1024.
const CRÍTICOS := ["critico", "molesto", "critico_mayor"]
## Largo raíz→pelvis (m) de la biblioteca de animaciones (el del primer
## Protagonista). Fijo, para poder rehacer una variante sin rehacer las demás.
const PELVIS_BIBLIOTECA := 0.89015144109726
## Lado del atlas y cuadro de cada clase [x, y, lado] en px. El shader tiene
## los mismos rectángulos (personaje.gdshader, `cuadro()`).
const ATLAS := 2048
const CUADROS := {
	"piel": [0, 0, 1024], "ropa": [1024, 0, 1024], "zapatos": [0, 1024, 512],
	"pelo": [512, 1024, 512], "cejas": [1024, 1024, 256], "ojos": [1280, 1024, 256],
}
## Clase por material (COLOR.r = clase / 16).
## EXTRA (6): prendas y accesorios hechos por código (extras_criticos.py), sin
## textura: el shader de las criticos los pinta; COLOR.g = su número / 8.
enum C { PIEL, ROPA, ZAPATOS, PELO, CEJAS, OJOS, EXTRA }
const NOMBRE_CLASE := ["piel", "ropa", "zapatos", "pelo", "cejas", "ojos", "extra"]

## [nombre en el juego, archivo (1|2), animación original, ¿ciclo?]
const ANIMS := [
	["parado", 1, "Idle_Loop", true],
	["caminar", 1, "Walk_Loop", true],
	["trotar", 1, "Jog_Fwd_Loop", true],
	["correr", 1, "Sprint_Loop", true],
	["brinco_inicio", 1, "Jump_Start", false],
	["brinco_aire", 1, "Jump_Loop", true],
	["brinco_cae", 1, "Jump_Land", false],
	["jab", 1, "Punch_Jab", false],
	["cross", 1, "Punch_Cross", false],
	["gancho", 2, "Melee_Hook", false],
	["pistola_parado", 1, "Pistol_Idle_Loop", true],
	["apunta_abajo", 1, "Pistol_Aim_Down", true],
	["apunta_frente", 1, "Pistol_Aim_Neutral", true],
	["apunta_arriba", 1, "Pistol_Aim_Up", true],
	["disparo", 1, "Pistol_Shoot", false],
	["recarga", 1, "Pistol_Reload", false],
	["golpe_pecho", 1, "Hit_Chest", false],
	["golpe_cabeza", 1, "Hit_Head", false],
	["derribado", 2, "Hit_Knockback", false],
	["levantarse", 2, "LayToIdle", false],
	["muerte", 1, "Death01", false],
	["manejar", 1, "Driving_Loop", true],
	["sentarse", 1, "Sitting_Enter", false],
	["pararse", 1, "Sitting_Exit", false],
	["agachado", 1, "Crouch_Idle_Loop", true],
	["agachado_caminar", 1, "Crouch_Fwd_Loop", true],
	["rodar", 1, "Roll", false],
	["batazo", 1, "Sword_Attack", false],
	["batazo_b", 2, "Sword_Regular_A", false],
	["brazos_cruzados", 2, "Idle_FoldArms_Loop", true],
	["zombie_parado", 2, "Zombie_Idle_Loop", true],
	["zombie_caminar", 2, "Zombie_Walk_Fwd_Loop", true],
	["zombie_ataque", 2, "Zombie_Scratch", false],
]

var _sk: Skeleton3D          ## esqueleto de la UAL: convenciones de ejes y jerarquía
var _escala_pelvis := 1.0
var _pelvis_base := 0.0      ## largo root→pelvis de la primera variante (la de la biblioteca)
var _lado := ATLAS           ## lado del atlas de la variante en curso


func _init() -> void:
	var ual := _cargar("UAL1_Standard.glb")
	_sk = ual.find_children("*", "Skeleton3D", true, false)[0]
	var puno := _puno()
	var solo := PackedStringArray()
	var animar := true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--solo="):
			solo = arg.trim_prefix("--solo=").split(",")
		elif arg == "--sin-animaciones":
			animar = false
	_pelvis_base = PELVIS_BIBLIOTECA
	for v in VARIANTES + PEATONES + CRÍTICOS:
		if (solo.is_empty() and not v in CRÍTICOS) or v in solo:
			_lado = ATLAS_PEATON if v.begins_with("p_") or v in CRÍTICOS else ATLAS
			_variante(v, puno)
	_escala_pelvis = _pelvis_base / _sk.get_bone_rest(1).origin.length()
	print("escala de la pelvis (biblioteca): ", _escala_pelvis)
	if animar:
		_animaciones()
	print("listo")
	quit()


func _cargar(n: String) -> Node:
	var doc := GLTFDocument.new()
	var est := GLTFState.new()
	var e := doc.append_from_file(ProjectSettings.globalize_path(F + n), est)
	assert(e == OK, "no cargó " + n)
	return doc.generate_scene(est)


## Nombre del hueso de la UAL que corresponde a uno de MakeHuman (game_engine).
static func _de_mh(n: String) -> String:
	match n:
		"Root": return "root"
		"head": return "Head"
	return n


func _variante(v: String, puno: Dictionary) -> void:
	var esc := _cargar("humano_%s.glb" % v)
	var mh: Skeleton3D = esc.find_children("*", "Skeleton3D", true, false)[0]
	var a_raiz := Transform3D.IDENTITY  # transformación esqueleto MH → escena
	var n: Node = mh
	while n != esc:
		a_raiz = (n as Node3D).transform * a_raiz
		n = n.get_parent()
	var mallas: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in esc.find_children("*", "MeshInstance3D", true, false):
		mallas.append(mi)
	# --- articulaciones de MakeHuman (pose A), por nombre de la UAL, desde el bind
	var skin_mh: Skin = mallas[0].skin
	var junta := {}       # hueso UAL → posición (escena)
	for i in skin_mh.get_bind_count():
		var hb := skin_mh.get_bind_bone(i)
		var nombre := String(skin_mh.get_bind_name(i)) if skin_mh.get_bind_name(i) != &"" else mh.get_bone_name(hb)
		junta[_de_mh(nombre)] = (a_raiz * skin_mh.get_bind_pose(i).affine_inverse()).origin
	# la raíz de la UAL va en el piso (MakeHuman la pone en la cadera); la
	# biblioteca mueve la pelvis respecto a ella
	print("  raíz de MakeHuman en ", junta.get("root"), ", pelvis en ", junta.get("pelvis"))
	junta["root"] = Vector3.ZERO
	# --- esqueleto del juego: jerarquía y ejes de la UAL, medidas de MakeHuman
	var nb := _sk.get_bone_count()
	var g_t: Array[Transform3D] = []   # global en reposo (pose T)
	var g_a: Array[Transform3D] = []   # global "posado" en la pose A de la malla (bind)
	var loc_t: Array[Transform3D] = []
	g_t.resize(nb)
	g_a.resize(nb)
	loc_t.resize(nb)
	for b in nb:
		var nombre := _sk.get_bone_name(b)
		var p := _sk.get_bone_parent(b)
		var rest := _sk.get_bone_rest(b)
		var origen := rest.origin
		if p >= 0:
			if junta.has(nombre) and junta.has(_sk.get_bone_name(p)):
				origen = g_a[p].basis.inverse() * (junta[nombre] - junta[_sk.get_bone_name(p)])
			else:
				# hueso que MakeHuman no tiene (puntas): largo de la UAL escalado
				origen = rest.origin * _escala_de(p, junta)
		loc_t[b] = Transform3D(rest.basis, origen)
		g_t[b] = loc_t[b] if p < 0 else g_t[p] * loc_t[b]
		# swing de pose T a pose A, hacia su primer hijo que tenga MakeHuman
		var giro := Quaternion.IDENTITY
		var pos_a: Vector3 = junta.get(nombre, g_t[b].origin)
		for h in _sk.get_bone_children(b):
			var nh := _sk.get_bone_name(h)
			if junta.has(nh) and junta.has(nombre):
				var dir_t := (g_t[b].basis * _sk.get_bone_rest(h).origin).normalized()
				var dir_a := (junta[nh] - pos_a as Vector3).normalized()
				if dir_t.dot(dir_a) < 0.9999:
					giro = Quaternion(dir_t, dir_a)
				break
		g_a[b] = Transform3D(Basis(giro) * g_t[b].basis, pos_a)
		if p < 0:
			g_a[b] = Transform3D(g_t[b].basis, pos_a)
	# --- skin: bind = inversa de la pose A
	var skin := Skin.new()
	for b in nb:
		skin.add_named_bind(_sk.get_bone_name(b), g_a[b].affine_inverse())
	# --- malla única con atlas
	var atlas := Image.create(_lado, _lado, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0.5, 0.5, 0.5, 1))
	var arr := _unir(mallas, mh, a_raiz, atlas, (junta["pelvis"] as Vector3).y)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, "cuerpo")
	im.generate_lods(25.0, 60.0, [])
	var malla := im.get_mesh()
	var tri: int = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("%s: %d vértices, %d triángulos" % [v, (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), tri])
	for l in im.get_surface_lod_count(0):
		print("  LOD %d: %d tri (tamaño en pantalla %.3f)" % [l, im.get_surface_lod_indices(0, l).size() / 3, im.get_surface_lod_size(0, l)])
	ResourceSaver.save(malla, D + "cuerpo_%s_malla.res" % v)
	ResourceSaver.save(skin, D + "cuerpo_%s_skin.res" % v)
	atlas.save_png(ProjectSettings.globalize_path(D + "cuerpo_%s_atlas.png" % v))
	# --- escena
	var raiz := Node3D.new()
	raiz.name = "CuerpoBase"
	var esq := Skeleton3D.new()
	esq.name = "Esqueleto"
	for b in nb:
		esq.add_bone(_sk.get_bone_name(b))
	for b in nb:
		esq.set_bone_parent(b, _sk.get_bone_parent(b))
		var r := loc_t[b]
		# los dedos no se animan: reposo en puño (el bind no cambia)
		if puno.has(_sk.get_bone_name(b)):
			r = Transform3D(Basis(puno[_sk.get_bone_name(b)] as Quaternion), r.origin)
		esq.set_bone_rest(b, r)
	esq.reset_bone_poses()
	raiz.add_child(esq)
	esq.owner = raiz
	var mi := MeshInstance3D.new()
	mi.name = "Malla"
	mi.mesh = load(D + "cuerpo_%s_malla.res" % v)
	mi.skin = load(D + "cuerpo_%s_skin.res" % v)
	esq.add_child(mi)
	mi.owner = raiz
	mi.skeleton = NodePath("..")
	# todas las variantes usan la misma biblioteca: la posición de la pelvis
	# viene escalada a la primera; las demás se escalan enteras (± pocos %)
	var pelvis := loc_t[1].origin.length()
	var k := _pelvis_base / pelvis
	esq.scale = Vector3.ONE * k
	raiz.set_meta("altura_pelvis", pelvis)
	# para el shader: dónde acaba la camiseta, dónde va el número y qué tan
	# clara es la textura de la ropa (para teñirla sin cambiar su brillo)
	var y2: float = (junta["spine_02"] as Vector3).y
	var y3: float = (junta["spine_03"] as Vector3).y
	raiz.set_meta("numero_espalda", Vector2(0.0, (y2 + y3) * 0.5 + 0.03))
	raiz.set_meta("numero_pecho", Vector2(0.09, y3 + 0.05))
	var lum := _lum_tela(arr, atlas)
	raiz.set_meta("lum_arriba", lum.x)
	raiz.set_meta("lum_abajo", lum.y)
	# luminancia media de la piel y del pelo: para teñirlos a un tono dado
	# (peatones variados, Protagonista moreno) sin perder el detalle
	raiz.set_meta("lum_piel", _lum_clase(arr, atlas, C.PIEL))
	raiz.set_meta("lum_pelo", _lum_clase(arr, atlas, C.PELO))
	raiz.set_meta("triangulos", tri)
	# centro de los ojos en reposo (ojeras de las criticos)
	var ojos := Vector3.ZERO
	var n_ojos := 0
	for i in (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size():
		if int((arr[Mesh.ARRAY_COLOR] as PackedColorArray)[i].r * 16.0 + 0.5) == C.OJOS:
			ojos += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i]
			n_ojos += 1
	if n_ojos > 0:
		raiz.set_meta("ojos", ojos / n_ojos)
	# estatura (m, ya con la escala de la variante): para normalizar peatones
	var alto := 0.0
	for p in arr[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		alto = maxf(alto, p.y)
	raiz.set_meta("altura", alto * k)
	print("  número a %.2f m, luminancia de la tela: arriba %.2f, abajo %.2f" % [(raiz.get_meta("numero_espalda") as Vector2).y, lum.x, lum.y])
	print("  pelvis %.3f m, escala de la variante %.3f" % [pelvis, k])
	var ps := PackedScene.new()
	ps.pack(raiz)
	ResourceSaver.save(ps, D + "cuerpo_%s.scn" % v)
	esc.free()


## Por vértice: 1 si su pieza de tela (componente conexa de la malla; los
## vértices vienen partidos en las costuras de UV) tiene la altura media arriba
## de la pelvis + 8 cm.
static func _islas_de_arriba(a: Array, a_raiz: Transform3D, y_pelvis: float) -> PackedByteArray:
	var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var padre := PackedInt32Array()
	padre.resize(pv.size())
	for i in pv.size():
		padre[i] = i
	var raiz := func(x: int) -> int:
		while padre[x] != x:
			padre[x] = padre[padre[x]]
			x = padre[x]
		return x
	for t in range(0, ix.size(), 3):
		var r0: int = raiz.call(ix[t])
		for k in [1, 2]:
			var r: int = raiz.call(ix[t + k])
			if r != r0:
				padre[r] = r0
	var suma := {}
	var cuenta := {}
	for i in pv.size():
		var r: int = raiz.call(i)
		suma[r] = suma.get(r, 0.0) + (a_raiz * pv[i]).y
		cuenta[r] = cuenta.get(r, 0) + 1
	var res := PackedByteArray()
	res.resize(pv.size())
	var islas_arriba := 0
	for r in suma:
		if suma[r] / cuenta[r] > y_pelvis + 0.08:
			islas_arriba += 1
	for i in pv.size():
		var r: int = raiz.call(i)
		res[i] = 1 if suma[r] / cuenta[r] > y_pelvis + 0.08 else 0
	print("    islas de tela: %d (%d de arriba)" % [suma.size(), islas_arriba])
	return res


## Luminancia media de la textura de la ropa (x = camiseta, y = pantalón),
## muestreada en los vértices: el shader tiñe con color × (lum / media).
func _lum_tela(arr: Array, atlas: Image) -> Vector2:
	var c := _cuadro("ropa")
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var suma := [0.0, 0.0]
	var n := [0, 0]
	for i in col.size():
		if int(col[i].r * 16.0 + 0.5) != C.ROPA:
			continue
		var u := uv[i].posmod(1.0)
		var px := atlas.get_pixel(c[0] + int(u.x * (c[2] - 1)), c[1] + int(u.y * (c[2] - 1)))
		var k := 0 if col[i].g > 0.5 else 1
		suma[k] += px.get_luminance()
		n[k] += 1
	return Vector2(suma[0] / maxi(n[0], 1), suma[1] / maxi(n[1], 1))


## Luminancia media del atlas en los vértices de una clase (piel, pelo).
func _lum_clase(arr: Array, atlas: Image, clase: int) -> float:
	var c := _cuadro(NOMBRE_CLASE[clase])
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var suma := 0.0
	var n := 0
	for i in col.size():
		if int(col[i].r * 16.0 + 0.5) != clase:
			continue
		var u := uv[i].posmod(1.0)
		var px := atlas.get_pixel(c[0] + int(u.x * (c[2] - 1)), c[1] + int(u.y * (c[2] - 1)))
		if clase == C.PELO and px.a < 0.5:
			continue
		suma += px.get_luminance()
		n += 1
	return suma / n if n > 0 else 0.5


## Cuadro de una clase en px del atlas en curso (CUADROS está en px de 2048).
func _cuadro(nc: String) -> Array:
	var c: Array = CUADROS[nc]
	return [c[0] * _lado / ATLAS, c[1] * _lado / ATLAS, c[2] * _lado / ATLAS]


## Proporción de tamaño MakeHuman / UAL alrededor del hueso `b`.
func _escala_de(b: int, junta: Dictionary) -> float:
	var p := _sk.get_bone_parent(b)
	if p < 0:
		return 1.0
	var nb := _sk.get_bone_name(b)
	var np := _sk.get_bone_name(p)
	if junta.has(nb) and junta.has(np):
		var largo_ual := _sk.get_bone_rest(b).origin.length()
		if largo_ual > 0.001:
			return (junta[nb] - junta[np] as Vector3).length() / largo_ual
	return _escala_de(p, junta)


## Clase de una malla de MakeHuman según su material/nombre.
static func _clase_de(mi: MeshInstance3D) -> int:
	var n := String(mi.name).to_lower().trim_prefix("human_").trim_prefix("human.")
	if n.begins_with("extra"):
		return C.EXTRA
	if n == "human" or n == "base" or n.contains("body"):
		return C.PIEL
	if n.contains("eyebrow"):
		return C.CEJAS
	if n.contains("low-poly") or n.contains("eye"):
		return C.OJOS
	if n.contains("shoe"):
		return C.ZAPATOS
	if n.begins_with("short0") or n.contains("hair") or n.begins_with("long") or n.begins_with("bob") \
			or n.begins_with("afro") or n.begins_with("ponytail") or n.begins_with("braid"):
		return C.PELO
	return C.ROPA


## Junta las mallas en una superficie: VERTEX/NORMAL (escena), UV original,
## COLOR = (clase/16, -, z de reposo + 0.5), UV2 = (x, y) de reposo (pose A),
## huesos remapeados al esqueleto de la UAL. Pinta cada textura en su cuadro
## del atlas.
func _unir(mallas: Array[MeshInstance3D], mh: Skeleton3D, a_raiz: Transform3D, atlas: Image, y_pelvis: float) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var huesos := PackedInt32Array()
	var pesos := PackedFloat32Array()
	var idx := PackedInt32Array()
	var puestos := {}
	for mi in mallas:
		var clase := _clase_de(mi)
		var a := mi.mesh.surface_get_arrays(0)
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var puv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var ph: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var pw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var k := ph.size() / pv.size()
		var sk: Skin = mi.skin
		# índice de bind de MakeHuman → hueso de la UAL
		var mapa := PackedInt32Array()
		for i in sk.get_bind_count():
			var nombre := String(sk.get_bind_name(i)) if sk.get_bind_name(i) != &"" else mh.get_bone_name(sk.get_bind_bone(i))
			var hb := _sk.find_bone(_de_mh(nombre))
			assert(hb >= 0, "hueso sin pareja: " + nombre)
			mapa.append(hb)
		var base := v.size()
		# ropa: cada isla de UV (pieza de tela) es de arriba (camiseta) o de
		# abajo (pantalón) según su altura media → COLOR.g
		var de_arriba := _islas_de_arriba(a, a_raiz, y_pelvis) if clase == C.ROPA else PackedByteArray()
		var umin := Vector2(INF, INF)
		var umax := -umin
		for i in pv.size():
			var p := a_raiz * pv[i]
			v.append(p)
			n.append((a_raiz.basis * pn[i]).normalized())
			uv.append(puv[i])
			umin = umin.min(puv[i])
			umax = umax.max(puv[i])
			uv2.append(Vector2(p.x, p.y))
			var g := 1.0 if de_arriba.size() > i and de_arriba[i] == 1 else 0.0
			if clase == C.EXTRA:
				g = float(String(mi.name).to_lower().get_slice("extra", 1).left(1).to_int()) / 8.0
			col.append(Color(float(clase) / 16.0, g, clampf(p.z + 0.5, 0.0, 1.0), 1.0))
			var lista := []
			for j in k:
				lista.append([pw[i * k + j], mapa[ph[i * k + j]]])
			lista.sort_custom(func(x, y): return x[0] > y[0])
			var suma := 0.0
			for j in 4:
				suma += lista[j][0]
			for j in 4:
				huesos.append(lista[j][1])
				pesos.append(lista[j][0] / maxf(suma, 0.0001))
		for i: int in a[Mesh.ARRAY_INDEX]:
			idx.append(base + i)
		print("  %s → %s: %d tri, UV %s..%s" % [mi.name, NOMBRE_CLASE[clase], (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, umin, umax])
		# textura a su cuadro
		var nc: String = NOMBRE_CLASE[clase]
		if clase != C.EXTRA and not puestos.has(nc):
			puestos[nc] = true
			var mat := mi.mesh.surface_get_material(0)
			if mi.get_surface_override_material(0):
				mat = mi.get_surface_override_material(0)
			var tex: Texture2D = (mat as BaseMaterial3D).albedo_texture if mat is BaseMaterial3D else null
			if tex:
				var img := tex.get_image()
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGBA8)
				var c := _cuadro(nc)
				img.resize(c[2], c[2], Image.INTERPOLATE_LANCZOS)
				atlas.blit_rect(img, Rect2i(0, 0, c[2], c[2]), Vector2i(c[0], c[1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_BONES] = huesos
	arr[Mesh.ARRAY_WEIGHTS] = pesos
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


static func _es_dedo(hueso: String) -> bool:
	for d in ["index", "middle", "ring", "pinky", "thumb"]:
		if hueso.begins_with(d):
			return true
	return false


## Rotación local de cada dedo al inicio de Punch_Jab (puño cerrado).
func _puno() -> Dictionary:
	var esc := _cargar("UAL1_Standard.glb")
	var ap: AnimationPlayer = esc.find_children("*", "AnimationPlayer", true, false)[0]
	var a := ap.get_animation("Punch_Jab")
	var r := {}
	for t in a.get_track_count():
		var hueso := String(a.track_get_path(t).get_concatenated_subnames())
		if _es_dedo(hueso) and a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			r[hueso] = a.rotation_track_interpolate(t, 0.0)
	esc.free()
	return r


func _animaciones() -> void:
	var fuentes := {}
	for i in [1, 2]:
		var esc := _cargar("UAL%d_Standard.glb" % i)
		var ap: AnimationPlayer = esc.find_children("*", "AnimationPlayer", true, false)[0]
		fuentes[i] = ap
	var lib := AnimationLibrary.new()
	for a in ANIMS:
		var ap: AnimationPlayer = fuentes[a[1]]
		var nueva := _limpiar(ap.get_animation(a[2]), a[3])
		lib.add_animation(a[0], nueva)
	# --- poses y animaciones hechas aquí
	lib.add_animation("guardia", _pose(lib.get_animation("jab"), 0.0))
	lib.add_animation("tirado", _pose(lib.get_animation("levantarse"), 0.0))
	var muerte := lib.get_animation("muerte")
	lib.add_animation("muerto", _pose(muerte, muerte.length))
	lib.add_animation("patada", _patada(lib.get_animation("guardia")))
	lib.add_animation("panico", _panico(lib.get_animation("correr")))
	# los golpes recibidos de la UAL apenas se notan: se exageran
	for g in ["golpe_pecho", "golpe_cabeza"]:
		lib.add_animation(g, _exagerar(lib.get_animation(g), 2.2))
	for nombre in lib.get_animation_list():
		var an := lib.get_animation(nombre)
		print("  ", nombre, ": ", snappedf(an.length, 0.01), " s, ", an.get_track_count(), " pistas", " (ciclo)" if an.loop_mode != Animation.LOOP_NONE else "")
	ResourceSaver.save(lib, D + "animaciones.res", ResourceSaver.FLAG_COMPRESS)


## Copia con pistas "Esqueleto:<hueso>": solo rotaciones (y la posición de la
## pelvis, escalada a este cuerpo). Sin el hueso raíz.
func _limpiar(a: Animation, ciclo: bool) -> Animation:
	var b := Animation.new()
	b.length = a.length
	b.loop_mode = Animation.LOOP_LINEAR if ciclo else Animation.LOOP_NONE
	for t in a.get_track_count():
		var hueso := String(a.track_get_path(t).get_concatenated_subnames())
		var tipo := a.track_get_type(t)
		if hueso == "root" or _sk.find_bone(hueso) < 0 or _es_dedo(hueso):
			continue
		if tipo == Animation.TYPE_POSITION_3D and hueso != "pelvis":
			continue
		if tipo != Animation.TYPE_ROTATION_3D and tipo != Animation.TYPE_POSITION_3D:
			continue
		var nt := b.add_track(tipo)
		b.track_set_path(nt, NodePath("Esqueleto:" + hueso))
		b.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
		b.track_set_interpolation_loop_wrap(nt, ciclo)
		for k in a.track_get_key_count(t):
			var val: Variant = a.track_get_key_value(t, k)
			if tipo == Animation.TYPE_POSITION_3D:
				val = (val as Vector3) * _escala_pelvis
			b.track_insert_key(nt, a.track_get_key_time(t, k), val)
	return b


## Pose fija (un cuadro de `a` en el tiempo `t`), en ciclo.
func _pose(a: Animation, t: float) -> Animation:
	var b := Animation.new()
	b.length = 0.1
	b.loop_mode = Animation.LOOP_LINEAR
	for i in a.get_track_count():
		var nt := b.add_track(a.track_get_type(i))
		b.track_set_path(nt, a.track_get_path(i))
		var val: Variant
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			val = a.rotation_track_interpolate(i, t)
		else:
			val = a.position_track_interpolate(i, t)
		b.track_insert_key(nt, 0.0, val)
	return b


## Rotación local de cada hueso en la pose `a`@t (o la de reposo).
func _locales(a: Animation, t: float) -> Dictionary:
	var r := {}
	for b in _sk.get_bone_count():
		r[_sk.get_bone_name(b)] = _sk.get_bone_rest(b).basis.get_rotation_quaternion()
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			r[String(a.track_get_path(i).get_concatenated_subnames())] = a.rotation_track_interpolate(i, t)
	return r


## Rotación global (espacio del modelo) de `hueso` con las locales `loc`.
func _global(loc: Dictionary, hueso: int) -> Quaternion:
	var q := Quaternion.IDENTITY
	var b := hueso
	while b >= 0:
		q = (loc[_sk.get_bone_name(b)] as Quaternion) * q
		b = _sk.get_bone_parent(b)
	return q


func _pista(a: Animation, hueso: String) -> int:
	var i := a.find_track(NodePath("Esqueleto:" + hueso), Animation.TYPE_ROTATION_3D)
	if i < 0:
		i = a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(i, NodePath("Esqueleto:" + hueso))
	return i


## Patada frontal con la derecha (no viene en las bibliotecas): desde la
## guardia, recoge la rodilla, estira, sostiene y regresa; el torso se echa
## para atrás. Rotaciones en el espacio del modelo (eje X = de lado).
func _patada(guardia: Animation) -> Animation:
	var a := Animation.new()
	a.length = 0.6
	var base := _locales(guardia, 0.0)
	# [tiempo, muslo (rad hacia adelante), rodilla (rad doblada), torso (rad atrás)]
	var claves := [[0.0, 0.0, 0.0, 0.0], [0.15, 1.15, 1.6, 0.12], [0.27, 1.45, 0.1, 0.3],
		[0.38, 1.4, 0.15, 0.3], [0.5, 0.5, 0.9, 0.1], [0.6, 0.0, 0.0, 0.0]]
	# todas las pistas de la guardia, fijas
	for i in guardia.get_track_count():
		var nt := a.add_track(guardia.track_get_type(i))
		a.track_set_path(nt, guardia.track_get_path(i))
		var val: Variant = guardia.track_get_key_value(i, 0)
		for c in claves:
			a.track_insert_key(nt, c[0], val)
	var muslo := _sk.find_bone("thigh_r")
	var pierna := _sk.find_bone("calf_r")
	var espalda := _sk.find_bone("spine_01")
	var t_muslo := _pista(a, "thigh_r")
	var t_pierna := _pista(a, "calf_r")
	var t_espalda := _pista(a, "spine_01")
	for k in claves.size():
		var c: Array = claves[k]
		var loc := base.duplicate()
		# torso hacia atrás
		var g_padre := _global(loc, _sk.get_bone_parent(espalda))
		var g := _global(loc, espalda)
		var g2 := Quaternion(Vector3.RIGHT, -c[3]) * g
		loc["spine_01"] = g_padre.inverse() * g2
		# muslo adelante (alrededor del eje X del modelo; -X sube la pierna al frente)
		g_padre = _global(loc, _sk.get_bone_parent(muslo))
		var gm := _global(base, muslo)
		var gm2 := Quaternion(Vector3.RIGHT, -c[1]) * gm
		loc["thigh_r"] = g_padre.inverse() * gm2
		var gp := _global(base, pierna)
		var gp2 := Quaternion(Vector3.RIGHT, -c[1] + c[2]) * gp
		loc["calf_r"] = gm2.inverse() * gp2
		for par in [[t_muslo, "thigh_r"], [t_pierna, "calf_r"], [t_espalda, "spine_01"]]:
			var tr: int = par[0]
			var j := a.track_find_key(tr, c[0], Animation.FIND_MODE_APPROX)
			if j >= 0:
				a.track_set_key_value(tr, j, loc[par[1]])
			else:
				a.track_insert_key(tr, c[0], loc[par[1]])
	return a


## Huida en pánico (no viene en las bibliotecas): `correr` repetido 3 veces
## con los brazos arriba tapándose la cabeza (temblando) y una volteada para
## atrás por ciclo largo. Rotaciones en el espacio del modelo con la pose T de
## referencia, así siguen la inclinación del torso de la carrera.
func _panico(correr: Animation) -> Animation:
	const VUELTAS := 3
	const PASOS := 36
	var largo := correr.length * VUELTAS
	var a := Animation.new()
	a.length = largo
	a.loop_mode = Animation.LOOP_LINEAR
	var t_pose := _locales(Animation.new(), 0.0)
	var propios := {}
	for lado in ["l", "r"]:
		for h in ["upperarm_", "lowerarm_", "hand_"]:
			propios[h + lado] = true
	for h in ["neck_01", "Head"]:
		propios[h] = true
	# pistas de la carrera (menos las que se rehacen), en el ciclo largo
	for i in correr.get_track_count():
		var hueso := String(correr.track_get_path(i).get_concatenated_subnames())
		var tipo := correr.track_get_type(i)
		if tipo == Animation.TYPE_ROTATION_3D and propios.has(hueso) and hueso != "neck_01" and hueso != "Head":
			continue
		var nt := a.add_track(tipo)
		a.track_set_path(nt, correr.track_get_path(i))
		for k in PASOS + 1:
			var t := largo * k / PASOS
			var tc := fmod(t, correr.length) if k < PASOS else 0.0
			var val: Variant = correr.rotation_track_interpolate(i, tc) if tipo == Animation.TYPE_ROTATION_3D else correr.position_track_interpolate(i, tc)
			a.track_insert_key(nt, t, val)
	for lado in ["l", "r"]:
		var sx := 1.0 if lado == "l" else -1.0   # el brazo izquierdo apunta a +X en pose T
		var hb := _sk.find_bone("upperarm_" + lado)
		var cb := _sk.find_bone("lowerarm_" + lado)
		var mb := _sk.find_bone("hand_" + lado)
		var t_brazo := _pista(a, "upperarm_" + lado)
		var t_ante := _pista(a, "lowerarm_" + lado)
		var t_mano := _pista(a, "hand_" + lado)
		var gp := _global(t_pose, _sk.get_bone_parent(hb))
		var gh := _global(t_pose, hb)
		var gc := _global(t_pose, cb)
		var gm := _global(t_pose, mb)
		for k in PASOS + 1:
			var t := largo * k / PASOS
			var tiembla := sin(t * 23.0 + sx) * 0.08
			var dir_brazo := Vector3(0.45 * sx, 0.8 + tiembla, 0.35).normalized()
			var dir_ante := Vector3(-0.75 * sx, 0.45, 0.25 - tiembla).normalized()
			var g1 := Quaternion(Vector3(sx, 0, 0), dir_brazo) * gh
			var g2 := Quaternion(Vector3(sx, 0, 0), dir_ante) * gc
			var g3 := Quaternion(Vector3(sx, 0, 0), dir_ante) * gm
			a.track_insert_key(t_brazo, t, gp.inverse() * g1)
			a.track_insert_key(t_ante, t, g1.inverse() * g2)
			a.track_insert_key(t_mano, t, g2.inverse() * g3)
	# volteada para atrás (sobre el hombro izquierdo) a la mitad del ciclo largo
	for h in ["neck_01", "Head"]:
		var b := _sk.find_bone(h)
		var tr := _pista(a, h)
		var gpad := _global(t_pose, _sk.get_bone_parent(b))
		for k in a.track_get_key_count(tr):
			var t := a.track_get_key_time(tr, k)
			var giro := pow(maxf(sin(TAU * t / largo), 0.0), 2.0) * deg_to_rad(55.0)
			var q: Quaternion = a.track_get_key_value(tr, k)
			var conj := gpad.inverse() * Quaternion(Vector3.UP, giro) * gpad
			a.track_set_key_value(tr, k, conj * q)
	return a


## Exagera una animación: cada rotación se aleja de su primer cuadro `k` veces
## (en el espacio de rotaciones), y la pelvis se mueve `k` veces más.
func _exagerar(fuente: Animation, k: float) -> Animation:
	var a := fuente.duplicate(true) as Animation
	for i in a.get_track_count():
		var n := a.track_get_key_count(i)
		if n < 2:
			continue
		var tipo := a.track_get_type(i)
		var v0: Variant = a.track_get_key_value(i, 0)
		for j in range(1, n):
			if tipo == Animation.TYPE_ROTATION_3D:
				var q0: Quaternion = v0
				var d: Quaternion = q0.inverse() * (a.track_get_key_value(i, j) as Quaternion)
				if d.w < 0.0:
					d = -d
				a.track_set_key_value(i, j, q0 * Quaternion(d.log().x * k, d.log().y * k, d.log().z * k, 0.0).exp())
			elif tipo == Animation.TYPE_POSITION_3D:
				var p0: Vector3 = v0
				a.track_set_key_value(i, j, p0 + ((a.track_get_key_value(i, j) as Vector3) - p0) * k)
	return a
