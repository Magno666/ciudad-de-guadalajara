# Arte de interfaz



- `iconos/*`: en el letrero de acción (`AvisoAccion.mostrar(..., icono)`): economía
  (`Economia.icono_de(tipo)`; el soborno usa `licenciado`), carreras (`carrera`) y
  misiones (`mision`); en el minimapa (los tipos de `ConfigMinimapa.tipos_iconos`);
  `hospital` junto a la barra de vida (`ConfigCombate.icono_vida`). `tren` y
  `streaming` quedan listos para cuando haya viaje rápido / se marque el lugar del stream.
- `radio/*`: `ConfigRadio.logos` (`recursos/sonido/config_radio.tres`), en el letrero
  de la estación al subir o cambiar (sustituye al nombre en texto).
- `titulo.png`: `scripts/ui/titulo.gd` (nodo `Titulo` de `Mundo.tscn`), al abrir el juego.
- `te_funaron.png`: `ConfigCombate.imagen_muerte`: muerte y arresto (`Busqueda.atrapado`).
- `marco_minimapa.png`: `scripts/ui/minimapa.gd` (`recursos/ui/config_minimapa.tres`);
  el marco gira con la cámara para que su «N» apunte al norte.

- `iconos/` (64 × 64): `agencia`, `taller`, `ropa`, `gimnasio`, `fonda`, `guarida`, `licenciado`, `carrera`, `mision`, `streaming`, `tren` y `hospital`.
- `radio/` (256 × 256): `la_ahogada`, `radio_minerva`, `fama`, `electro_chapu` y `chismografo`. Todas son estaciones ficticias.
- `titulo.png` (1920 × 1080): skyline estilizado con las dos torres de Catedral y el logotipo Karavun.
- `te_funaron.png` (1000 × 300): letrero transparente de muerte.
- `marco_minimapa.png` (256 × 256): marco circular transparente; los iconos del mapa son los de `iconos/`.

La hoja de muestra está en `docs/arte/prueba_interfaz.png`. Para regenerar desde la raíz del proyecto: `python3 recursos/ui/generar_interfaz.py` (requiere Pillow y DejaVu Sans Bold). El marco deja el centro transparente para colocar el mapa debajo.
