class_name ConfigPersonaje
extends Resource
## Parámetros de los personajes esqueléticos (scripts/personajes/personaje.gd):
## locomoción, mezclas, duración de las acciones, armas en la mano y LOD.
## El recurso del juego es recursos/personajes/config_personaje.tres.

@export_group("Recursos")
## Carpeta con cuerpo_<variante>.scn y cuerpo_<variante>_atlas.png (los arma
## scripts/herramientas/preparar_personajes.gd).
@export_dir var carpeta := "res://recursos/personajes"
## Variante por omisión (vecino, policia, pandillero). También da los
## huesos del árbol de animación: en el juego es una pública (policia; el
## jugador de cada modo la cambia, ver scripts/modo/aplicar_modo.gd).
@export var variante := "policia"
@export var animaciones: AnimationLibrary = preload("res://recursos/personajes/animaciones.res")
@export var shader: Shader = preload("res://recursos/personajes/personaje.gdshader")
## Rasgos fijos por variante de cuerpo (RasgosPersonaje: acné, lentes, tono de
## piel): variante → ruta del .tres. Rutas (no recursos) para que una
## exportación que no los traiga no se rompa si faltan.
@export var rasgos_por_variante := {
	"vecino": "res://recursos/personajes/rasgos_protagonista.tres",
	"p_protagonista": "res://recursos/personajes/rasgos_protagonista.tres",
}

@export_group("Locomoción")
## Velocidad (m/s) a la que cada animación de pasos no patina (medida con la
## versión con root motion de la biblioteca). El blend por velocidad pone cada
## animación en su velocidad y acelera/frena la reproducción entre medias.
@export var vel_caminar: float = 1.0
@export var vel_trotar: float = 5.5
@export var vel_correr: float = 8.5
@export var vel_agachado: float = 0.8
@export var vel_zombie: float = 1.1
## Límites de la velocidad de reproducción de los pasos.
@export var escala_min: float = 0.7
@export var escala_max: float = 1.6
## Qué tan rápido sigue el blend a la velocidad real (1/s).
@export var suavizado: float = 10.0
## Debajo de esto (m/s) está parado.
@export var umbral_parado: float = 0.15

@export_group("Mezclas (s)")
@export var mezcla_estados: float = 0.18
@export var mezcla_golpe: float = 0.06
@export var mezcla_capas: float = 8.0       ## 1/s: guardia y apuntar suben/bajan
@export var aterrizaje: float = 0.35         ## s del aterrizaje antes de volver a caminar
@export var velocidad_aterrizaje: float = 1.8 ## la animación de aterrizar va así de rápido

@export_group("Acciones (duración mínima de la animación, s)")
## Si el juego pide un golpe más corto que la animación, se acelera hasta
## este tope (más rápido se ve de caricatura) y se corta al final del golpe.
@export var aceleracion_max_golpe: float = 2.6
## Tiempo de la animación (s) en el que pega cada golpe: se alinea con el
## "momento_impacto" del arma del juego.
@export var impacto_jab: float = 0.3
@export var impacto_cross: float = 0.32
@export var impacto_patada: float = 0.27
@export var impacto_batazo: float = 0.2
@export var segundos_subir_carro: float = 0.7
@export var velocidad_subir_carro: float = 1.8  ## la animación de sentarse va así de rápido

@export_group("Armas en la mano derecha")
@export var bate_posicion := Vector3(0.0, 0.08, 0.03)
@export var bate_rotacion := Vector3(90.0, 0.0, 0.0)  ## grados (el bate sale del lado del pulgar)
@export var pistola_posicion := Vector3(0.0, 0.08, 0.02)
@export var pistola_rotacion := Vector3(-90.0, 180.0, 0.0)  ## grados: cañón hacia los dedos, cacha hacia el meñique

@export_group("LOD (distancia a la cámara, m)")
## Hasta aquí la animación corre cada cuadro.
@export var lod_cerca: float = 20.0
## Hasta aquí corre cada `cuadros_medio` cuadros (process manual).
@export var lod_medio: float = 45.0
@export var cuadros_medio: int = 2
## Hasta aquí corre cada `cuadros_lejos` cuadros; más lejos se congela (pose fija).
@export var lod_lejos: float = 90.0
@export var cuadros_lejos: int = 4
## Más lejos no se dibuja (0 = siempre).
@export var fin_visible: float = 160.0
## Más lejos no proyecta sombra.
@export var fin_sombra: float = 35.0
## Cada cuánto (s) se revisa la distancia.
@export var revisar_lod: float = 0.25

@export_group("Carro")
## Punto del asiento del conductor (coordenadas del carro, -Z = adelante).
@export var asiento_conductor := Vector3(-0.38, 0.0, 0.15)
