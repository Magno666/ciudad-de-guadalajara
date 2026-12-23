#!/bin/bash
# Sonidos propios del clima (recursos/sonido/lluvia.ogg y trueno.ogg), hechos con
# ruido filtrado de ffmpeg: sin assets de terceros (ver recursos/CREDITOS.md).
#   herramientas/generar_lluvia.sh
set -e
cd "$(dirname "$0")/.."
# Lluvia: siseo (ruido rosa, 400–7000 Hz) + golpeteo (ruido blanco con pulsos al
# azar) + un fondo grave; 12 s, en loop (el ruido no tiene costura audible).
ffmpeg -y -loglevel error \
  -f lavfi -i "anoisesrc=d=12:c=pink:a=0.6:r=44100:s=7" \
  -f lavfi -i "anoisesrc=d=12:c=white:a=0.5:r=44100:s=11" \
  -f lavfi -i "anoisesrc=d=12:c=brown:a=0.7:r=44100:s=3" \
  -filter_complex "[0]highpass=f=400,lowpass=f=7000,volume=0.9[a];\
[1]highpass=f=1500,lowpass=f=9000,apulsator=hz=13:amount=0.9:width=0.15,volume=0.35[b];\
[2]lowpass=f=260,volume=0.6[c];\
[a][b][c]amix=inputs=3:normalize=0,afade=t=in:d=0.02,afade=t=out:st=11.98:d=0.02,alimiter=limit=0.8" \
  -ac 1 -c:a libvorbis -q:a 3 recursos/sonido/lluvia.ogg
# Trueno: ruido café con golpe y cola larga.
ffmpeg -y -loglevel error \
  -f lavfi -i "anoisesrc=d=5:c=brown:a=1.0:r=44100:s=5" \
  -filter_complex "[0]lowpass=f=180,lowpass=f=300,volume=3.0,afade=t=in:d=0.15,afade=t=out:st=0.6:d=4.4:curve=exp,alimiter=limit=0.9" \
  -ac 1 -c:a libvorbis -q:a 3 recursos/sonido/trueno.ogg
ls -la recursos/sonido/lluvia.ogg recursos/sonido/trueno.ogg
