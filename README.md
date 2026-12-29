# ATV Podcast

App de podcasts para Android y iPhone/iPad, simple y sin cuentas, con una
interfaz inspirada en las capturas de Google Podcasts para iOS y la marca
propia **ATV PODCAST** (cuadro morado con barras blancas tipo ondas; logo
oficial en `assets/branding/` e iconos generados en CI desde él).
Hecha en Flutter.

- Nombre visible: **ATV Podcast** · ID: `mx.atv.podcast` · Versión 1.5.0+6
- Repo: `18deken/atv-podcast`

## Qué hace

- **Bienvenida** la primera vez, con el logo ATV PODCAST y botón para
  empezar; estado vacío de favoritos si aún no sigues programas.
- **Inicio**: logo centrado y avatar de ajustes, fila de portadas de tus
  suscripciones, "Seguir escuchando" y "Episodios nuevos" en lista estilo
  Google Podcasts (programa y fecha, título, descripción, pastilla de play
  con duración, cola y descarga). Pull-to-refresh.
- **Explorar**: buscador redondeado, pestañas de categorías (Para ti,
  Noticias, Negocios, Artes, Comedia…), "Populares y en tendencia" con
  portadas horizontales y Top programas en México (chart público de
  Apple; búsqueda con iTunes Search API, país MX).
- **Actividad**: pestañas Tu cola / Descargas / Historial (con estado
  "restantes"/"Completado") / Suscripciones (con favoritos); añadir
  podcast por URL RSS e importar/exportar OPML.
- **Ficha del programa**: título y autor a la izquierda, portada grande a
  la derecha, pastilla Suscrito/Suscribirse, compartir, descripción y
  "Episodios disponibles" con orden reciente/antiguo, leídos del RSS real.
- **Reproductor**: portada grande centrada, título y programa, -10 s /
  pausa morada / +30 s, progreso con tiempos y fila inferior (cola,
  temporizador, velocidad 0.5x–3x, descarga, notas); segundo plano con
  controles del sistema (audio_service + just_audio), mini-reproductor y
  siguiente episodio automático (cola manual primero).
- **Descargas offline** con indicador de progreso; se reproducen desde el
  archivo local.
- **Persistencia local** en JSON (suscripciones, progreso/historial,
  favoritos, cola, descargas, tema y bienvenida). Sin cuentas.
- **Tema claro blanco y tema oscuro negro**, completos, con acento
  morado/magenta de la marca; selector Sistema / Claro / Oscuro en
  ajustes (avatar), persistente.

## Versión web (voxa.atvapp.cc)

La misma app de Flutter corre en el navegador en **https://voxa.atvapp.cc**.

- Se aloja en **Cloudflare Workers** (Worker `voxa`, código en
  `worker/index.js`) con el dominio `voxa.atvapp.cc` (DNS y HTTPS de
  Cloudflare).
- `.github/workflows/web.yml` compila la web en cada push a `main` y la
  deja en la rama **`web-dist`**; el Worker lee la app de esa rama (con
  caché de Cloudflare). No hace falta ningún token.
- Opcional: con el secreto `CLOUDFLARE_API_TOKEN` (plantilla *Edit
  Cloudflare Workers*, cuenta y zona `atvapp.cc`) el flujo también corre
  `wrangler deploy` (`wrangler.jsonc`) y la app pasa a servirse como static
  assets de Cloudflare.
- **Feeds**: el navegador no puede leer la mayoría de los RSS ni las APIs
  de Apple (no mandan CORS), así que en web esas lecturas pasan por
  `/api/fetch` del mismo sitio (`worker/index.js`). Solo responde a la
  propia página, nunca pasa audio y guarda en caché 10 minutos.
- **Audio**: se reproduce directo desde el servidor del podcast; los
  controles salen en el navegador y en la pantalla de bloqueo (Media
  Session).
- **Guardado**: suscripciones, progreso, cola, etc. quedan en el
  navegador (`localStorage`), igual que el JSON del teléfono.
- **Descargas offline**: solo en la app de Android; en web se ocultan.
- OPML: importar abre el selector de archivos y exportar baja el archivo.

```bash
python3 tool/generate_icons.py   # también genera favicon e iconos web
flutter build web --release
npx wrangler dev                 # prueba local con el Worker
```

## Cómo compilar

Requisitos: Flutter (canal stable) y, para los iconos, Python con Pillow.

```bash
pip install pillow
python3 tool/generate_icons.py   # genera los PNG de iconos (no van en el repo)
flutter pub get
flutter analyze
flutter test
flutter build apk --release      # Android (firmado con clave debug)
flutter build ios --release --no-codesign   # iOS sin firma (solo en Mac)
```

> Logo: `assets/branding/logo_original.png` es el logo oficial (cuadro
> morado con barras y "ATV PODCAST"). De él salen, con
> `python3 tool/prepare_logo.py` (Pillow + numpy), los PNG que usa la app
> (`logo.png`, `mark.png`, `bars.png`, `wordmark_dark.png`,
> `wordmark_light.png`) y el icono de la notificación
> (`res/drawable/ic_stat_atv.xml`). Esos sí van en el repo.
> Los iconos PNG del launcher y `android/gradle/wrapper/gradle-wrapper.jar`
> no se guardan: se regeneran en CI (ver el workflow).

## Descargables (CI)

El workflow `.github/workflows/ci.yml`:

1. Analiza y corre las pruebas.
2. Compila el **APK** (release, instalable directo) y lo sube como artifact.
3. Con un tag `v*` o ejecución manual, publica un **GitHub Release** con
   el APK como asset para descargar con enlace directo.

iOS está en pausa: el código de `ios/` se conserva, pero el CI ya no
compila el IPA. Para volver a activarlo hay que recuperar el trabajo
`build-ipa` del historial del workflow.

## Límites honestos

- Sin cuenta ni sincronización entre aparatos (todo vive en el teléfono).
- Sin notificaciones push de episodios nuevos: los nuevos se ven al abrir
  la app o refrescar.
- El catálogo es el de Apple (búsqueda + top MX); algunos podcasts que no
  estén en Apple solo se pueden añadir por URL RSS u OPML.
- El APK va firmado con la llave fija del repo (secretos
  `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`
  y `ANDROID_KEY_PASSWORD`), así cada versión se instala encima de la
  anterior. Sin esos secretos el CI firma con una llave debug.
- Android 8.0 (API 26) o superior.

## Siguientes pasos (Fase 2)

- Podcast Index detrás de un proxy propio (atvapp.cc) para mejor búsqueda
  y descubrimiento sin exponer claves.
- Sincronización con la cuenta familiar de ATV (atv-sync): suscripciones,
  progreso y cola entre aparatos.
- Notificaciones de episodios nuevos, capítulos y transcripciones cuando
  el feed los traiga, Android Auto / CarPlay y widgets.
