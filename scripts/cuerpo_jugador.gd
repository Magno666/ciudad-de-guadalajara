extends Personaje
## Cuerpo visible del jugador (y de los EnemigoNPC): el personaje esquelético
## realista (scripts/personajes/personaje.gd: humano de MakeHuman con
## animaciones de Quaternius) con el uniforme del Vecino.
## Es el ADAPTADOR de la interfaz vieja del muñeco de piezas, para que
## Combate, EnemigoNPC, la tienda de ropa y jugador.gd no cambien:
##   vestir(colores), guardia_objetivo, golpear(Andar.Golpe, duración),
##   arma (Andar.Arma), apunta, alza, tumbado (0 de pie … 1 en el piso),
##   boca_pistola().
## Va dentro de "Modelo" (que voltea hacia donde camina); el modelo mira a +Z
## y "Modelo" a -Z, por eso este nodo va girado media vuelta en la escena.

@export_group("Ropa")
## Uniforme blanco del Vecino (como el NPC de la Catedral).
@export var camiseta := Color("eee9d9")
@export var short := Color("dddccf")         ## short (o pantalón en otros cuerpos)
@export var tela_sombra := Color("d5d4c8")   ## tenis
@export var marino := Color("2b3240")        ## número
@export var ocre := Color("b98c4e")          ## (ya no se usa; queda por la tienda)
## Protagonista es moreno: tono de piel al que se tiñe la textura de MakeHuman
## (conserva su detalle; ver personaje.gdshader) y cuánto (0 = la textura).
@export var piel := Color("9c6a4b")
@export_range(0, 1) var tenir_piel: float = 1.0
## Pelo negro (la textura de MakeHuman es castaño claro).
@export var pelo_color := Color("1d1712")
@export_range(0, 1) var tenir_pelo: float = 1.0

## 0 de pie … 1 en el piso. Subir = lo tumban (o muere, si su Salud está en 0);
## bajar desde el piso = se levanta.
var tumbado := 0.0:
	set(v):
		var antes := tumbado
		tumbado = v
		if not is_node_ready():
			return
		if v > 0.0 and antes <= 0.0 and not esta_tirado():
			derribar()
		elif v < antes and v < 0.98 and antes >= 0.98:
			levantar()
		elif v <= 0.0 and antes > 0.0 and esta_tirado() and not _muerto:
			levantar()
## Compatibilidad con el muñeco de piezas (ya no se usan para posar).
var golpe := -1
var golpe_k := 0.0


func _ready() -> void:
	super()  # viste con `ropa` si la hay (EnemigoNPC, policías)
	if ropa == null:
		vestir({"camiseta": camiseta, "short": short, "tela_sombra": tela_sombra, "marino": marino, "ocre": ocre,
			"piel_color": piel, "tenir_piel": tenir_piel, "pelo_color": pelo_color, "tenir_pelo": tenir_pelo})


## Cambia la ropa (lo usa la tienda de ropa, scripts/economia/).
## Claves: "camiseta", "short", "tela_sombra" (tenis), "marino" (número), "ocre"
## y las de RopaPersonaje (pelo, tono_piel, numero, tenir_*…).
func vestir(colores: Dictionary) -> void:
	for k in colores:
		if k in ["camiseta", "short", "tela_sombra", "marino", "ocre"]:
			set(k, colores[k])
	super(colores)


## Empieza un golpe (Andar.Golpe) que dura `duracion` s.
func golpear(tipo: int, duracion: float) -> void:
	golpe = tipo
	golpe_k = 0.0
	match tipo:
		Andar.Golpe.JAB_DER: accion("cross", duracion, 0.42)
		Andar.Golpe.JAB_IZQ: accion("jab", duracion, 0.42)
		Andar.Golpe.PATADA: accion("patada", duracion, 0.42)
		Andar.Golpe.BATAZO: accion("batazo_b", duracion, 0.42)
		Andar.Golpe.DISPARO: accion("disparo", duracion)
