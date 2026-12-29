/**
 * Voxa — Worker de Cloudflare para la versión web de ATV Podcast
 * (https://voxa.atvapp.cc).
 *
 * - Los archivos de la app (build/web de Flutter) los sirve Cloudflare
 *   directo como "static assets": no cuentan como solicitudes del Worker.
 * - Este código solo corre en /api/*:
 *     GET /api/fetch?u=<url>  → lee un feed RSS o una API de Apple por el
 *                               navegador, que no puede hacerlo solo porque
 *                               esos sitios no mandan permiso CORS.
 *     GET /api/ping           → {ok:true}
 *
 * Para no volverse un proxy abierto ni gastar el plan gratuito:
 *   - Solo responde a la propia página (mismo sitio), no a otras webs.
 *   - El AUDIO nunca pasa por aquí (el reproductor lo pide directo):
 *     se rechazan audio/*, video/* y archivos .mp3/.m4a/etc.
 *   - Límite de 15 MB por respuesta y caché de 10 minutos en Cloudflare.
 */

const UA = "ATVPodcast/1.5 (web; +https://voxa.atvapp.cc)";
const MAX_BYTES = 15 * 1024 * 1024;
const CACHE_SECONDS = 600;
const MEDIA_PATH = /\.(mp3|m4a|m4b|aac|ogg|oga|opus|wav|flac|mp4|m4v|mov|webm|mkv|ts|m3u8)(\?|$)/i;
const PRIVATE_HOST = /^(localhost|127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.|0\.|\[|::1$)|\.(local|internal|localhost)$/i;

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (url.pathname === "/api/ping") return json({ ok: true, app: "voxa" });
    if (url.pathname !== "/api/fetch") return json({ error: "No encontrado" }, 404);
    if (request.method !== "GET") return json({ error: "Método no permitido" }, 405);

    // Solo la propia página: los navegadores mandan Sec-Fetch-Site.
    const site = request.headers.get("Sec-Fetch-Site");
    const origin = request.headers.get("Origin");
    const sameSite = site === "same-origin" || (origin !== null && origin === url.origin);
    if (!sameSite) return json({ error: "Solo para la app de ATV Podcast" }, 403);

    let target;
    try {
      target = new URL(url.searchParams.get("u") || "");
    } catch {
      return json({ error: "Dirección inválida" }, 400);
    }
    if (!/^https?:$/.test(target.protocol) || PRIVATE_HOST.test(target.hostname) || target.username || target.password) {
      return json({ error: "Dirección no permitida" }, 400);
    }
    if (MEDIA_PATH.test(target.pathname)) {
      return json({ error: "El audio no pasa por aquí" }, 415);
    }

    const cache = caches.default;
    const cacheKey = new Request(`https://voxa-cache.invalid/${encodeURIComponent(target.toString())}`);
    const cached = await cache.match(cacheKey);
    if (cached) return cached;

    let upstream;
    try {
      upstream = await fetch(target.toString(), {
        headers: {
          "User-Agent": UA,
          Accept: "application/rss+xml, application/xml, text/xml, application/json, */*;q=0.5",
        },
        redirect: "follow",
        cf: { cacheTtl: CACHE_SECONDS, cacheEverything: true },
      });
    } catch (e) {
      return json({ error: "No se pudo leer el feed" }, 502);
    }

    const type = (upstream.headers.get("Content-Type") || "").toLowerCase();
    if (type.startsWith("audio/") || type.startsWith("video/")) {
      upstream.body?.cancel();
      return json({ error: "El audio no pasa por aquí" }, 415);
    }
    const length = Number(upstream.headers.get("Content-Length") || 0);
    if (length > MAX_BYTES) {
      upstream.body?.cancel();
      return json({ error: "El feed es demasiado grande" }, 413);
    }

    const body = await readLimited(upstream.body, MAX_BYTES);
    if (body === null) return json({ error: "El feed es demasiado grande" }, 413);

    const response = new Response(body, {
      status: upstream.status,
      headers: {
        "Content-Type": type || "application/octet-stream",
        "Cache-Control": upstream.ok ? `public, max-age=${CACHE_SECONDS}` : "no-store",
        "X-Content-Type-Options": "nosniff",
      },
    });
    if (upstream.ok) ctx.waitUntil(cache.put(cacheKey, response.clone()));
    return response;
  },
};

async function readLimited(stream, max) {
  if (!stream) return new Uint8Array();
  const reader = stream.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > max) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (const c of chunks) {
    out.set(c, offset);
    offset += c.byteLength;
  }
  return out;
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });
}
