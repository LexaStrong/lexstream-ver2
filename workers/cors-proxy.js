const HOP_BY_HOP = new Set([
  'connection',
  'keep-alive',
  'proxy-authenticate',
  'proxy-authorization',
  'te',
  'trailer',
  'transfer-encoding',
  'upgrade',
  'host',
  'content-length',
]);

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS',
    'Access-Control-Allow-Headers': '*',
    'Access-Control-Expose-Headers': '*',
  };
}

function makeProxyUrl(workerOrigin, targetUrl, headersJson) {
  const u = new URL(workerOrigin);
  u.searchParams.set('url', targetUrl);
  if (headersJson) u.searchParams.set('headers', headersJson);
  return u.toString();
}

function rewriteM3u8(text, baseUrl, headersJson, workerOrigin) {
  const base = new URL(baseUrl);
  return text
    .split('\n')
    .map((line) => {
      const trimmed = line.trim();
      if (!trimmed) return line;
      if (trimmed.startsWith('#')) {
        return line.replace(/URI="([^"]+)"/gi, (_, uri) => {
          try {
            const abs = new URL(uri, base).toString();
            return `URI="${makeProxyUrl(workerOrigin, abs, headersJson)}"`;
          } catch {
            return `URI="${uri}"`;
          }
        });
      }
      try {
        const abs = new URL(trimmed, base).toString();
        return makeProxyUrl(workerOrigin, abs, headersJson);
      } catch {
        return line;
      }
    })
    .join('\n');
}

function rewriteMpd(text, baseUrl, headersJson, workerOrigin) {
  const dirUrl = new URL('.', baseUrl).toString();
  const proxiedBase = makeProxyUrl(workerOrigin, dirUrl, headersJson);
  if (/<BaseURL>/i.test(text)) {
    return text.replace(/<BaseURL>([^<]+)<\/BaseURL>/gi, (_, inner) => {
      try {
        const abs = new URL(inner.trim(), baseUrl).toString();
        return `<BaseURL>${makeProxyUrl(workerOrigin, abs, headersJson)}</BaseURL>`;
      } catch {
        return `<BaseURL>${inner}</BaseURL>`;
      }
    });
  }
  return text.replace(/(<MPD\b[^>]*>)/i, `$1\n  <BaseURL>${proxiedBase}</BaseURL>`);
}

export default {
  async fetch(request) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    const reqUrl = new URL(request.url);
    const target = reqUrl.searchParams.get('url');
    if (!target) {
      return new Response(JSON.stringify({ error: 'Missing url query parameter' }), {
        status: 400,
        headers: { 'Content-Type': 'application/json', ...corsHeaders() },
      });
    }

    let parsedTarget;
    try {
      parsedTarget = new URL(target);
      if (parsedTarget.protocol !== 'http:' && parsedTarget.protocol !== 'https:') {
        throw new Error('Unsupported protocol');
      }
    } catch {
      return new Response(JSON.stringify({ error: 'Invalid target URL' }), {
        status: 400,
        headers: { 'Content-Type': 'application/json', ...corsHeaders() },
      });
    }

    const headersJson = reqUrl.searchParams.get('headers') || '';
    const forwardHeaders = new Headers();
    forwardHeaders.set(
      'User-Agent',
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36'
    );

    if (headersJson) {
      try {
        const custom = JSON.parse(headersJson);
        if (custom && typeof custom === 'object') {
          for (const [k, v] of Object.entries(custom)) {
            if (v !== undefined && v !== null && !HOP_BY_HOP.has(k.toLowerCase())) {
              forwardHeaders.set(k, String(v));
            }
          }
        }
      } catch {
        // Ignore malformed headers JSON
      }
    }

    const range = request.headers.get('range');
    if (range) forwardHeaders.set('Range', range);

    const contentTypeIn = request.headers.get('content-type');
    if (contentTypeIn && !forwardHeaders.has('content-type')) {
      forwardHeaders.set('Content-Type', contentTypeIn);
    }

    const init = {
      method: request.method,
      headers: forwardHeaders,
      redirect: 'follow',
    };
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      init.body = request.body;
    }

    const upstream = await fetch(parsedTarget.toString(), init);
    const contentType = (upstream.headers.get('content-type') || '').toLowerCase();
    const lowerPath = parsedTarget.pathname.toLowerCase();
    const workerOrigin = `${reqUrl.protocol}//${reqUrl.host}${reqUrl.pathname}`;

    if (contentType.includes('mpegurl') || lowerPath.endsWith('.m3u8')) {
      const playlistText = await upstream.text();
      const rewritten = rewriteM3u8(playlistText, upstream.url || parsedTarget.toString(), headersJson, workerOrigin);
      return new Response(rewritten, {
        status: upstream.status,
        headers: {
          'Content-Type': 'application/vnd.apple.mpegurl; charset=utf-8',
          ...corsHeaders(),
        },
      });
    }

    if ((contentType.includes('dash+xml') || lowerPath.endsWith('.mpd')) && upstream.ok) {
      const mpdText = await upstream.text();
      const rewritten = rewriteMpd(mpdText, upstream.url || parsedTarget.toString(), headersJson, workerOrigin);
      return new Response(rewritten, {
        status: upstream.status,
        headers: {
          'Content-Type': 'application/dash+xml; charset=utf-8',
          ...corsHeaders(),
        },
      });
    }

    const resHeaders = new Headers();
    for (const [k, v] of upstream.headers.entries()) {
      const lower = k.toLowerCase();
      if (HOP_BY_HOP.has(lower) || lower === 'content-encoding' || lower.startsWith('access-control-')) {
        continue;
      }
      resHeaders.set(k, v);
    }
    const filename = reqUrl.searchParams.get('filename');
    if (filename) {
      const safeName = filename.replace(/["\\\r\n]/g, '_');
      resHeaders.set('Content-Disposition', `attachment; filename="${safeName}"`);
    }
    for (const [k, v] of Object.entries(corsHeaders())) {
      resHeaders.set(k, v);
    }

    return new Response(upstream.body, {
      status: upstream.status,
      headers: resHeaders,
    });
  },
};
