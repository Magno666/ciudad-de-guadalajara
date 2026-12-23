class_name ConfigFuenteMapa
extends Resource
## Parámetros de dónde sale el mapa (recursos/config_fuente_mapa.tres).
## Ver scripts/fuente_mapa/fuente_mapa.gd y docs/mapa_web.md.

@export_group("Cuándo se baja por HTTP")
## En la web el mapa SIEMPRE se baja por partes (el .pck lleva solo índices).
@export var remota_en_web := true
## Con este feature de export (o `-- --mapa-http=URL`) también en otras plataformas.
@export var feature_remota := "mapa_http"

@export_group("Servidor")
## Vacío = mismo origen que la página + carpeta_url (web). En escritorio hay
## que dar la URL con `-- --mapa-http=https://…/mapa/`.
@export var url_base := ""
## Escritorio con el feature remoto (demo de Windows de la versión pública,
## preset «Windows demo»: features "publico,mapa_http") y sin `--mapa-http=`:
## de aquí baja los cuadros. Es el mismo /mapa/ que usa la web pública.
@export var url_escritorio := "https://ciudad.produccioneschafas.com/mapa/"
@export var carpeta_url := "mapa/"
## Qué partes de res://mapa/ salen del servidor (todo lo demás va en el .pck).
@export var carpetas_remotas := PackedStringArray(["cuadros", "relieve", "silueta", "intermedio"])
## Prefijos de archivo remotos dentro de esas carpetas (indice.json y props/ van en el .pck).
@export var prefijos_remotos := PackedStringArray(["c_", "b_", "s_"])

@export_group("Descargas")
@export var simultaneas := 6
@export var reintentos := 4
@export var espera_reintento_s := 0.7         ## se duplica en cada reintento
@export var tiempo_max_s := 20.0              ## por descarga
## Lo que está en cola y nadie vuelve a pedir en este tiempo se descarta
## (el jugador ya se fue). Ciudad y silueta lo vuelven a pedir en cada ciclo.
@export var caducidad_cola_s := 4.0

@export_group("Caché")
## Web: en memoria (MEMFS de Emscripten, no se guarda en IndexedDB); la caché
## HTTP del navegador sirve entre sesiones.
@export var carpeta_cache_web := "/tmp/karavun_mapa"
@export var carpeta_cache_escritorio := "user://cache_mapa"
@export var cache_max_mb_web := 160.0
@export var cache_max_mb_escritorio := 400.0
## No se borra lo que se usó hace menos de esto (puede estar cargando en hilo).
@export var cache_gracia_s := 20.0

@export_group("Pausa de seguridad")
## Si el cuadro bajo el jugador aún no llega, se pausa el juego con un aviso
## (para no caer bajo el piso ni aparecer dentro de un edificio).
@export var pausar_si_falta_cuadro := true
@export var texto_cargando := "Cargando la ciudad…"
