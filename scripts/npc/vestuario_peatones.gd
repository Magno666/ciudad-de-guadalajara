extends RefCounted
class_name VestuarioPeatones
## Viste a los peatones sin multiplicar los draw calls:
## - las 9 piezas del cuerpo son LAS MISMAS para todos los tipos (malla del
##   modelo con zonas de ropa en UV), con un shader que pinta cada zona con la
##   fila de paleta de la persona (INSTANCE_CUSTOM.x);
## - la paleta es una textura chica: por cada tipo, `variantes_por_tipo` filas
##   con colores al azar de sus listas (TipoPeaton);
## - los accesorios van en 2 mallas extra (torso y mano) y se encienden por
##   persona con una máscara de bits (INSTANCE_CUSTOM.y);
## - estatura y complexión: escala por instancia (se aplica a la raíz).
## Total: 9 + 2 MultiMesh para cualquier mezcla de tipos.

const Acc := preload("res://scripts/npc/accesorios_peaton.gd")
const Z := ModeloVecino.Zona
const COLUMNAS := 32  ## una por zona (ModeloVecino.Zona); la 31 marca el uniforme
const SHADER := preload("res://recursos/peatones/peaton.gdshader")

var config: ConfigPeatones
var material: ShaderMaterial
var paleta: ImageTexture
## La paleta en la CPU (PeatonesRealistas lee de aquí los colores de cada
## persona para vestir su personaje realista).
var imagen: Image
## filas[t] = filas de la paleta del tipo t
var filas: Array[PackedInt32Array] = []
var _pesos := PackedFloat32Array()


func _init(c: ConfigPeatones, semilla := 18) -> void:
	config = c
	var azar := RandomNumberGenerator.new()
	azar.seed = semilla  # paleta estable entre corridas (las personas sí van al azar)
	var tipos := config.tipos
	var alto := 1 + tipos.size() * config.variantes_por_tipo
	var img := Image.create(COLUMNAS, alto, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var suma := 0.0
	for t in tipos.size():
		var tipo: TipoPeaton = tipos[t]
		var lista := PackedInt32Array()
		for v in config.variantes_por_tipo:
			var f := 1 + t * config.variantes_por_tipo + v
			_fila(img, f, tipo, azar)
			lista.append(f)
		filas.append(lista)
		suma += maxf(tipo.peso, 0.0)
		_pesos.append(suma)
	if alto > 1:  # fila 0 (quien no se vistió): como la primera variante
		for x in COLUMNAS:
			img.set_pixel(x, 0, img.get_pixel(x, 1))
	imagen = img
	paleta = ImageTexture.create_from_image(img)
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("paleta", paleta)


func _fila(img: Image, f: int, t: TipoPeaton, azar: RandomNumberGenerator) -> void:
	var piel := _uno(t.piel if not t.piel.is_empty() else config.tonos_piel, azar, Color("b98569"))
	var pelo := _uno(t.pelo if not t.pelo.is_empty() else config.tonos_pelo, azar, Color("302824"))
	var playera := _uno(t.playera, azar, Color("e8e4da"))
	var detalle := _uno(t.detalle, azar, playera.darkened(0.25))
	var pantalon := _uno(t.pantalon, azar, Color("39465a"))
	var calcetas := _uno(t.calcetas, azar, piel)
	var col := {
		Z.PIEL: piel, Z.PELO: pelo, Z.PLAYERA: playera, Z.DETALLE: detalle,
		Z.MANGA: playera if t.mangas_largas else piel,
		Z.PUNO: detalle if t.mangas_largas else piel,
		Z.PANTALON: pantalon,
		Z.RODILLA: piel if t.piernas_descubiertas else pantalon,
		Z.CALCETA: calcetas if t.piernas_descubiertas else pantalon,
		Z.ZAPATO: _uno(t.zapatos, azar, Color("2a2624")),
		Z.ACC_A: _uno(t.accesorio_a, azar, Color("8c6a3c")),
		Z.ACC_B: _uno(t.accesorio_b, azar, Color("3a2e24")),
		Z.OJO: Color("ded6c6"), Z.BOCA: Color("80513f"), Z.PUPILA: Color("302824"),
		Z.LENTES: Color("1b1c1f"), Z.UNIF_MARINO: detalle, Z.UNIF_OCRE: _uno(t.vivos, azar, Color("b98c4e")),
	}
	for z in col:
		img.set_pixel(z, f, col[z])
	img.set_pixel(COLUMNAS - 1, f, Color.RED if t.uniforme_original else Color.BLACK)


func _uno(lista: PackedColorArray, azar: RandomNumberGenerator, si_no: Color) -> Color:
	return lista[azar.randi_range(0, lista.size() - 1)] if not lista.is_empty() else si_no


## Elige tipo, paleta, accesorios y tamaño para una persona nueva (claves
## "tipo", "fila", "acc_torso", "acc_mano", "escala").
func vestir(p: Dictionary, azar: RandomNumberGenerator) -> void:
	if filas.is_empty():
		p.tipo = -1
		p.fila = 0
		p.acc_torso = 0
		p.acc_mano = 0
		p.escala = Vector3.ONE
		return
	var r := azar.randf() * _pesos[-1]
	var t := 0
	while t < _pesos.size() - 1 and r >= _pesos[t]:
		t += 1
	var tipo: TipoPeaton = config.tipos[t]
	p.tipo = t
	p.fila = filas[t][azar.randi_range(0, filas[t].size() - 1)]
	var lleva := tipo.accesorios.duplicate()
	for a in tipo.accesorios_azar:
		if azar.randf() < tipo.probabilidad_azar:
			lleva.append(a)
	p.acc_torso = Acc.mascara(lleva, Acc.TORSO)
	p.acc_mano = Acc.mascara(lleva, Acc.MANO)
	var alto := azar.randf_range(tipo.alto.x, tipo.alto.y)
	var ancho := alto * azar.randf_range(tipo.ancho.x, tipo.ancho.y)
	p.escala = Vector3(ancho, alto, lerpf(alto, ancho, 0.7))


## Tipo por nombre (para pruebas); -1 si no existe.
func indice_tipo(nombre: String) -> int:
	for t in config.tipos.size():
		if config.tipos[t].nombre == nombre:
			return t
	return -1


## Color de una zona (ModeloVecino.Zona) en la fila de paleta de `p`.
func color(p: Dictionary, zona: int) -> Color:
	return imagen.get_pixel(zona, clampi(int(p.get("fila", 0)), 0, imagen.get_height() - 1))
