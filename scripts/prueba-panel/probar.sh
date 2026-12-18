#!/usr/bin/env bash
# Recorre el panel como lo haría Dani: entrar, cambiar textos, añadir y quitar
# elementos, tocar preguntas, secciones y el viaje. Comprueba lo que queda escrito.
set -u

BASE="http://127.0.0.1:8111"
DIR="${1:-prueba}"
AQUI="$(cd "$(dirname "$0")" && pwd)"
CONTENIDO="$DIR/repo/content"
GALLETAS="$DIR/galletas.txt"
FALLOS=0
rm -f "$GALLETAS"

ok()    { echo "  OK    $1"; }
falla() { echo "  FALLO $1"; FALLOS=$((FALLOS + 1)); }
comprobar() { if [ "$2" = "$3" ]; then ok "$1"; else falla "$1 · esperaba «$3» y hay «$2»"; fi; }
contiene() { if grep -qF -- "$2" <<< "$3"; then ok "$1"; else falla "$1"; fi; }
no_contiene() { if grep -qF -- "$2" <<< "$3"; then falla "$1"; else ok "$1"; fi; }

pagina() { curl -s -b "$GALLETAS" -c "$GALLETAS" "$BASE/index.php$1"; }
enviar() { curl -s -b "$GALLETAS" -c "$GALLETAS" -X POST "$BASE/index.php$1" "${@:2}"; }
csrf()   { pagina "$1" | grep -o 'name="csrf" value="[^"]*"' | head -1 | sed 's/.*value="//;s/"//'; }
dato()   { python3 "$AQUI/leer.py" "$1" "$2" 2>/dev/null; }
guardar() { local s="$1"; shift; enviar "?s=$s" -d "csrf=$(csrf "?s=$s")" -d "accion=$s" "$@" > /dev/null; }
sin_avisos() {
  if grep -qE "Warning:|Fatal error|Parse error|Notice:|Deprecated:" <<< "$2"; then
    falla "$1: PHP se queja"
    grep -oE "(Warning|Fatal error|Parse error|Notice|Deprecated):[^<]*" <<< "$2" | head -3
  else
    ok "$1: sin avisos de PHP"
  fi
}

echo "== Entrar =="
contiene "rechaza la contraseña mala" "Contraseña incorrecta" "$(enviar "" -d "clave=lo-que-sea")"
enviar "" -d "clave=prueba-local" > /dev/null
inicio=$(pagina "")
contiene "entra con la contraseña buena" "Textos de la web" "$inicio"
sin_avisos "inicio" "$inicio"

echo "== Cada pantalla abre =="
for s in textos fotos videos viaje preguntas secciones; do
  html=$(pagina "?s=$s")
  contiene "pantalla $s" "<h1" "$html"
  sin_avisos "pantalla $s" "$html"
done

echo "== Cambiar un texto =="
guardar textos -d "c[home|hero.titulo]=Titular de prueba"
comprobar "el titular se guarda" "$(dato "$CONTENIDO/home.json" hero.titulo)" "Titular de prueba"

echo "== Añadir un hueco y poder escribirlo (el fallo que vio Dani) =="
antes=$(dato "$CONTENIDO/home.json" incluye.incluido.cuantos)
guardar textos -d "lista_add=incluye.incluido"
comprobar "el hueco se añade" "$(dato "$CONTENIDO/home.json" incluye.incluido.cuantos)" "$((antes + 1))"
contiene "el hueco nuevo tiene campo donde escribir" "c[home|incluye.incluido.$antes]" "$(pagina "?s=textos")"
guardar textos -d "c[home|incluye.incluido.$antes]=Texto del hueco nuevo"
comprobar "se puede escribir en el hueco" "$(dato "$CONTENIDO/home.json" "incluye.incluido.$antes")" "Texto del hueco nuevo"

echo "== Mover y quitar de una lista =="
primera=$(dato "$CONTENIDO/home.json" cifras.0.etiqueta)
guardar textos -d "lista_baja=cifras" -d "lista_idx[cifras]=0"
comprobar "bajar mueve el elemento" "$(dato "$CONTENIDO/home.json" cifras.1.etiqueta)" "$primera"
guardar textos -d "lista_sube=cifras" -d "lista_idx[cifras]=1"
comprobar "subir lo devuelve a su sitio" "$(dato "$CONTENIDO/home.json" cifras.0.etiqueta)" "$primera"
n=$(dato "$CONTENIDO/home.json" incluye.incluido.cuantos)
guardar textos -d "lista_del=incluye.incluido" -d "lista_idx[incluye.incluido]=$((n - 1))"
comprobar "quitar borra el elegido" "$(dato "$CONTENIDO/home.json" incluye.incluido.cuantos)" "$((n - 1))"

echo "== Días de la ruta en moto (lista con foto) =="
dias=$(dato "$CONTENIDO/home.json" moto.dias.cuantos)
guardar textos -d "lista_add=moto.dias"
comprobar "se añade un día" "$(dato "$CONTENIDO/home.json" moto.dias.cuantos)" "$((dias + 1))"
foto=$(dato "$CONTENIDO/home.json" "moto.dias.$dias.imagen")
if [ -n "$foto" ]; then ok "el día nuevo hereda una foto"; else falla "el día nuevo se queda sin foto"; fi
contiene "el día nuevo se puede escribir" "c[home|moto.dias.$dias.titulo]" "$(pagina "?s=textos")"
guardar textos -d "lista_del=moto.dias" -d "lista_idx[moto.dias]=$dias"
comprobar "se quita el día" "$(dato "$CONTENIDO/home.json" moto.dias.cuantos)" "$dias"

echo "== Preguntas =="
PRIMERA=$(ls "$CONTENIDO/faqs" | head -1)
guardar preguntas -d "p[$PRIMERA][pregunta]=¿Pregunta cambiada?" -d "p[$PRIMERA][respuesta]=Respuesta cambiada." -d "p[$PRIMERA][orden]=3"
comprobar "cambia una pregunta" "$(dato "$CONTENIDO/faqs/$PRIMERA" pregunta)" "¿Pregunta cambiada?"
comprobar "cambia el orden" "$(dato "$CONTENIDO/faqs/$PRIMERA" orden)" "3"
comprobar "desmarcar «en portada» se guarda" "$(dato "$CONTENIDO/faqs/$PRIMERA" enHome)" "no"
guardar preguntas -d "nueva[pregunta]=¿Se puede pagar a plazos?" -d "nueva[respuesta]=Sí, hablamos y lo vemos." -d "nueva[enHome]=1"
if [ -f "$CONTENIDO/faqs/se-puede-pagar-a-plazos.json" ]; then ok "crea la pregunta nueva"; else falla "no crea la pregunta nueva"; fi
comprobar "la nueva sale en portada" "$(dato "$CONTENIDO/faqs/se-puede-pagar-a-plazos.json" enHome)" "si"
contiene "la nueva aparece en la lista" "¿Se puede pagar a plazos?" "$(pagina "?s=preguntas")"
guardar preguntas -d "borrar=se-puede-pagar-a-plazos.json"
if [ -f "$CONTENIDO/faqs/se-puede-pagar-a-plazos.json" ]; then falla "no borra la pregunta"; else ok "borra la pregunta"; fi

echo "== Comentarios =="
for s in comentarios; do
  html=$(pagina "?s=$s")
  contiene "pantalla $s" "<h1" "$html"
  sin_avisos "pantalla $s" "$html"
done
guardar comentarios -d "nuevo[cita]=Volvería mañana mismo." -d "nuevo[nombre]=Marta" -d "nuevo[ciudad]=Bilbao" -d "nuevo[google]=1"
if [ -f "$CONTENIDO/testimonios/marta.json" ]; then ok "crea el comentario nuevo"; else falla "no crea el comentario nuevo"; fi
comprobar "guarda de quién viene" "$(dato "$CONTENIDO/testimonios/marta.json" origen)" "google"
contiene "el nuevo aparece en la lista" "Volvería mañana mismo." "$(pagina "?s=comentarios")"
guardar comentarios -d "c[marta.json][cita]=Volvería mañana mismo, pero con más días." -d "c[marta.json][nombre]=Marta" -d "c[marta.json][ciudad]=Bilbao" -d "c[marta.json][orden]=1"
comprobar "cambia el texto" "$(dato "$CONTENIDO/testimonios/marta.json" cita)" "Volvería mañana mismo, pero con más días."
comprobar "desmarcar Google se guarda" "$(dato "$CONTENIDO/testimonios/marta.json" origen)" ""
guardar comentarios -d "resenas=https://g.page/r/prueba" -d "mostrar_bloque=1"
comprobar "guarda el enlace a las reseñas" "$(dato "$CONTENIDO/site.json" resenasGoogle)" "https://g.page/r/prueba"
encendido=$(python3 -c "import json,sys; d=json.load(open(sys.argv[1],encoding='utf-8')); print('si' if any(x['id']=='testimonios' and x['mostrar'] for x in d['orden']) else 'no')" "$CONTENIDO/secciones.json")
comprobar "enciende el bloque en la portada" "$encendido" "si"
guardar comentarios -d "borrar=marta.json"
if [ -f "$CONTENIDO/testimonios/marta.json" ]; then falla "no borra el comentario"; else ok "borra el comentario"; fi

echo "== Secciones =="
guardar secciones -d "mostrar[manifiesto]=1"
comprobar "guarda las 12 secciones" "$(dato "$CONTENIDO/secciones.json" orden.cuantos)" "12"
comprobar "deja encendida la marcada" "$(dato "$CONTENIDO/secciones.json" orden.0.mostrar)" "si"
comprobar "apaga las no marcadas" "$(dato "$CONTENIDO/secciones.json" orden.2.mostrar)" "no"
guardar secciones -d "baja=manifiesto"
comprobar "bajar cambia el orden" "$(dato "$CONTENIDO/secciones.json" orden.1.id)" "manifiesto"
guardar secciones -d "sube=manifiesto"
comprobar "subir lo devuelve" "$(dato "$CONTENIDO/secciones.json" orden.0.id)" "manifiesto"

echo "== Viaje =="
VIAJE=$(ls "$CONTENIDO/salidas" | head -1)
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" \
  -d "v[duracion]=18 días" -d "v[plazas]=9" -d "v[itinerario.0.titulo]=Bangkok, 4 noches" -d "v[highlights.0]=750 km de curvas" > /dev/null
comprobar "cambia la duración" "$(dato "$CONTENIDO/salidas/$VIAJE" duracion)" "18 días"
comprobar "las plazas siguen siendo número" "$(dato "$CONTENIDO/salidas/$VIAJE" plazas)" "9"
comprobar "cambia una etapa del itinerario" "$(dato "$CONTENIDO/salidas/$VIAJE" itinerario.0.titulo)" "Bangkok, 4 noches"
comprobar "cambia un punto fuerte" "$(dato "$CONTENIDO/salidas/$VIAJE" highlights.0)" "750 km de curvas"

echo "== Etapas del viaje: añadir, mover y quitar =="
etapas=$(dato "$CONTENIDO/salidas/$VIAJE" itinerario.cuantos)
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "lista_add=itinerario" > /dev/null
comprobar "se añade una etapa" "$(dato "$CONTENIDO/salidas/$VIAJE" itinerario.cuantos)" "$((etapas + 1))"
comprobar "la etapa nueva queda numerada" "$(dato "$CONTENIDO/salidas/$VIAJE" "itinerario.$etapas.dia")" "$((etapas + 1))"
contiene "la etapa nueva se puede escribir" "v[itinerario.$etapas.titulo]" "$(pagina "?s=viaje")"
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "v[itinerario.$etapas.titulo]=Etapa de prueba" > /dev/null
comprobar "se escribe en la etapa nueva" "$(dato "$CONTENIDO/salidas/$VIAJE" "itinerario.$etapas.titulo")" "Etapa de prueba"
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "lista_sube=itinerario" -d "lista_idx[itinerario]=$etapas" > /dev/null
comprobar "subir mueve la etapa" "$(dato "$CONTENIDO/salidas/$VIAJE" "itinerario.$((etapas - 1)).titulo")" "Etapa de prueba"
comprobar "y se renumeran todas" "$(dato "$CONTENIDO/salidas/$VIAJE" "itinerario.$((etapas - 1)).dia")" "$etapas"
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "lista_del=itinerario" -d "lista_idx[itinerario]=$((etapas - 1))" > /dev/null
comprobar "se quita la etapa" "$(dato "$CONTENIDO/salidas/$VIAJE" itinerario.cuantos)" "$etapas"

echo "== Las fotos de etapa siguen a las etapas =="
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "v[itinerario.0.titulo]=Etapa con titulo" > /dev/null
contiene "con una etapa escrita hay hueco de foto" "f-home-ruta-imagenes-0" "$(pagina "?s=fotos")"
# Se vacían TODAS las etapas: los huecos de foto tienen que desaparecer del todo.
cuantas=$(dato "$CONTENIDO/salidas/$VIAJE" itinerario.cuantos)
vaciar=""
for i in $(seq 0 $((cuantas - 1))); do vaciar="$vaciar -d v[itinerario.$i.titulo]="; done
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" $vaciar > /dev/null
no_contiene "sin etapas escritas no hay huecos de foto" "f-home-ruta-imagenes-0" "$(pagina "?s=fotos")"

echo "== Crear y borrar viajes =="
antes=$(ls "$CONTENIDO/salidas" | wc -l)
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje-nuevo" -d "nombre=Laos en moto, marzo 2027" > /dev/null
comprobar "se crea el viaje" "$(ls "$CONTENIDO/salidas" | wc -l)" "$((antes + 1))"
NUEVO="laos-en-moto-marzo-2027.json"
if [ -f "$CONTENIDO/salidas/$NUEVO" ]; then ok "el archivo toma el nombre del viaje"; else falla "no se llama como el viaje"; fi
comprobar "nace sin salir en la portada" "$(dato "$CONTENIDO/salidas/$NUEVO" destacada)" "no"
comprobar "nace como próximamente" "$(dato "$CONTENIDO/salidas/$NUEVO" estado)" "proximamente"
comprobar "hereda la foto (es obligatoria)" "$(dato "$CONTENIDO/salidas/$NUEVO" imagen)" "$(dato "$CONTENIDO/salidas/$VIAJE" imagen)"
comprobar "empieza con una etapa en blanco" "$(dato "$CONTENIDO/salidas/$NUEVO" itinerario.cuantos)" "1"
contiene "aparece en la lista de viajes" "Laos en moto" "$(pagina "?s=viaje")"
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$NUEVO" -d "v[nombre]=Laos en moto 2027" -d "v_destacada=1" > /dev/null
comprobar "se puede marcar para la portada" "$(dato "$CONTENIDO/salidas/$NUEVO" destacada)" "si"
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje-borrar" -d "archivo=$NUEVO" > /dev/null
if [ -f "$CONTENIDO/salidas/$NUEVO" ]; then falla "no borra el viaje"; else ok "borra el viaje"; fi
borrado=$(enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje-borrar" -d "archivo=$VIAJE")
contiene "no deja borrar el único viaje" "único viaje" "$borrado"

echo "== Textos de la página del viaje =="
guardar textos -d "c[sitio|paginaViaje.diaADia]=Etapa a etapa"
comprobar "cambia el titular del itinerario" "$(dato "$CONTENIDO/site.json" paginaViaje.diaADia)" "Etapa a etapa"
guardar textos -d "c[sitio|estilo.acento]=#b85c3c"
comprobar "cambia el color principal" "$(dato "$CONTENIDO/site.json" estilo.acento)" "#b85c3c"

echo "== Subir una foto =="
ffmpeg -loglevel error -y -f lavfi -i color=c=red:s=96x96:d=1 -frames:v 1 "$DIR/foto.jpg"
comprobar "la foto de prueba es un jpg de verdad" "$(file -b --mime-type "$DIR/foto.jpg")" "image/jpeg"
fotos_antes=$(ls "$DIR/repo/src/assets/img" | wc -l)
subida=$(curl -s -b "$GALLETAS" -c "$GALLETAS" -X POST "$BASE/index.php?s=fotos" \
  -F "csrf=$(csrf "?s=fotos")" -F "accion=hueco" -F "hueco=home|hero.poster" \
  -F "archivo=@$DIR/foto.jpg;type=image/jpeg" -F "titulo=Foto de prueba" -F "descripcion=Una foto de prueba")
echo "  · dice: $(grep -o 'aviso [a-z]*">[^<]*' <<< "$subida" | head -1 | sed 's/.*>//')"
no_contiene "la foto se sube sin error" 'aviso mal' "$subida"
fotos_despues=$(ls "$DIR/repo/src/assets/img" | wc -l)
comprobar "la foto nueva se guarda en el repositorio" "$fotos_despues" "$((fotos_antes + 1))"
nueva=$(dato "$CONTENIDO/home.json" hero.poster)
case "$nueva" in *foto-*) ok "la portada apunta a la foto nueva";; *) falla "la portada no cambió (hay «$nueva»)";; esac
contiene "guarda el título de la foto" "Foto de prueba" "$(cat "$CONTENIDO/fotos.json")"

echo "== Rechazar un archivo que no es foto =="
printf 'esto no es una imagen' > "$DIR/falso.jpg"
python3 -c "
import sys
# JPEG que PHP reconoce por el tipo pero que no se puede leer como imagen:
# es justo el caso que se colaba y luego impedia publicar la web.
datos = bytes.fromhex(
    'ffd8ffe000104a46494600010100000100010000ffdb004300ffffffffffffffffffffffffffffffffff'
    'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff'
    'ffffffffffffffffffffffffffffffffffffffffffc2000b080001000101011100ffc40014000100000000'
    '00000000000000000000000bffda0008010100000000d2cfffd9')
open(sys.argv[1], 'wb').write(datos)
" "$DIR/rota.jpg"
comprobar "la imagen rota pasa por jpeg" "$(file -b --mime-type "$DIR/rota.jpg")" "image/jpeg"
malo=$(curl -s -b "$GALLETAS" -c "$GALLETAS" -X POST "$BASE/index.php?s=fotos" \
  -F "csrf=$(csrf "?s=fotos")" -F "accion=hueco" -F "hueco=home|hero.poster" \
  -F "archivo=@$DIR/falso.jpg;type=image/jpeg")
contiene "avisa de que solo admite imágenes" "Solo se admiten imágenes" "$malo"
rota=$(curl -s -b "$GALLETAS" -c "$GALLETAS" -X POST "$BASE/index.php?s=fotos"   -F "csrf=$(csrf "?s=fotos")" -F "accion=hueco" -F "hueco=home|hero.poster"   -F "archivo=@$DIR/rota.jpg;type=image/jpeg")
echo "  . dice: $(grep -o 'aviso [a-z]*">[^<]*' <<< "$rota" | head -1 | sed 's/.*>//')"
contiene "rechaza una imagen rota (si no, la web no se publicaria)" 'aviso mal' "$rota"

echo "== Subir un vídeo =="
if command -v ffmpeg > /dev/null; then
  ffmpeg -loglevel error -y -f lavfi -i color=c=black:s=64x64:d=1 -pix_fmt yuv420p "$DIR/video.mp4"
fi
tipo=$(file -b --mime-type "$DIR/video.mp4" 2>/dev/null)
comprobar "el vídeo de prueba es un mp4 de verdad" "$tipo" "video/mp4"
vid=$(curl -s -b "$GALLETAS" -c "$GALLETAS" -X POST "$BASE/index.php?s=videos" \
  -F "csrf=$(csrf "?s=videos")" -F "accion=video" -F "donde=banda" \
  -F "archivo=@$DIR/video.mp4;type=video/mp4" -F "titulo=Vídeo de prueba" -F "descripcion=Rodando")
echo "  · carpeta de vídeos: $(ls -la "$DIR/video" 2>/dev/null | tail -n +2 | tr -s ' ' | cut -d' ' -f5,9 | tr '
' ' ')"
echo "  · dice: $(grep -o 'aviso [a-z]*">[^<]*' <<< "$vid" | head -1 | sed 's/.*>//')"
no_contiene "el vídeo se sube sin error" 'aviso mal' "$vid"
if ls "$DIR/video"/*.mp4 > /dev/null 2>&1; then ok "el vídeo queda en la carpeta del hosting"; else falla "el vídeo no se guardó"; fi
case "$(dato "$CONTENIDO/home.json" video.mp4)" in https://media.explorasiam.com/*video*.mp4) ok "la web apunta al vídeo recién subido";; *) falla "la dirección del vídeo no se actualizó · hay «$(dato "$CONTENIDO/home.json" video.mp4)»";; esac
comprobar "guarda el título del vídeo" "$(dato "$CONTENIDO/home.json" video.videoTitulo)" "Vídeo de prueba"

echo "== Sesión y seguridad =="
suelto=$(curl -s -X POST "$BASE/index.php?s=textos" -d "accion=textos" -d "c[home|hero.titulo]=sin permiso")
contiene "sin sesión pide la contraseña" "clave" "$suelto"
malcsrf=$(enviar "?s=textos" -d "csrf=noesvalido" -d "accion=textos" -d "c[home|hero.titulo]=sin csrf")
contiene "rechaza el envío sin csrf válido" "sesión ha caducado" "$malcsrf"
comprobar "y no toca el contenido" "$(dato "$CONTENIDO/home.json" hero.titulo)" "Titular de prueba"
no_contiene "no enseña el token de GitHub" "token-de-prueba" "$(pagina "?s=textos")"
fuera=$(curl -s "$BASE/config.php")
no_contiene "config.php no se sirve tal cual" "PANEL_PASSWORD" "$fuera"

echo "== Texto de la landing en la página del viaje =="
bloques=$(dato "$CONTENIDO/salidas/$VIAJE" landing.cuantos)
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "lista_add=landing" > /dev/null
comprobar "se añade un bloque" "$(dato "$CONTENIDO/salidas/$VIAJE" landing.cuantos)" "$((bloques + 1))"
contiene "el bloque nuevo se puede escribir" "v[landing.$bloques.texto]" "$(pagina "?s=viaje")"
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" \
  -d "v[landing.$bloques.titulo]=Por qué este viaje" -d "v[landing.$bloques.texto]=Texto de la landing de prueba." > /dev/null
comprobar "se guarda el titular del bloque" "$(dato "$CONTENIDO/salidas/$VIAJE" "landing.$bloques.titulo")" "Por qué este viaje"
comprobar "se guarda el texto del bloque" "$(dato "$CONTENIDO/salidas/$VIAJE" "landing.$bloques.texto")" "Texto de la landing de prueba."
enviar "?s=viaje" -d "csrf=$(csrf "?s=viaje")" -d "accion=viaje" -d "archivo=$VIAJE" -d "lista_del=landing" -d "lista_idx[landing]=$bloques" > /dev/null
comprobar "se quita el bloque" "$(dato "$CONTENIDO/salidas/$VIAJE" landing.cuantos)" "$bloques"

echo "== Interruptor de WhatsApp / formulario =="
guardar textos -d "c[sitio|contactoPrincipal]=whatsapp"
comprobar "se puede volver a WhatsApp" "$(dato "$CONTENIDO/site.json" contactoPrincipal)" "whatsapp"
guardar textos -d "c[sitio|contactoPrincipal]=formulario" -d "c[sitio|textoFormulario]=Reservar plaza"
comprobar "y dejarlo en formulario" "$(dato "$CONTENIDO/site.json" contactoPrincipal)" "formulario"
comprobar "con su texto de botón" "$(dato "$CONTENIDO/site.json" textoFormulario)" "Reservar plaza"

echo "== El panel se actualiza solo =="
secciones=$(pagina "?s=secciones")
contiene "avisa de que hay una versión más nueva" "versión más nueva" "$secciones"
guardar actualizar
if grep -q "version vieja" "$DIR/panel/estilo.php"; then falla "no se actualizó el archivo"; else ok "se pone al día solo desde GitHub"; fi
if ls -d "$DIR/panel/.copias"/* > /dev/null 2>&1; then ok "guarda copia de lo que sustituye"; else falla "no guarda copia"; fi
despues=$(pagina "?s=secciones")
no_contiene "ya no avisa de versión nueva" "versión más nueva" "$despues"
contiene "el panel sigue funcionando después" "Secciones de la portada" "$despues"

echo
echo "Guardados registrados (los últimos):"
tail -n 8 "$DIR/repo/.commits.log" 2>/dev/null || echo "  (ninguno)"
echo
if [ "$FALLOS" -eq 0 ]; then echo "RESULTADO: todo correcto"; else echo "RESULTADO: $FALLOS fallo(s)"; fi
exit "$FALLOS"

# repaso completo del 15/11
