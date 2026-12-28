#!/usr/bin/env bash
# Corre en el emulador de CI. Compila un APK release con la entrada
# tool/probe/notification_probe.dart (mismo manifiesto, R8 y reducción de
# recursos que el APK publicado), lo abre y busca con adb la notificación
# del reproductor. Si se pasa "sin-keep", primero prueba sin
# res/raw/keep.xml para mostrar que sin él la notificación no sale.
set -u
PKG=mx.atv.podcast
KEEP=android/app/src/main/res/raw/keep.xml

probar() {
  local nombre=$1
  echo "===== [$nombre] compilando APK release de prueba"
  flutter build apk --release -t tool/probe/notification_probe.dart \
    > "/tmp/build_$nombre.log" 2>&1 || { tail -40 "/tmp/build_$nombre.log"; return 2; }
  local apk=build/app/outputs/flutter-apk/app-release.apk
  unzip -p "$apk" resources.arsc | grep -a -c "audio_service_pause" \
    | sed "s/^/[$nombre] recursos audio_service_pause en el APK: /"
  adb uninstall "$PKG" >/dev/null 2>&1 || true
  adb install -r "$apk" >/dev/null
  adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS || true
  adb logcat -c
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
  local found=0
  for _ in $(seq 1 20); do
    sleep 3
    adb shell dumpsys notification --noredact > "/tmp/notif_$nombre.txt"
    if grep -q "NotificationRecord.*pkg=$PKG" "/tmp/notif_$nombre.txt"; then
      found=1
      break
    fi
  done
  echo "===== [$nombre] notificación de $PKG"
  grep -A30 "NotificationRecord.*pkg=$PKG" "/tmp/notif_$nombre.txt" | head -40 || true
  echo "===== [$nombre] logcat"
  adb logcat -d | grep -iE "ATV_PRUEBA|audioservice|ryanheise|Bad notification|RemoteServiceException|startForeground|FATAL|AndroidRuntime|NotificationService.*$PKG" | tail -60
  adb shell am force-stop "$PKG" || true
  [ "$found" = 1 ]
}

rc=0
if [ "${1:-}" = "sin-keep" ]; then
  mv "$KEEP" /tmp/keep.xml
  if probar sin-keep; then echo "[sin-keep] la notificación SÍ salió"; else echo "[sin-keep] la notificación NO salió"; fi
  mv /tmp/keep.xml "$KEEP"
fi
if probar con-keep; then
  echo "[con-keep] La notificación de reproducción apareció"
else
  echo "[con-keep] No apareció la notificación"
  rc=1
fi
exit $rc
