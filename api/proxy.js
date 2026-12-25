export const config = {
  api: {
    bodyParser: false,
    responseLimit: false,
  },
};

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

function setCors(res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', '*');
  res.setHeader('Access-Control-Expose-Headers', '*');
}

function makeProxyUrl(targetUrl, headersJson) {
  const params = new URLSearchParams();
  params.set('url', targetUrl);
  if (headersJson) {
    params.set('headers', headersJson);
  }
  return `/api/proxy?${params.toString()}`;
}

function rewriteM3u8(text, baseUrl, headersJson) {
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
            return `URI="${makeProxyUrl(abs, headersJson)}"`;
          } catch {
            return `URI="${uri}"`;
          }
        });
      }
      try {
        const abs = new URL(trimmed, base).toString();
        return makeProxyUrl(abs, headersJson);
      } catch {
        return line;
      }
    })
    .join('\n');
}

function rewriteMpd(text, baseUrl, headersJson, origin) {
  const dirUrl = new URL('.', baseUrl).toString();
  const proxiedBase = `${origin}${makeProxyUrl(dirUrl, headersJson)}`;
  if (/<BaseURL>/i.test(text)) {
    return text.replace(/<BaseURL>([^<]+)<\/BaseURL>/gi, (_, inner) => {
      try {
        const abs = new URL(inner.trim(), baseUrl).toString();
        return `<BaseURL>${origin}${makeProxyUrl(abs, headersJson)}</BaseURL>`;
      } catch {
        return `<BaseURL>${inner}</BaseURL>`;
      }
    });
  }
  return text.replace(/(<MPD\b[^>]*>)/i, `$1\n  <BaseURL>${proxiedBase}</BaseURL>`);
}

export default async function handler(req, res) {
  setCors(res);

  if (req.method === 'OPTIONS') {
    res.status(204).end();
    return;
  }

  const targetUrl = req.query?.url;
  if (!targetUrl || typeof targetUrl !== 'string') {
    res.status(400).json({ error: 'Missing url query parameter' });
    return;
  }

  let parsedTarget;
  try {
    parsedTarget = new URL(targetUrl);
    if (parsedTarget.protocol !== 'http:' && parsedTarget.protocol !== 'https:') {
      res.status(400).json({ error: 'Unsupported protocol' });
      return;
    }
  } catch {
    res.status(400).json({ error: 'Invalid target URL' });
    return;
  }

  const headersJson = typeof req.query?.headers === 'string' ? req.query.headers : '';
  const forwardHeaders = {
    'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
  };

  if (headersJson) {
    try {
      const custom = JSON.parse(headersJson);
      if (custom && typeof custom === 'object') {
        for (const [k, v] of Object.entries(custom)) {
          if (v !== undefined && v !== null && !HOP_BY_HOP.has(k.toLowerCase())) {
            forwardHeaders[k] = String(v);
          }
        }
      }
    } catch {
      // Ignore malformed headers JSON
    }
  }

  if (req.headers.range) {
    forwardHeaders['Range'] = req.headers.range;
  }
  if (req.headers['content-type'] && !forwardHeaders['content-type'] && !forwardHeaders['Content-Type']) {
    forwardHeaders['Content-Type'] = req.headers['content-type'];
  }

  let bodyBuffer;
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    const chunks = [];
    for await (const chunk of req) {
      chunks.push(chunk);
    }
    if (chunks.length > 0) {
      bodyBuffer = Buffer.concat(chunks);
    }
  }

  try {
    const upstream = await fetch(parsedTarget.toString(), {
      method: req.method,
      headers: forwardHeaders,
      body: bodyBuffer,
      redirect: 'follow',
    });

    const contentType = upstream.headers.get('content-type') || '';
    const lowerPath = parsedTarget.pathname.toLowerCase();
    const isPlaylist =
      contentType.toLowerCase().includes('mpegurl') ||
      lowerPath.endsWith('.m3u8');
    const isMpd =
      contentType.toLowerCase().includes('dash+xml') ||
      lowerPath.endsWith('.mpd');

    if (isPlaylist) {
      const playlistText = await upstream.text();
      const rewritten = rewriteM3u8(playlistText, upstream.url || parsedTarget.toString(), headersJson);
      res.status(upstream.status);
      res.setHeader('Content-Type', 'application/vnd.apple.mpegurl; charset=utf-8');
      res.send(rewritten);
      return;
    }

    if (isMpd && upstream.ok) {
      const mpdText = await upstream.text();
      const proto = req.headers['x-forwarded-proto'] || 'https';
      const host = req.headers.host || 'lexstream.vercel.app';
      const rewritten = rewriteMpd(mpdText, upstream.url || parsedTarget.toString(), headersJson, `${proto}://${host}`);
      res.status(upstream.status);
      res.setHeader('Content-Type', 'application/dash+xml; charset=utf-8');
      res.send(rewritten);
      return;
    }

    res.status(upstream.status);
    for (const [k, v] of upstream.headers.entries()) {
      const lower = k.toLowerCase();
      if (HOP_BY_HOP.has(lower) || lower === 'content-encoding' || lower.startsWith('access-control-')) {
        continue;
      }
      res.setHeader(k, v);
    }
    const filename = req.query?.filename;
    if (filename && typeof filename === 'string') {
      const safeName = filename.replace(/["\\\r\n]/g, '_');
      res.setHeader('Content-Disposition', `attachment; filename="${safeName}"`);
    }

    const arrayBuf = await upstream.arrayBuffer();
    res.send(Buffer.from(arrayBuf));
  } catch (err) {
    res.status(502).json({ error: 'Proxy request failed', details: String(err) });
  }
}
