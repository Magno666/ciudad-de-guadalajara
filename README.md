# Ciudad de Guadalajara: Historias Tapatías

Mundo abierto en 3D de la **Zona Metropolitana de Guadalajara** a escala real
(calles, colonias, relieve, monumentos y Tren Ligero sacados de OpenStreetMap),
hecho en **Godot 4.7** (GL Compatibility: corre en equipos modestos, web y Android).

## 🌐 [produccioneschafas.com](https://produccioneschafas.com)

Hecho por **Producciones Chafas**. Ahí están este juego y los demás proyectos.

🎮 **[Juega gratis en el navegador](https://ciudad.produccioneschafas.com)**

![Catedral de Guadalajara](capturas/catedral.jpg)

| Centro | Templo Expiatorio | Hospicio Cabañas |
|---|---|---|
| ![Centro](capturas/centro.jpg) | ![Expiatorio](capturas/expiatorio.jpg) | ![Cabañas](capturas/cabanas.jpg) |

## Qué hay aquí

- `scripts/`, `escenas/`, `recursos/` — el juego (GDScript).
- `mapa/` — las herramientas que generan la ciudad desde OpenStreetMap y el relieve
  (Python + Godot). Los cuadros generados (varios GB) no van en el repo: se generan
  con `mapa/generar.sh`.
- `herramientas/` — utilerías de desarrollo.

## Correr

```sh
godot --headless --import        # primera vez
godot res://escenas/Mundo.tscn
```

## Licencias

- **Código y arte propios: todos los derechos reservados** (ver `LICENCIA.md`).
  Puedes verlo y estudiarlo; para usarlo, copiarlo o redistribuirlo pide permiso.
- **Datos del mapa:** © colaboradores de OpenStreetMap, bajo la
  [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/).
  Los datos y bases derivados del mapa siguen esa licencia.
- Assets de terceros: cada uno con su fuente y licencia en `recursos/CREDITOS.md`.

Los monumentos y edificios públicos van con su nombre real; marcas, negocios,
pandillas y policía son inventados. Sin afiliación con ningún otro juego.
