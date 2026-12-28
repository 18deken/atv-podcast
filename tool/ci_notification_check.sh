#!/usr/bin/env bash
# Corre en el emulador de CI: lanza la prueba de integración y, mientras
# suena el audio, busca la notificación de ATV Podcast con adb.
set -u
PKG=mx.atv.podcast
LOG=/tmp/prueba_notificacion.log
flutter test integration_test/notification_test.dart -d emulator-5554 \
  > "$LOG" 2>&1 &
TEST_PID=$!
granted=0
found=0
for _ in $(seq 1 200); do
  sleep 3
  if [ "$granted" = 0 ] && adb shell pm list packages | grep -q "$PKG"; then
    # Como un usuario que aceptó el permiso de notificaciones.
    adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS || true
    granted=1
  fi
  if grep -q "ATV_PRUEBA sonando" "$LOG" 2>/dev/null; then
    sleep 5
    adb shell dumpsys notification --noredact > /tmp/notificaciones.txt
    if grep -q "pkg=$PKG" /tmp/notificaciones.txt; then found=1; fi
    break
  fi
  if ! kill -0 "$TEST_PID" 2>/dev/null; then break; fi
done
wait "$TEST_PID"
TEST_RC=$?
echo "===== salida de la prueba"; tail -60 "$LOG"
echo "===== notificación de $PKG"
grep -A25 "pkg=$PKG" /tmp/notificaciones.txt 2>/dev/null | head -60 || true
echo "===== logcat (audio)"
adb logcat -d | grep -iE "audioservice|audio_service|ryanheise|MediaSession|startForeground|FATAL|AndroidRuntime|$PKG" | tail -120
if [ "$TEST_RC" != 0 ]; then echo "La prueba falló ($TEST_RC)"; exit 1; fi
if [ "$found" != 1 ]; then echo "No apareció la notificación"; exit 1; fi
echo "La notificación de reproducción apareció"
