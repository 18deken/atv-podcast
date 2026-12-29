/// Versión vacía para Android/iOS: en el teléfono estas funciones del
/// navegador no se usan (la app guarda en un archivo JSON).
library;

import 'dart:typed_data';

String? readSaved(String key) => null;

void writeSaved(String key, String value) {}

void saveFileInBrowser(Uint8List bytes, String fileName, String mimeType) {}
