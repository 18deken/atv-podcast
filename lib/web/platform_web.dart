/// Funciones del navegador (solo se compilan en la versión web).
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Lee un valor guardado en el navegador (localStorage).
String? readSaved(String key) => web.window.localStorage.getItem(key);

/// Guarda un valor en el navegador (localStorage).
void writeSaved(String key, String value) =>
    web.window.localStorage.setItem(key, value);

/// Hace que el navegador descargue [bytes] como un archivo [fileName].
void saveFileInBrowser(Uint8List bytes, String fileName, String mimeType) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
