// sim-engine.js
// Isomorphic (Browser + Node.js) iOS WASM UIKit/CoreGraphics Simulator Engine
// Implements apksim-compatible control commands, UIKit view/accessibility tree, hit-testing, and PNG capture.

const textEncoder = new TextEncoder();

// ---- Minimal Pure-JS PNG Encoder (uncompressed zlib blocks; works in Browser + Node) ----

function crc32(bytes) {
  let c = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) {
    c ^= bytes[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ 0xffffffff) >>> 0;
}

function adler32(bytes) {
  let s1 = 1;
  let s2 = 0;
  for (let i = 0; i < bytes.length; i++) {
    s1 = (s1 + bytes[i]) % 65521;
    s2 = (s2 + s1) % 65521;
  }
  return ((s2 << 16) | s1) >>> 0;
}

function makePngChunk(type, data) {
  const out = new Uint8Array(12 + data.length);
  const v = new DataView(out.buffer);
  v.setUint32(0, data.length, false);
  for (let i = 0; i < 4; i++) out[4 + i] = type.charCodeAt(i);
  out.set(data, 8);
  const crc = crc32(out.subarray(4, 8 + data.length));
  v.setUint32(8 + data.length, crc, false);
  return out;
}

export function encodeRgbaToPng(rgba, width, height) {
  const stride = width * 4;
  const raw = new Uint8Array((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (stride + 1)] = 0; // filter=None
    raw.set(rgba.subarray(y * stride, (y + 1) * stride), y * (stride + 1) + 1);
  }

  // Wrap raw scanlines in valid zlib stored blocks (max 65535 bytes per block)
  const blockCount = Math.ceil(raw.length / 65535);
  const zbuf = new Uint8Array(2 + raw.length + blockCount * 5 + 4);
  zbuf[0] = 0x78; // CMF
  zbuf[1] = 0x01; // FLG
  let zp = 2;
  let rp = 0;
  while (rp < raw.length) {
    const len = Math.min(65535, raw.length - rp);
    const isFinal = rp + len >= raw.length ? 1 : 0;
    zbuf[zp++] = isFinal;
    zbuf[zp++] = len & 0xff;
    zbuf[zp++] = (len >> 8) & 0xff;
    const nlen = (~len) & 0xffff;
    zbuf[zp++] = nlen & 0xff;
    zbuf[zp++] = (nlen >> 8) & 0xff;
    zbuf.set(raw.subarray(rp, rp + len), zp);
    zp += len;
    rp += len;
  }
  const adler = adler32(raw);
  const zv = new DataView(zbuf.buffer);
  zv.setUint32(zp, adler, false);

  const ihdr = new Uint8Array(13);
  const iv = new DataView(ihdr.buffer);
  iv.setUint32(0, width, false);
  iv.setUint32(4, height, false);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const sig = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);
  const cIHDR = makePngChunk('IHDR', ihdr);
  const cIDAT = makePngChunk('IDAT', zbuf);
  const cIEND = makePngChunk('IEND', new Uint8Array(0));

  const png = new Uint8Array(sig.length + cIHDR.length + cIDAT.length + cIEND.length);
  let p = 0;
  for (const part of [sig, cIHDR, cIDAT, cIEND]) {
    png.set(part, p);
    p += part.length;
  }
  return png;
}

// ---- Simulator Engine ----

const TAB_NAMES = ['Home', 'Maps', 'Health', 'Push'];

export async function createSimEngine(wasmBytes) {
  const { instance } = await WebAssembly.instantiate(wasmBytes, {});
  const w = instance.exports;
  const mem = new Uint8Array(w.memory.buffer);
  const startedAt = Date.now();
  let lastPushTitle = '';
  let lastPushBody = '';

  w.sim_init();
  w.sim_render_frame();

  function writeCString(ptr, maxBytes, text) {
    const encoded = textEncoder.encode(String(text || ''));
    const len = Math.min(encoded.length, maxBytes - 1);
    const liveMem = new Uint8Array(w.memory.buffer);
    liveMem.set(encoded.subarray(0, len), ptr);
    liveMem[ptr + len] = 0;
  }

  function getState() {
    return {
      width: w.sim_width(),
      height: w.sim_height(),
      tab: w.sim_get_tab(),
      tabName: TAB_NAMES[w.sim_get_tab()] || 'Home',
      appearance: w.sim_get_dark() ? 'dark' : 'light',
      orientation: w.sim_get_landscape() ? 'landscape' : 'portrait',
      counter: w.sim_get_counter(),
      sensorSteps: w.sim_get_sensor_steps(),
      healthSteps: w.sim_get_health_steps(),
      bluetooth: w.sim_get_bluetooth() ? 'on' : 'off',
      biometricsMode: w.sim_get_bio_mode() ? 'match' : 'nomatch',
      biometricsStatus:
        w.sim_get_bio_status() === 1 ? 'authenticated' :
        w.sim_get_bio_status() === -1 ? 'failed' : 'ready',
      location: {
        lat: Number((w.sim_get_lat_e4() / 10000).toFixed(4)),
        lng: Number((w.sim_get_lng_e4() / 10000).toFixed(4)),
      },
      pushActive: Boolean(w.sim_get_push_active()),
      pushTitle: lastPushTitle,
      pushBody: lastPushBody,
      frames: w.sim_frame_count(),
      uptimeMs: Date.now() - startedAt,
    };
  }

  function getNodes() {
    const st = getState();
    const width = st.width;
    const height = st.height;
    const landscape = st.orientation === 'landscape';
    const pad = 20;
    const cw = width - pad * 2;
    const contentY = landscape ? 44 : 112;
    const nodes = [];

    // Push banner node if active (highest z-order)
    if (st.pushActive) {
      nodes.push({
        id: 'apns-banner',
        cls: 'UNNotificationBannerView',
        text: `${st.pushTitle || 'Notification'}: ${st.pushBody || 'Simulated APNs payload'}`,
        clickable: true,
        bounds: [14, landscape ? 10 : 48, width - 28, 74],
        action: () => {
          w.sim_dismiss_push();
          return 'dismissed push banner';
        },
      });
    }

    // Screen-specific UIKit nodes
    if (st.tab === 0) {
      if (!landscape) {
        nodes.push({
          id: 'counter-value',
          cls: 'UILabel',
          text: `Counter ${st.counter}`,
          clickable: false,
          bounds: [pad, contentY + 56, cw, 56],
        });
        nodes.push({
          id: 'btn-increment',
          cls: 'UIButton',
          text: '+1 Increment',
          clickable: true,
          bounds: [pad + 20, contentY + 142, 165, 52],
          action: () => {
            w.sim_increment_counter(1);
            return `counter=${w.sim_get_counter()}`;
          },
        });
        nodes.push({
          id: 'btn-reset',
          cls: 'UIButton',
          text: 'Reset',
          clickable: true,
          bounds: [pad + 198, contentY + 142, 132, 52],
          action: () => {
            w.sim_reset_counter();
            return 'counter=0';
          },
        });
        const gy = contentY + 240;
        const ry = gy + 112;
        nodes.push({
          id: 'btn-toggle-appearance',
          cls: 'UIButton',
          text: 'Toggle Appearance',
          clickable: true,
          bounds: [pad + 18, ry + 116, cw - 36, 36],
          action: () => {
            w.sim_set_appearance(w.sim_get_dark() ? 0 : 1);
            return `appearance=${w.sim_get_dark() ? 'dark' : 'light'}`;
          },
        });
      } else {
        nodes.push({
          id: 'btn-increment',
          cls: 'UIButton',
          text: '+1 Increment',
          clickable: true,
          bounds: [pad + 20, contentY + 164, 175, 50],
          action: () => {
            w.sim_increment_counter(1);
            return `counter=${w.sim_get_counter()}`;
          },
        });
        nodes.push({
          id: 'btn-reset',
          cls: 'UIButton',
          text: 'Reset',
          clickable: true,
          bounds: [pad + 210, contentY + 164, 160, 50],
          action: () => {
            w.sim_reset_counter();
            return 'counter=0';
          },
        });
      }
    } else if (st.tab === 1) {
      const mapH = landscape ? 170 : 360;
      nodes.push({
        id: 'mk-map-view',
        cls: 'MKMapView',
        text: `Map (${st.location.lat}, ${st.location.lng})`,
        clickable: false,
        bounds: [pad, contentY, cw, mapH],
      });
      if (!landscape) {
        const hudY = contentY + mapH + 14;
        const by = hudY + 136 + 16;
        const bw = Math.floor((cw - 20) / 3);
        nodes.push(
          {
            id: 'btn-loc-sf',
            cls: 'UIButton',
            text: 'SF',
            clickable: true,
            bounds: [pad, by, bw, 46],
            action: () => { w.sim_set_location(377749, -1224194); return 'location=37.7749,-122.4194'; },
          },
          {
            id: 'btn-loc-tokyo',
            cls: 'UIButton',
            text: 'Tokyo',
            clickable: true,
            bounds: [pad + bw + 10, by, bw, 46],
            action: () => { w.sim_set_location(356762, 1396503); return 'location=35.6762,139.6503'; },
          },
          {
            id: 'btn-loc-london',
            cls: 'UIButton',
            text: 'London',
            clickable: true,
            bounds: [pad + (bw + 10) * 2, by, bw, 46],
            action: () => { w.sim_set_location(515072, -1276); return 'location=51.5072,-0.1276'; },
          },
        );
      }
    } else if (st.tab === 2) {
      nodes.push({
        id: 'lbl-sensor-steps',
        cls: 'UILabel',
        text: `Pedometer ${st.sensorSteps} steps`,
        clickable: false,
        bounds: [pad, contentY, cw, 165],
      });
      if (!landscape) {
        const hy = contentY + 185;
        const by = hy + 240;
        const bw = Math.floor((cw - 14) / 2);
        nodes.push(
          {
            id: 'btn-add-steps',
            cls: 'UIButton',
            text: '+250 Steps',
            clickable: true,
            bounds: [pad, by, bw, 52],
            action: () => {
              w.sim_set_sensor_steps(w.sim_get_sensor_steps() + 250);
              return `sensor.steps=${w.sim_get_sensor_steps()}`;
            },
          },
          {
            id: 'btn-sync-health',
            cls: 'UIButton',
            text: 'Sync Health',
            clickable: true,
            bounds: [pad + bw + 14, by, bw, 52],
            action: () => {
              const synced = Math.max(w.sim_get_health_steps(), w.sim_get_sensor_steps());
              w.sim_set_health_steps(synced);
              return `health.steps=${w.sim_get_health_steps()}`;
            },
          },
        );
      }
    } else if (st.tab === 3) {
      if (!landscape) {
        nodes.push({
          id: 'btn-auth-faceid',
          cls: 'UIButton',
          text: 'Authenticate Face ID',
          clickable: true,
          bounds: [pad + 18, contentY + 158, cw - 36, 48],
          action: () => {
            w.sim_trigger_biometrics_auth();
            return `biometrics=${w.sim_get_bio_status() === 1 ? 'authenticated' : 'failed'}`;
          },
        });
        const bty = contentY + 244;
        nodes.push({
          id: 'btn-toggle-bt',
          cls: 'UIButton',
          text: st.bluetooth === 'on' ? 'Turn Off' : 'Turn On',
          clickable: true,
          bounds: [pad + cw - 116, bty + 36, 98, 42],
          action: () => {
            w.sim_set_bluetooth(w.sim_get_bluetooth() ? 0 : 1);
            return `bluetooth=${w.sim_get_bluetooth() ? 'on' : 'off'}`;
          },
        });
        const py = bty + 132;
        nodes.push({
          id: 'btn-send-push',
          cls: 'UIButton',
          text: 'Send Test Push',
          clickable: true,
          bounds: [pad + 18, py + 72, cw - 36, 36],
          action: () => {
            deliverPush('APNs Alert', 'Build verified on WASM runtime');
            return 'push=delivered';
          },
        });
      }
    }

    // Bottom UITabBar items
    const tabH = landscape ? 58 : 86;
    const tabY = height - tabH;
    const tw = Math.floor(width / 4);
    for (let i = 0; i < 4; i++) {
      nodes.push({
        id: `tab-${TAB_NAMES[i].toLowerCase()}`,
        cls: 'UITabBarButton',
        text: TAB_NAMES[i],
        clickable: true,
        selected: st.tab === i,
        bounds: [i * tw, tabY, tw, tabH],
        action: () => {
          w.sim_set_tab(i);
          return `tab=${TAB_NAMES[i]}`;
        },
      });
    }

    return nodes;
  }

  function deliverPush(title, body) {
    lastPushTitle = title;
    lastPushBody = body;
    writeCString(w.sim_push_title_ptr(), 64, title);
    writeCString(w.sim_push_body_ptr(), 96, body);
    w.sim_trigger_push();
  }

  function tapAt(x, y) {
    const ix = Math.round(x);
    const iy = Math.round(y);
    w.sim_record_tap(ix, iy);
    const nodes = getNodes();
    for (const n of nodes) {
      if (!n.clickable) continue;
      const [bx, by, bw, bh] = n.bounds;
      if (ix >= bx && ix <= bx + bw && iy >= by && iy <= by + bh) {
        const res = n.action ? n.action() : 'tapped';
        w.sim_render_frame();
        return { hit: n, result: res };
      }
    }
    w.sim_render_frame();
    return { hit: null, result: 'no-hit' };
  }

  function renderFrame() {
    w.sim_render_frame();
    const ptr = w.sim_framebuffer_ptr();
    const width = w.sim_width();
    const height = w.sim_height();
    const byteLen = width * height * 4;
    const liveMem = new Uint8ClampedArray(w.memory.buffer, ptr, byteLen);
    return { width, height, pixels: liveMem };
  }

  function capturePng() {
    const { width, height, pixels } = renderFrame();
    const rgba = new Uint8Array(pixels.buffer, pixels.byteOffset, pixels.byteLength);
    return { width, height, png: encodeRgbaToPng(rgba, width, height) };
  }

  function formatViewTree() {
    const st = getState();
    const nodes = getNodes();
    const lines = [
      `UIWindow [0,0,${st.width},${st.height}] appearance=${st.appearance} orientation=${st.orientation}`,
      `  UITabBarController selected=${st.tabName}`,
      `    UINavigationController title="${st.tabName}"`,
    ];
    for (const n of nodes) {
      if (n.cls === 'UITabBarButton') continue;
      lines.push(`      ${n.cls}#${n.id} [${n.bounds.join(',')}] text="${n.text}" clickable=${n.clickable}`);
    }
    lines.push(`    UITabBar [0,${st.height - (st.orientation === 'landscape' ? 58 : 86)},${st.width},${st.orientation === 'landscape' ? 58 : 86}]`);
    for (const n of nodes.filter((x) => x.cls === 'UITabBarButton')) {
      lines.push(`      ${n.cls}#${n.id} [${n.bounds.join(',')}] text="${n.text}" selected=${Boolean(n.selected)}`);
    }
    return lines.join('\n');
  }

  function executeCommand(rawLine) {
    const trimmed = String(rawLine || '').trim();
    if (!trimmed) return { ok: true, output: '' };
    const parts = trimmed.split(/\s+/);
    const cmd = parts[0].toLowerCase();
    const args = parts.slice(1);

    if (cmd === 'ping') {
      return { ok: true, output: 'pong' };
    }
    if (cmd === 'help') {
      return {
        ok: true,
        output: 'commands: ping, stats, display, nodes, viewtree, tap X Y, tap-text TEXT, appearance dark|light, rotate [portrait|landscape], location LAT LNG, biometrics match|nomatch, bluetooth on|off, push TITLE BODY, sensor steps N, health steps N, shot, reset',
      };
    }
    if (cmd === 'stats' || cmd === 'frames') {
      const st = getState();
      return {
        ok: true,
        output: `engine=wasm32-coregraphics frames=${st.frames} uptime_ms=${st.uptimeMs} wasm_mem=${w.memory.buffer.byteLength} screen=${st.tabName} counter=${st.counter}`,
      };
    }
    if (cmd === 'display') {
      const st = getState();
      return {
        ok: true,
        output: `${st.width}x${st.height} scale=1 orientation=${st.orientation} appearance=${st.appearance}`,
      };
    }
    if (cmd === 'nodes') {
      const nodes = getNodes();
      const lines = nodes.map(
        (n) => `${n.cls} id=${n.id} bounds=[${n.bounds.join(',')}] clickable=${n.clickable} text="${n.text}"`,
      );
      return { ok: true, output: lines.join('\n'), nodes };
    }
    if (cmd === 'viewtree') {
      return { ok: true, output: formatViewTree() };
    }
    if (cmd === 'tap') {
      if (args.length < 2) return { ok: false, output: 'ERR usage: tap X Y' };
      const x = Number(args[0]);
      const y = Number(args[1]);
      if (Number.isNaN(x) || Number.isNaN(y)) return { ok: false, output: 'ERR invalid coordinates' };
      const res = tapAt(x, y);
      return {
        ok: true,
        output: res.hit
          ? `ok tap (${x},${y}) -> ${res.hit.cls}#${res.hit.id} (${res.result})`
          : `ok tap (${x},${y}) -> background`,
      };
    }
    if (cmd === 'tap-text') {
      const query = args.join(' ').trim();
      if (!query) return { ok: false, output: 'ERR usage: tap-text TEXT' };
      const q = query.toLowerCase();
      const nodes = getNodes();
      const match =
        nodes.find((n) => n.clickable && n.text.toLowerCase() === q) ||
        nodes.find((n) => n.clickable && n.text.toLowerCase().includes(q));
      if (!match) return { ok: false, output: `ERR no clickable node matching "${query}"` };
      const cx = Math.round(match.bounds[0] + match.bounds[2] / 2);
      const cy = Math.round(match.bounds[1] + match.bounds[3] / 2);
      const res = tapAt(cx, cy);
      return { ok: true, output: `ok tap-text "${match.text}" at (${cx},${cy}) -> ${res.result}` };
    }
    if (cmd === 'appearance') {
      const mode = (args[0] || '').toLowerCase();
      if (mode !== 'dark' && mode !== 'light') return { ok: false, output: 'ERR usage: appearance dark|light' };
      w.sim_set_appearance(mode === 'dark' ? 1 : 0);
      w.sim_render_frame();
      return { ok: true, output: `ok appearance=${mode}` };
    }
    if (cmd === 'rotate') {
      const target = (args[0] || '').toLowerCase();
      if (target === 'landscape') w.sim_set_landscape(1);
      else if (target === 'portrait') w.sim_set_landscape(0);
      else w.sim_rotate();
      w.sim_render_frame();
      const st = getState();
      return { ok: true, output: `ok orientation=${st.orientation} ${st.width}x${st.height}` };
    }
    if (cmd === 'location') {
      if (args.length < 2) return { ok: false, output: 'ERR usage: location LAT LNG' };
      const lat = Number(args[0]);
      const lng = Number(args[1]);
      if (Number.isNaN(lat) || Number.isNaN(lng)) return { ok: false, output: 'ERR invalid lat/lng' };
      w.sim_set_location(Math.round(lat * 10000), Math.round(lng * 10000));
      w.sim_render_frame();
      return { ok: true, output: `ok location=${lat.toFixed(4)},${lng.toFixed(4)}` };
    }
    if (cmd === 'biometrics') {
      const mode = (args[0] || '').toLowerCase();
      if (mode !== 'match' && mode !== 'nomatch') return { ok: false, output: 'ERR usage: biometrics match|nomatch' };
      w.sim_set_biometrics(mode === 'match' ? 1 : 0);
      w.sim_render_frame();
      return { ok: true, output: `ok biometrics=${mode} status=${getState().biometricsStatus}` };
    }
    if (cmd === 'bluetooth') {
      const mode = (args[0] || '').toLowerCase();
      if (mode !== 'on' && mode !== 'off') return { ok: false, output: 'ERR usage: bluetooth on|off' };
      w.sim_set_bluetooth(mode === 'on' ? 1 : 0);
      w.sim_render_frame();
      return { ok: true, output: `ok bluetooth=${mode}` };
    }
    if (cmd === 'push') {
      if (args.length < 1) return { ok: false, output: 'ERR usage: push TITLE [BODY...]' };
      const title = args[0];
      const body = args.slice(1).join(' ') || 'Simulated APNs notification';
      deliverPush(title, body);
      w.sim_render_frame();
      return { ok: true, output: `ok push title="${title}" body="${body}"` };
    }
    if (cmd === 'sensor') {
      if ((args[0] || '').toLowerCase() !== 'steps' || args.length < 2) {
        return { ok: false, output: 'ERR usage: sensor steps N' };
      }
      const n = parseInt(args[1], 10);
      if (Number.isNaN(n)) return { ok: false, output: 'ERR invalid steps count' };
      w.sim_set_sensor_steps(n);
      w.sim_render_frame();
      return { ok: true, output: `ok sensor.steps=${w.sim_get_sensor_steps()}` };
    }
    if (cmd === 'health') {
      if ((args[0] || '').toLowerCase() !== 'steps' || args.length < 2) {
        return { ok: false, output: 'ERR usage: health steps N' };
      }
      const n = parseInt(args[1], 10);
      if (Number.isNaN(n)) return { ok: false, output: 'ERR invalid steps count' };
      w.sim_set_health_steps(n);
      w.sim_render_frame();
      return { ok: true, output: `ok health.steps=${w.sim_get_health_steps()}` };
    }
    if (cmd === 'shot') {
      const { width, height, png } = capturePng();
      return {
        ok: true,
        output: `ok shot ${width}x${height} png_bytes=${png.byteLength}`,
        shot: { width, height, png },
      };
    }
    if (cmd === 'reset') {
      w.sim_init();
      lastPushTitle = '';
      lastPushBody = '';
      w.sim_render_frame();
      return { ok: true, output: 'ok reset' };
    }

    return { ok: false, output: `ERR unknown command: ${cmd} (try "help")` };
  }

  return {
    getState,
    getNodes,
    tapAt,
    renderFrame,
    capturePng,
    executeCommand,
    wasmExports: w,
  };
}
