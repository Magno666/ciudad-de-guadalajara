class_name Garaje
extends RefCounted
## Lo que el jugador tiene comprado (se guarda como ConfigFile, escritura atómica):
## - user://garaje.cfg: carros (modelo, color, mejoras), guaridas compradas y
##   la guarida activa (punto de aparición / estacionamiento).
## - user://economia.cfg: ropa del jugador y stats del gimnasio.

var ruta_garaje: String
var ruta_jugador: String
## [{id, modelo, color: Color, motor, frenos, suspension, casa: Vector4 (agencia donde se compró: x, z, nx, nz)}]
var carros: Array[Dictionary] = []
var guaridas: PackedStringArray = PackedStringArray()
var guarida_activa := ""
var ropa := {}            ## "camiseta" -> Color …
var stats := {}           ## "resistencia" -> int …
var energia := 0          ## lo último que comiste (hook para la vida del combate)
var _siguiente := 1


func _init(garaje: String, jugador: String) -> void:
	ruta_garaje = garaje
	ruta_jugador = jugador
	cargar()


func cargar() -> void:
	carros.clear()
	var c := ConfigFile.new()
	if c.load(ruta_garaje) == OK:
		_siguiente = int(c.get_value("garaje", "siguiente", 1))
		guaridas = PackedStringArray(c.get_value("garaje", "guaridas", PackedStringArray()))
		guarida_activa = str(c.get_value("garaje", "guarida_activa", ""))
		for s in c.get_sections():
			if not s.begins_with("carro_"):
				continue
			carros.append({
				"id": s, "modelo": str(c.get_value(s, "modelo", "sedan")),
				"color": c.get_value(s, "color", Color(0.75, 0.1, 0.1)),
				"motor": int(c.get_value(s, "motor", 0)), "frenos": int(c.get_value(s, "frenos", 0)),
				"suspension": int(c.get_value(s, "suspension", 0))})
			if c.has_section_key(s, "casa"):
				carros[-1]["casa"] = c.get_value(s, "casa")
	var j := ConfigFile.new()
	if j.load(ruta_jugador) == OK:
		if j.has_section("ropa"):
			for k in j.get_section_keys("ropa"):
				ropa[k] = j.get_value("ropa", k)
		if j.has_section("stats"):
			for k in j.get_section_keys("stats"):
				stats[k] = int(j.get_value("stats", k))
		energia = int(j.get_value("salud", "energia", 0))


func guardar() -> void:
	var c := ConfigFile.new()
	c.set_value("garaje", "siguiente", _siguiente)
	c.set_value("garaje", "guaridas", guaridas)
	c.set_value("garaje", "guarida_activa", guarida_activa)
	for car in carros:
		for k in ["modelo", "color", "motor", "frenos", "suspension", "casa"]:
			if car.has(k):
				c.set_value(car["id"], k, car[k])
	_escribir(c, ruta_garaje)
	var j := ConfigFile.new()
	for k in ropa:
		j.set_value("ropa", k, ropa[k])
	for k in stats:
		j.set_value("stats", k, stats[k])
	j.set_value("salud", "energia", energia)
	_escribir(j, ruta_jugador)


func _escribir(c: ConfigFile, ruta: String) -> void:
	var tmp := ruta + ".tmp"
	if c.save(tmp) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(ruta))


func nuevo_carro(modelo: String, color: Color) -> Dictionary:
	var car := {"id": "carro_%d" % _siguiente, "modelo": modelo, "color": color, "motor": 0, "frenos": 0, "suspension": 0}
	_siguiente += 1
	carros.append(car)
	guardar()
	return car


func carro(id: String) -> Dictionary:
	for car in carros:
		if car["id"] == id:
			return car
	return {}


func tiene_guarida(id: String) -> bool:
	return guaridas.has(id)


func stat(nombre: String) -> int:
	return int(stats.get(nombre, 0))
