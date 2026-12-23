class_name VersionJuego
## Versión del juego, leída de res://recursos/version.json (un parche la trae
## nueva). Se lee después de que el Actualizador montó el parche.

const RUTA := "res://recursos/version.json"
static var _datos: Dictionary = {}


static func _leer() -> Dictionary:
	if _datos.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
		_datos = v if v is Dictionary else {"version": 0, "base": 0}
	return _datos


static func version() -> int:
	return int(_leer().get("version", 0))


static func base() -> int:
	return int(_leer().get("base", 0))


## Para que el Actualizador relea después de montar un parche.
static func olvidar() -> void:
	_datos = {}
