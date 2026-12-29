/// Puente a las funciones del navegador: en web usa localStorage y
/// descargas del navegador; en el teléfono no hace nada.
library;

export 'platform_stub.dart' if (dart.library.js_interop) 'platform_web.dart';
