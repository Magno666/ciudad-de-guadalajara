class_name ConfigPeatonesRealistas
extends Resource
## LOD de los peatones (scripts/npc/peatones_realistas.gd): los `cuantos` más
## cercanos a la cámara se dibujan como personaje realista (MakeHuman con
## esqueleto y animaciones, como el jugador); los demás siguen en la MultiMesh
## de piezas. Recurso del juego: recursos/peatones/config_realistas.tres.

## Apagado = todos de piezas, como antes.
@export var activo := true
## Cuántos realistas a la vez (pool fijo de personajes; medido en docs/peatones.md).
@export_range(0, 64) var cuantos: int = 16
## Entra a realista a menos de esto (m, a la cámara)…
@export var radio_entrar: float = 30.0
## …y vuelve a piezas a más de esto (histéresis: que no parpadee en la orilla).
@export var radio_salir: float = 36.0
## Cada cuánto (s) se escoge quién va realista.
@export var revisar: float = 0.25
## Personajes nuevos que se pueden crear por cuadro (cada uno instancia un
## cuerpo y su AnimationTree; luego se reciclan).
@export var crear_por_cuadro: int = 2
## Se crean al arrancar, repartidos por cuerpo, para no crearlos jugando.
@export var precrear: int = 16
## Parámetros de animación y LOD de los personajes peatones (más agresivos
## que los del jugador). Sin sombras: personaje.fin_sombra = 0.
@export var personaje: ConfigPersonaje = preload("res://recursos/peatones/config_personaje_peaton.tres")
## Estatura (m) que corresponde a la escala 1 de TipoPeaton.alto (el modelo
## de piezas mide ≈1.76 m): cada cuerpo se escala a esa estatura.
@export var estatura_base: float = 1.76
## Qué tan rápido gira hacia su rumbo (1/s); la MultiMesh gira de golpe.
@export var suavizar_giro: float = 9.0
## Huyendo (susto) a más de esto (m/s): animación de pánico en vez de correr.
@export var velocidad_panico: float = 2.4
