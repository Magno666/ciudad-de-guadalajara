class_name ConfigCelular
extends Resource
## Perfil «celular» (recursos/config_celular.tres): lo que se recorta cuando el
## juego corre en un teléfono (web en Android/iOS, export Android, o `-- --celular`).
## Lo aplica scripts/celular/perfil_celular.gd. Ver docs/celular.md.

@export_group("Web (PC y celular)")
## Tope de pasos de física por cuadro en la WEB (Godot trae 8). Si un paso de
## física tarda más que su tic (16.7 ms: con 5 estrellas, policías a pie,
## patrullas y peatones en pánico en el Centro), con 8 cada cuadro corre hasta 8
## pasos, el cuadro tarda más, y el siguiente pide más pasos: el juego se queda
## a 2–4 FPS sin responder («se congela»). Con 3 la física va en cámara lenta un
## momento pero la pantalla y los controles siguen vivos. 0 = no tocar.
@export var pasos_fisica_max_web: int = 3

@export_group("Detección")
## Además de Android/iOS: cualquier navegador con pantalla táctil y ventana
## chica (lado corto en px CSS ≤ esto) cuenta como celular (tabletas chicas).
@export var lado_corto_max_px: int = 600

@export_group("Vista y render")
## Preset de vista que se usa en el cel si el jugador no eligió otro en Opciones.
@export var vista: ConfigVista = preload("res://recursos/celular/config_vista_celular.tres")
## Tope de cuadros por segundo (0 = sin tope). 30 deja aire al CPU/GPU y a la batería.
@export var fps_max: int = 30
## Sin antialias por hardware ni por pantalla (MSAA/FXAA cuestan mucho en móvil).
@export var sin_antialias: bool = true
## Umbral de LOD de mallas (px). Más alto = cambia antes a la malla simple.
@export var lod_umbral_px: float = 4.0

@export_group("Gente y tránsito")
@export var peatones: int = 12
## Peatones con esqueleto cerca del jugador (los demás van en MultiMesh, baratos).
@export var peatones_realistas: int = 4
@export var peatones_realistas_radio_m: float = 16.0
@export var transito: int = 6
@export var transito_radio_fisica_m: float = 50.0

@export_group("Mapa por HTTP (web)")
## Caché de cuadros bajados (vive en la memoria del navegador).
@export var cache_mapa_mb: float = 64.0
## Descargas simultáneas de cuadros (menos = menos tirones al decodificar).
@export var descargas_simultaneas: int = 4
## Radio (en cuadros de 250 m) que baja la pantalla de arranque antes de abrir
## el mundo: 1 = 3×3 (en la PC son 5×5).
@export var radio_arranque: int = 1

@export_group("Controles táctiles")
@export var tactil: ConfigTactil = preload("res://recursos/celular/config_tactil.tres")
