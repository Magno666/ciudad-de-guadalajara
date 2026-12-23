class_name RivalesParodia
extends Resource
## Rivales del modo «Modo libre»: creadores de contenido que
## salen con NOMBRE PARODIA (nunca el real), sin cara de foto ni datos
## personales. Sus frases son SOLO las aprobadas por el autor (2026-12-20); no se
## inventan otras. Las usan las misiones (recursos/personajes/rivales.tres):
##   - diálogos: «Rival Uno: {rival:2}» = su 2.ª frase; «{rival}» = una al azar;
##   - criticos con nombre (PasoMision.criticos_rivales);
##   - nombres sobre los carros de una carrera (PasoMision.rivales_carrera).

## nombre → PackedStringArray de frases (en orden: {rival:1} es la primera).
@export var frases: Dictionary = {}
## nombre → color del letrero (criticos) y del nombre en los diálogos.
@export var colores: Dictionary = {}


func tiene(nombre: String) -> bool:
	return frases.has(nombre)


## Frase `n` (desde 1) de `nombre`; n <= 0 = una al azar con `azar`.
func frase(nombre: String, n: int, azar: RandomNumberGenerator) -> String:
	var lista: PackedStringArray = frases.get(nombre, PackedStringArray())
	if lista.is_empty():
		return ""
	if n >= 1 and n <= lista.size():
		return lista[n - 1]
	return lista[azar.randi_range(0, lista.size() - 1)]


func color(nombre: String, si_no: Color) -> Color:
	return colores.get(nombre, si_no)
