class_name RutaCarrera
extends Resource
## Una carrera clandestina: trazo por calles reales y sus puntos de control.
## Los archivos recursos/carreras/ruta_*.tres los escribe
## scripts/carreras/generar_rutas.py a partir de mapa/intermedio/ (no a mano).
## Todo en coordenadas REALES del mapa (Vector2 = x, z; origen = Catedral).

@export var nombre := "Carrera"
## Eje de la calle, punto por punto (el inicio de la carrera es el primero).
@export var trazo := PackedVector2Array()
## Ancho de la calle en cada punto del trazo (m).
@export var anchos := PackedFloat32Array()
## Puntos de control como distancia (m) sobre el trazo; el último es la meta.
@export var controles := PackedFloat32Array()
@export var premio_dinero := 500
@export var premio_seguidores := 10
## Cuántos rivales (-1 = los de ConfigCarreras.rivales; 0 = contra reloj, solo).
## Lo pone una misión (PasoMision.rivales_carrera) en su copia recortada de la ruta.
@export var rivales := -1
## Nombre que flota sobre cada rival (vacío = sin letrero). Si trae nombres y
## `rivales` es -1, corren tantos rivales como nombres (máx. 3).
@export var nombres_rivales := PackedStringArray()

var _acum := PackedFloat32Array()


## Distancia acumulada hasta cada punto del trazo (se calcula una vez).
func acumulado() -> PackedFloat32Array:
	if _acum.size() != trazo.size():
		_acum.resize(trazo.size())
		var s := 0.0
		for i in trazo.size():
			if i > 0:
				s += trazo[i - 1].distance_to(trazo[i])
			_acum[i] = s
	return _acum


func largo() -> float:
	var a := acumulado()
	return a[a.size() - 1] if a.size() > 0 else 0.0


## Índice del tramo (i → i+1) donde cae la distancia `s`.
func tramo_en(s: float) -> int:
	var a := acumulado()
	var lo := 0
	var hi := a.size() - 2
	if hi < 0:
		return 0
	while lo < hi:
		var m := (lo + hi + 1) >> 1
		if a[m] <= s:
			lo = m
		else:
			hi = m - 1
	return lo


func punto_en(s: float) -> Vector2:
	var a := acumulado()
	s = clampf(s, 0.0, largo())
	var i := tramo_en(s)
	var l := a[i + 1] - a[i]
	return trazo[i].lerp(trazo[i + 1], (s - a[i]) / l) if l > 0.001 else trazo[i]


func direccion_en(s: float) -> Vector2:
	var i := tramo_en(clampf(s, 0.0, largo()))
	var d := trazo[i + 1] - trazo[i]
	return d.normalized() if d.length_squared() > 0.0001 else Vector2(0, -1)


func ancho_en(s: float) -> float:
	var i := tramo_en(clampf(s, 0.0, largo()))
	return anchos[i] if i < anchos.size() else 10.0


## Proyecta `p` sobre el trazo buscando solo en los tramos [desde, desde+cuantos].
## Devuelve Vector2(s, distancia al trazo).
func proyectar(p: Vector2, desde: int = 0, cuantos: int = 100000) -> Vector2:
	var a := acumulado()
	var mejor := Vector2(0.0, INF)
	var fin := mini(trazo.size() - 1, desde + cuantos + 1)
	for i in range(maxi(desde, 0), fin):
		var q := Geometry2D.get_closest_point_to_segment(p, trazo[i], trazo[i + 1])
		var d := q.distance_to(p)
		if d < mejor.y:
			mejor = Vector2(a[i] + trazo[i].distance_to(q), d)
	return mejor


## Ángulo (rad) con que dobla el trazo en el punto `j` (+ = a la derecha).
func angulo_en(j: int) -> float:
	if j <= 0 or j >= trazo.size() - 1:
		return 0.0
	var d1 := trazo[j] - trazo[j - 1]
	var d2 := trazo[j + 1] - trazo[j]
	if d1.length_squared() < 0.0001 or d2.length_squared() < 0.0001:
		return 0.0
	return d1.angle_to(d2)


## Cuánto dobla el trazo alrededor del punto `j`: suma de los ángulos de los
## puntos a menos de `ventana` m (una vuelta partida en dos dobleces cortos
## cuenta como una sola).
func angulo_efectivo(j: int, ventana: float) -> float:
	var a := acumulado()
	var total := angulo_en(j)
	var k := j - 1
	while k > 0 and a[j] - a[k] < ventana:
		total += angulo_en(k)
		k -= 1
	k = j + 1
	while k < trazo.size() - 1 and a[k] - a[j] < ventana:
		total += angulo_en(k)
		k += 1
	return total


## Velocidad máxima (m/s) en cada punto del trazo para un piloto: baja en las
## vueltas según el ángulo y se adelanta el frenado con `desaceleracion`.
func perfil_velocidad(v_max: float, v_vuelta: float, desaceleracion: float, ventana := 15.0) -> PackedFloat32Array:
	var n := trazo.size()
	var v := PackedFloat32Array()
	v.resize(n)
	for i in n:
		v[i] = v_max
		if i > 0 and i < n - 1:
			var ang := absf(angulo_efectivo(i, ventana))   # 0 = recto, PI/2 = vuelta en L
			v[i] = lerpf(v_max, v_vuelta, clampf(ang / (PI * 0.5), 0.0, 1.0))
			if ang > PI * 0.5:
				v[i] = v_vuelta * maxf(0.5, 1.0 - (ang - PI * 0.5) / PI)
	var a := acumulado()
	for i in range(n - 2, -1, -1):
		var d := a[i + 1] - a[i]
		v[i] = minf(v[i], sqrt(v[i + 1] * v[i + 1] + 2.0 * desaceleracion * d))
	return v


## Velocidad objetivo a la distancia `s` con un perfil de perfil_velocidad()
## (la que deja frenar a tiempo para el siguiente punto; quien llama la topa).
func velocidad_en(perfil: PackedFloat32Array, s: float, desaceleracion: float) -> float:
	var a := acumulado()
	var i := tramo_en(clampf(s, 0.0, largo()))
	var falta := maxf(a[i + 1] - s, 0.0)
	return sqrt(perfil[i + 1] * perfil[i + 1] + 2.0 * desaceleracion * falta)


## Transform de un carro parado en el punto REAL `p` mirando hacia `dir` (x, z),
## a `alto` m sobre el terreno (relieve, docs/relieve.md) e inclinado con la
## pendiente. `org` = Ciudad.origen en x, z (devuelve coordenadas de escena).
static func sobre_piso(p: Vector2, dir: Vector2, alto: float, org: Vector2) -> Transform3D:
	var n := Relieve.normal(p.x, p.y)
	var adelante := Vector3(dir.x, 0.0, dir.y)
	adelante = (adelante - n * adelante.dot(n)).normalized()
	if adelante.is_zero_approx():
		adelante = Vector3(dir.x, 0.0, dir.y).normalized()
		n = Vector3.UP
	return Transform3D(Basis.looking_at(adelante, n),
		Vector3(p.x - org.x, Relieve.altura(p.x, p.y) + alto, p.y - org.y))
