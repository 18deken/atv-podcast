# ATV Podcast

App de podcasts para Android y iPhone/iPad, simple y sin cuentas, con una
experiencia parecida a la del desaparecido Google Podcasts (marca, diseño e
icono propios de ATV). Hecha en Flutter.

- Nombre visible: **ATV Podcast** · ID: `mx.atv.podcast` · Versión 1.0.0+1
- Repo: `18deken/atv-podcast`

## Qué hace (Fase 1)

- **Inicio**: fila de suscripciones, "Seguir escuchando" con tu progreso y
  "Episodios nuevos" de los programas que sigues (se refresca al abrir y
  con pull-to-refresh).
- **Explorar**: Top programas en México (chart público de Apple), buscador
  (iTunes Search API, país MX) y categorías.
- **Actividad**: seguir escuchando, cola, descargas, favoritos y tus
  suscripciones; añadir podcast por URL RSS e importar/exportar OPML.
- **Ficha del programa**: portada, descripción, suscribirse/cancelar y
  episodios leídos del RSS real del feed.
- **Reproductor**: segundo plano con controles del sistema y notificación
  (audio_service + just_audio), -10 s / +30 s, velocidad 0.5x–3x,
  temporizador de apagado, seek, mini-reproductor, siguiente episodio
  automático (cola manual primero, luego el siguiente del programa).
- **Descargas offline** con indicador de progreso; se reproducen desde el
  archivo local.
- **Persistencia local** en JSON (suscripciones, progreso, reproducidos,
  favoritos, cola, descargas). Sin cuentas ni servidores propios.
- Modo claro y oscuro según el sistema.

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

> El repo solo guarda archivos de texto: los iconos PNG y
> `android/gradle/wrapper/gradle-wrapper.jar` se regeneran en CI (ver el
> workflow). El icono adaptativo de Android es vectorial XML
> (`res/drawable/ic_launcher_foreground.xml`), así que en Android 8+ el
> icono se ve bien incluso sin generar los PNG.

## Descargables (CI)

El workflow `.github/workflows/ci.yml`:

1. Analiza y corre las pruebas.
2. Compila el **APK** (release, instalable directo) y el **IPA sin firma**
   (para AltStore/SideStore) y los sube como artifacts.
3. Con un tag `v*` o ejecución manual, publica un **GitHub Release** con
   ambos archivos como assets para descargar con enlace directo.

## Límites honestos de la Fase 1

- Sin cuenta ni sincronización entre aparatos (todo vive en el teléfono).
- Sin notificaciones push de episodios nuevos: los nuevos se ven al abrir
  la app o refrescar.
- El catálogo es el de Apple (búsqueda + top MX); algunos podcasts que no
  estén en Apple solo se pueden añadir por URL RSS u OPML.
- El APK va firmado con la clave debug: sirve para instalar directo, no
  para Play Store. El IPA va sin firmar: necesita AltStore/SideStore o
  firma con Apple Developer.
- Android 8.0 (API 26) o superior.

## Siguientes pasos (Fase 2)

- Podcast Index detrás de un proxy propio (atvapp.cc) para mejor búsqueda
  y descubrimiento sin exponer claves.
- Sincronización con la cuenta familiar de ATV (atv-sync): suscripciones,
  progreso y cola entre aparatos.
- Notificaciones de episodios nuevos, capítulos y transcripciones cuando
  el feed los traiga, Android Auto / CarPlay y widgets.
