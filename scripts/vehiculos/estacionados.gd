extends Node3D
## Carros estacionados junto a la banqueta cerca de la aparición del jugador
## (para probar el manejo) y responsable de recorrer TODOS los vehículos
## (grupo "vehiculos") cuando la ciudad recentra el origen.
##
## Cómo encuentra lugar: cada franja de banqueta (meta "banquetas" del cuadro)
## tiene enfrente, a 5-30 m y paralela, la banqueta del otro lado de la calle;
## el carro va pegado a la guarnición del lado de esa calle, mirando de modo
## que la banqueta le quede a la derecha.

@export var escena_carro: PackedScene = preload("res://escenas/vehiculos/Carro.tscn")
## Un carro por modelo, en este orden (del más cercano a la aparición al más lejano).
@export var modelos: Array[PackedScene] = []
@export var radio_busqueda: float = 90.0     ## m alrededor de la aparición
@export var separacion: float = 9.0          ## m mínimos entre carros estacionados
@export var libre_aparicion: float = 5.0     ## m sin carros alrededor del jugador al aparecer
@export var ancho_banqueta: float = 2.5      ## m (igual que el mapa: relleno.banqueta_m)
@export var hueco_guarnicion: float = 0.35   ## m entre la llanta y la guarnición
@export var largo_min_tramo: float = 8.0     ## m de banqueta para caber
@export var paso: float = 6.0                ## m entre lugares candidatos a lo largo de la banqueta
@export var libre_esquina: float = 4.0       ## m sin estacionar en las puntas del tramo (cruceros)

@onready var _ciudad: Ciudad = get_parent().get_node("Ciudad")


func _ready() -> void:
	_ciudad.origen_movido.connect(_recorrer)
	# los cuadros los carga Mundo._ready (después de este nodo) y la física
	# necesita un cuadro para registrarlos
	await get_tree().physics_frame
	await get_tree().physics_frame
	# En la web los cuadros cargan en hilos y tardan más: esperar a que estén
	# (antes se estacionaba sobre un mapa vacío y no salía ningún carro).
	var limite := Time.get_ticks_msec() + 15000
	while (_ciudad.cuadros_cargados() == 0 or _ciudad.cuadros_pendientes() > 0) and Time.get_ticks_msec() < limite:
		await get_tree().create_timer(0.2).timeout
	await get_tree().physics_frame
	await get_tree().physics_frame
	estacionar_cerca(_ciudad.aparicion)


## El mundo se recorrió `d`: los vehículos guardan posición global, se recorren.
func _recorrer(d: Vector3) -> void:
	for v in get_tree().get_nodes_in_group("vehiculos"):
		if v.has_method("recorrer"):
			v.recorrer(d)
		else:
			(v as Node3D).global_position -= d


func estacionar_cerca(centro: Vector3) -> void:
	var lugares := _lugares(centro)
	var puestos: Array[Vector3] = []
	var i := 0
	for l in lugares:
		if i >= modelos.size():
			break
		var orilla: Vector3 = l[0]
		var lejos := true
		for p in puestos:
			if p.distance_to(orilla) < separacion:
				lejos = false
		if not lejos:
			continue
		if not _hay_banqueta(orilla, l[2]):
			continue
		var c: Carro = escena_carro.instantiate()
		c.modelo = modelos[i]
		add_child(c)
		# pegado a la guarnición según el ancho del modelo
		var pos: Vector3 = orilla + (l[2] as Vector3) * (hueco_guarnicion + c.mitad.x)
		pos.y = _ciudad.altura_escena(pos) + 0.15
		# con la pendiente de la calle (alturas bajo los ejes)
		var ad: Vector3 = l[1]
		var dh := _ciudad.altura_escena(pos + ad * 1.4) - _ciudad.altura_escena(pos - ad * 1.4)
		c.global_transform = Transform3D(Basis.looking_at(Vector3(ad.x, dh / 2.8, ad.z), Vector3.UP), pos)
		if not _cabe(c):
			c.queue_free()
			continue
		puestos.append(orilla)
		i += 1
	print("estacionados: %d carros (de %d lugares)" % [i, lugares.size()])


## [[orilla de la guarnición, adelante, hacia la calle], ...] por cercanía a `centro`.
func _lugares(centro: Vector3) -> Array:
	var tramos: Array = []
	var cuadros := _ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for j in range(0, pts.size() - 1, 2):
			var a := nodo.to_global(pts[j])
			var b := nodo.to_global(pts[j + 1])
			var medio := (a + b) * 0.5
			if medio.distance_to(centro) < radio_busqueda and a.distance_to(b) >= largo_min_tramo:
				tramos.append([a, b])
	var lugares: Array = []
	for t in tramos:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var dir := (b - a).slide(Vector3.UP).normalized()
		var medio := (a + b) * 0.5
		var n := _lado_calle(medio, dir, tramos)
		if n == Vector3.ZERO:
			continue
		# la banqueta a la derecha del carro: derecha = adelante × arriba
		var adelante := dir if dir.cross(Vector3.UP).dot(-n) > 0.0 else -dir
		var largo := a.distance_to(b)
		var s := libre_esquina + 2.5
		while s <= largo - libre_esquina - 2.5:
			var orilla := a + (b - a) * (s / largo) + n * (ancho_banqueta * 0.5)
			orilla.y = _ciudad.altura_escena(orilla) + 0.15  # sobre la calle (relieve)
			if orilla.distance_to(centro) >= libre_aparicion:
				lugares.append([orilla, adelante, n])
			s += paso
	lugares.sort_custom(func(x, y): return (x[0] as Vector3).distance_to(centro) < (y[0] as Vector3).distance_to(centro))
	return lugares


## Hacia dónde queda la calle desde la banqueta (normal horizontal), buscando la
## banqueta de enfrente; ZERO si no hay.
func _lado_calle(medio: Vector3, dir: Vector3, tramos: Array) -> Vector3:
	var perp := Vector3(-dir.z, 0, dir.x)
	for t in tramos:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var d2 := (b - a).slide(Vector3.UP).normalized()
		if absf(d2.dot(dir)) < 0.98:
			continue
		var s := (medio - a).slide(Vector3.UP).dot(d2)
		if s < 0.0 or s > a.distance_to(b):
			continue  # no está enfrente
		var dist := (a - medio).slide(Vector3.UP).dot(perp)
		if absf(dist) > 5.0 and absf(dist) < 30.0:
			return perp * signf(dist)
	return Vector3.ZERO


## Que de verdad haya banqueta junto a la orilla (y no una pared: hay franjas
## que dan a otra calle detrás de los edificios).
func _hay_banqueta(orilla: Vector3, n: Vector3) -> bool:
	var espacio := get_world_3d().direct_space_state
	var sobre := orilla - n * (ancho_banqueta * 0.5)
	var piso := _ciudad.altura_escena(sobre)  # relieve: la banqueta va 0.26 sobre el terreno
	sobre.y = piso
	var abajo := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(sobre + Vector3.UP * 3.0, sobre + Vector3.DOWN))
	if abajo.is_empty() or (abajo.position as Vector3).y - piso < 0.18 or (abajo.position as Vector3).y - piso > 0.4:
		return false
	# de la calle a la banqueta, a la altura del carro, sin pared en medio
	var calle := orilla + n * 2.0 + Vector3.UP * 0.8
	return espacio.intersect_ray(PhysicsRayQueryParameters3D.create(calle, sobre + Vector3.UP * 0.8)).is_empty()


## Que no esté metido en un edificio, poste u otro carro.
func _cabe(c: Carro) -> bool:
	var col := c.get_node("Colision") as CollisionShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = col.shape
	q.transform = c.global_transform * col.transform
	q.exclude = [c.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
