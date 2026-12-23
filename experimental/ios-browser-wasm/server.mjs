// server.mjs - Zero-dependency Node.js HTTP server for the apksim iOS Browser Simulator Prototype
// Works identically in standard Docker containers, local Node, or browser WebContainers.

import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createSimEngine } from './public/sim-engine.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC_DIR = path.join(__dirname, 'public');
const PORT = parseInt(process.env.PORT || '8090', 10);
const HOST = process.env.HOST || '127.0.0.1';
const BEAM_URL = process.env.APKSIM_BEAM_URL || '';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
};

const wasmPath = path.join(PUBLIC_DIR, 'ios_uikit_runtime.wasm');
const wasmBytes = fs.readFileSync(wasmPath);
const headlessEngine = await createSimEngine(wasmBytes);

function setSecurityHeaders(res) {
  // Enable SharedArrayBuffer / WebContainer / WASM threads compatibility
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
  res.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
  res.setHeader('Cache-Control', 'no-store');
}

function sendJson(res, status, obj) {
  setSecurityHeaders(res);
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(obj));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let data = '';
    req.on('data', (chunk) => {
      data += chunk;
      if (data.length > 1024 * 64) reject(new Error('Body too large'));
    });
    req.on('end', () => resolve(data));
    req.on('error', reject);
  });
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);

    if (url.pathname === '/api/health') {
      return sendJson(res, 200, {
        ok: true,
        runtime: 'wasm32-coregraphics',
        wasmBytes: wasmBytes.byteLength,
        state: headlessEngine.getState(),
      });
    }

    if (url.pathname === '/api/beam/status') {
      return sendJson(res, 200, {
        configured: Boolean(BEAM_URL),
        remoteUrl: BEAM_URL || null,
        mode: BEAM_URL ? 'hybrid-wasm+remote-macos-beam' : 'browser-wasm-local-only',
        note: BEAM_URL
          ? 'Unmodified native arm64/simulator .ipa payloads can be bridged to the configured macOS apksim beam worker.'
          : 'Set APKSIM_BEAM_URL=https://<macos-worker> to bridge unmodified native .ipa/.app.zip binaries to a macOS apksim host.',
      });
    }

    if (url.pathname === '/api/shot.png') {
      const { png } = headlessEngine.capturePng();
      setSecurityHeaders(res);
      res.writeHead(200, {
        'Content-Type': 'image/png',
        'Content-Length': String(png.byteLength),
      });
      return res.end(Buffer.from(png));
    }

    if (url.pathname === '/api/control') {
      let cmd = url.searchParams.get('cmd') || '';
      if (req.method === 'POST') {
        const raw = await readBody(req);
        try {
          const parsed = JSON.parse(raw);
          cmd = parsed.cmd || '';
        } catch {
          cmd = raw.trim();
        }
      }
      const result = headlessEngine.executeCommand(cmd);
      const payload = {
        ok: result.ok,
        cmd,
        output: result.output,
        state: headlessEngine.getState(),
      };
      if (result.shot) {
        payload.shot = {
          width: result.shot.width,
          height: result.shot.height,
          bytes: result.shot.png.byteLength,
        };
      }
      return sendJson(res, result.ok ? 200 : 400, payload);
    }

    // Static assets under public/
    const relPath = url.pathname === '/' ? 'index.html' : url.pathname.replace(/^\/+/, '');
    const resolved = path.resolve(PUBLIC_DIR, relPath);
    if (!resolved.startsWith(PUBLIC_DIR)) {
      res.writeHead(403);
      return res.end('Forbidden');
    }
    if (!fs.existsSync(resolved) || fs.statSync(resolved).isDirectory()) {
      res.writeHead(404);
      return res.end('Not Found');
    }

    const ext = path.extname(resolved).toLowerCase();
    const content = fs.readFileSync(resolved);
    setSecurityHeaders(res);
    res.writeHead(200, {
      'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
      'Content-Length': String(content.byteLength),
    });
    res.end(content);
  } catch (err) {
    sendJson(res, 500, { ok: false, error: err.message });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`apksim-ios-browser-proto listening on http://${HOST}:${PORT}`);
});
