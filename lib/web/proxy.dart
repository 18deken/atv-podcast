/// En la versión web, el navegador no deja leer la mayoría de los feeds
/// RSS ni las APIs de Apple (no mandan permiso CORS). Por eso esas
/// lecturas pasan por `/api/fetch` del mismo sitio (Worker de Cloudflare
/// en `worker/`). En Android/iOS se pide directo, como siempre.
library;

import 'package:flutter/foundation.dart';

Uri viaWebProxy(Uri uri) {
  if (!kIsWeb) return uri;
  return Uri.base.resolveUri(
    Uri(path: '/api/fetch', queryParameters: {'u': uri.toString()}),
  );
}
