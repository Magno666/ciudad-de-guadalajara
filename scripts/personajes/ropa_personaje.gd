class_name RopaPersonaje
extends Resource
## Ropa de un personaje esquelético: qué cuerpo de MakeHuman usa (`variante`)
## y cómo se tiñe (uniformes de recursos/personajes/personaje.gdshader).
## Presets en recursos/personajes/ropa_*.tres (Vecino, policía,
## pandillas…). Personaje.vestir(ropa.a_diccionario()) la aplica.

## cuerpo_<variante>.scn: vecino (playera y short), policia (camisa
## de botones y botas), pandillero (playera estampada).
@export var variante := ""
@export var camiseta := Color("eee9d9")
## Short o pantalón (la tela de abajo).
@export var short := Color("dddccf")
@export var tenis := Color("d5d4c8")
## Color del número.
@export var marino := Color("2b3240")
## Multiplica la textura del pelo y la de la piel.
@export var pelo := Color(1, 1, 1)
@export var tono_piel := Color(1, 1, 1)
## Tono de piel de destino (se tiñe la textura conservando su detalle) y
## cuánto: 0 = la piel de la textura de MakeHuman tal cual.
@export var piel_color := Color("a26c4c")
@export_range(0, 1) var tenir_piel: float = 0.0
## 0 = la textura de la ropa tal cual, 1 = teñida del color de arriba.
@export_range(0, 1) var tenir_arriba: float = 1.0
@export_range(0, 1) var tenir_abajo: float = 1.0
@export_range(0, 1) var tenir_zapatos: float = 0.0
## Número de la camiseta (-1 = sin número).
@export_range(-1, 99) var numero: int = 18


func a_diccionario() -> Dictionary:
	return {
		"camiseta": camiseta, "short": short, "tela_sombra": tenis, "marino": marino,
		"pelo": pelo, "tono_piel": tono_piel, "tenir_arriba": tenir_arriba,
		"tenir_abajo": tenir_abajo, "tenir_zapatos": tenir_zapatos, "numero": numero,
		"piel_color": piel_color, "tenir_piel": tenir_piel,
	}
