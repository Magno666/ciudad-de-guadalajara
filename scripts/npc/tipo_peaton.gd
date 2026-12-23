extends Resource
class_name TipoPeaton
## Un tipo de peatón (señora del mandado, godínez, Protagonista…). Todos usan la
## misma malla por piezas (ModeloVecino) y la misma animación; el tipo
## solo dice con qué colores se viste (una lista por zona: a cada persona le
## toca uno al azar), qué piezas extra trae y su tamaño. Ver
## scripts/npc/vestuario_peatones.gd y docs/peatones.md.

@export var nombre := ""
## Peso en el reparto (relativo a la suma de pesos de ConfigPeatones.tipos).
@export var peso := 1.0
## Uniforme del Real Mandil: se ven el dorsal y el escudo (del color de
## `detalle`) y los vivos de las mangas (color `vivos`). A los demás tipos se
## les esconden.
@export var uniforme_original := false
@export var vivos := PackedColorArray([Color("b98c4e")])

@export_group("Colores (uno al azar de cada lista)")
## Vacío = ConfigPeatones.tonos_piel.
@export var piel := PackedColorArray()
## Vacío = ConfigPeatones.tonos_pelo.
@export var pelo := PackedColorArray()
@export var playera := PackedColorArray([Color("e8e4da")])
## true: el antebrazo va con la playera (camisa, sudadera); false: de piel.
@export var mangas_largas := false
## Cuello y puños. Vacío = la playera un poco más oscura.
@export var detalle := PackedColorArray()
## Pantalón, short o falda (la falda es el accesorio "falda").
@export var pantalon := PackedColorArray([Color("39465a")])
## true: short o falda (rodilla de piel y calcetas); false: pantalón largo.
@export var piernas_descubiertas := false
## Calcetas o medias si las piernas van descubiertas. Vacío = piel.
@export var calcetas := PackedColorArray()
@export var zapatos := PackedColorArray([Color("2a2624")])
## Colores principal y secundario de los accesorios (sombrero, mochila, bolsa…).
@export var accesorio_a := PackedColorArray([Color("8c6a3c")])
@export var accesorio_b := PackedColorArray([Color("3a2e24")])

@export_group("Piezas extra")
## Siempre las trae. Nombres en AccesoriosPeaton.TORSO y .MANO.
@export var accesorios := PackedStringArray()
## Cada una con probabilidad_azar.
@export var accesorios_azar := PackedStringArray()
@export_range(0.0, 1.0) var probabilidad_azar := 0.4

@export_group("Tamaño")
## Escala de estatura (mín, máx); 1 = el modelo (≈1.76 m).
@export var alto := Vector2(0.95, 1.04)
## Escala de anchura (complexión) relativa al alto.
@export var ancho := Vector2(0.95, 1.08)

@export_group("De cerca (personaje realista)")
## Cuerpos de MakeHuman para cuando está cerca (PeatonesRealistas): variantes
## cuerpo_<v>.scn de recursos/personajes (p_*). Vacío = se queda de piezas.
@export var cuerpos := PackedStringArray()
## Cuánto se tiñe la tela de arriba / abajo / los zapatos con sus colores
## (0 = la textura de MakeHuman tal cual).
@export_range(0, 1) var tenir_arriba: float = 1.0
@export_range(0, 1) var tenir_abajo: float = 1.0
@export_range(0, 1) var tenir_zapatos: float = 0.0
## Número en la playera (-1 = sin número; el Protagonista lleva el 18).
@export_range(-1, 99) var numero: int = -1
