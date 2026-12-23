// app.js - Browser frontend controller for apksim iOS Browser Simulator Prototype
import { createSimEngine } from '/sim-engine.js';
import { inspectArchive, buildSyntheticArtifact } from '/macho-inspector.js';

const simCanvas = document.getElementById('sim-canvas');
const overlayCanvas = document.getElementById('overlay-canvas');
const ctx = simCanvas.getContext('2d');
const octx = overlayCanvas.getContext('2d');

const displayMeta = document.getElementById('display-meta');
const consoleLog = document.getElementById('console-log');
const consoleForm = document.getElementById('console-form');
const consoleInput = document.getElementById('console-input');
const inspectorResult = document.getElementById('inspector-result');
const dropzone = document.getElementById('dropzone');
const fileInput = document.getElementById('file-input');
const beamBadge = document.getElementById('beam-badge');

const shotPreview = document.getElementById('shot-preview');
const shotImg = document.getElementById('shot-img');
const shotLabel = document.getElementById('shot-preview-label');
const shotLink = document.getElementById('shot-download-link');

let engine = null;
let inspectNodes = false;
let framesThisSec = 0;
let currentFps = 0;
let lastFpsAt = performance.now();

function appendLog(line) {
  consoleLog.textContent += (consoleLog.textContent ? '\n' : '') + line;
  consoleLog.scrollTop = consoleLog.scrollHeight;
}

function drawFrame() {
  if (!engine) return;
  const { width, height, pixels } = engine.renderFrame();
  if (simCanvas.width !== width || simCanvas.height !== height) {
    simCanvas.width = width;
    simCanvas.height = height;
    overlayCanvas.width = width;
    overlayCanvas.height = height;
  }
  const imgData = new ImageData(new Uint8ClampedArray(pixels), width, height);
  ctx.putImageData(imgData, 0, 0);

  octx.clearRect(0, 0, width, height);
  if (inspectNodes) {
    for (const n of engine.getNodes()) {
      const [x, y, w, h] = n.bounds;
      octx.strokeStyle = n.clickable ? '#30d158' : '#ff9f0a';
      octx.lineWidth = 1.5;
      octx.strokeRect(x + 0.5, y + 0.5, w - 1, h - 1);
      octx.fillStyle = 'rgba(0,0,0,0.72)';
      octx.fillRect(x, Math.max(0, y - 14), Math.min(w, 160), 14);
      octx.fillStyle = '#fff';
      octx.font = '10px ui-monospace, monospace';
      octx.fillText(`${n.cls}#${n.id}`, x + 3, Math.max(10, y - 3));
    }
  }

  framesThisSec++;
  const now = performance.now();
  if (now - lastFpsAt >= 500) {
    currentFps = Math.round((framesThisSec * 1000) / (now - lastFpsAt));
    framesThisSec = 0;
    lastFpsAt = now;
    const st = engine.getState();
    displayMeta.textContent = `${st.width}x${st.height} · ${st.orientation} · ${st.appearance} · ${currentFps} fps`;
  }
}

function startLoop() {
  function tick() {
    drawFrame();
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
}

function runConsoleCommand(cmd) {
  if (!engine) return;
  appendLog(`$ ${cmd}`);
  const res = engine.executeCommand(cmd);
  if (res.output) appendLog(res.output);
  if (res.shot) {
    const blob = new Blob([res.shot.png], { type: 'image/png' });
    const url = URL.createObjectURL(blob);
    shotImg.src = url;
    shotLink.href = url;
    shotLabel.textContent = `Captured ${res.shot.width}x${res.shot.height} (${res.shot.png.byteLength} bytes)`;
    shotPreview.hidden = false;
  }
  drawFrame();
}

// Canvas pointer -> WASM simulator tap
simCanvas.addEventListener('pointerdown', (e) => {
  if (!engine) return;
  const rect = simCanvas.getBoundingClientRect();
  const x = Math.round(((e.clientX - rect.left) / rect.width) * simCanvas.width);
  const y = Math.round(((e.clientY - rect.top) / rect.height) * simCanvas.height);
  runConsoleCommand(`tap ${x} ${y}`);
});

consoleForm.addEventListener('submit', (e) => {
  e.preventDefault();
  const val = consoleInput.value.trim();
  if (!val) return;
  runConsoleCommand(val);
  consoleInput.value = '';
});

document.getElementById('quick-chips').addEventListener('click', (e) => {
  const btn = e.target.closest('button[data-cmd]');
  if (!btn) return;
  runConsoleCommand(btn.dataset.cmd);
});

document.getElementById('btn-appearance').addEventListener('click', () => {
  if (!engine) return;
  const next = engine.getState().appearance === 'dark' ? 'light' : 'dark';
  runConsoleCommand(`appearance ${next}`);
});

document.getElementById('btn-rotate').addEventListener('click', () => runConsoleCommand('rotate'));
document.getElementById('btn-shot').addEventListener('click', () => runConsoleCommand('shot'));
document.getElementById('btn-inspect-nodes').addEventListener('click', (e) => {
  inspectNodes = !inspectNodes;
  e.currentTarget.classList.toggle('active', inspectNodes);
  drawFrame();
});

// ---- Inspector rendering ----

function esc(s) {
  return String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
}

function renderInspection(report) {
  const cls =
    report.browserRunnable ? 'verdict-ok' :
    report.classification === 'FAIRPLAY_ENCRYPTED_IPA' ? 'verdict-err' : 'verdict-warn';

  const plistRows = report.plist
    ? Object.entries(report.plist)
        .slice(0, 12)
        .map(([k, v]) => `<div><strong>${esc(k)}</strong>: ${esc(typeof v === 'object' ? JSON.stringify(v) : v)}</div>`)
        .join('')
    : '<div>No Info.plist found</div>';

  const machoHtml = report.macho
    ? report.macho.slices
        .map(
          (s, i) => `
          <div class="kv-card">
            <h4>Mach-O Slice #${i + 1} (${esc(report.macho.container)})</h4>
            <div><strong>Arch:</strong> ${esc(s.arch)} (${s.bits}-bit)</div>
            <div><strong>Platform:</strong> ${esc(s.platform)}</div>
            <div><strong>MinOS / SDK:</strong> ${esc(s.minos || '?')} / ${esc(s.sdk || '?')}</div>
            <div><strong>FairPlay cryptid:</strong> ${s.cryptid} (${s.fairPlayEncrypted ? 'ENCRYPTED' : 'unencrypted'})</div>
            <div><strong>Code Signature:</strong> ${s.hasCodeSignature ? 'present' : 'absent'}</div>
            <div><strong>Linked Dylibs (${s.dylibs.length}):</strong> ${esc(s.dylibs.map((d) => d.split('/').pop()).join(', '))}</div>
          </div>`,
        )
        .join('')
    : report.wasmModule
      ? `<div class="kv-card"><h4>WebAssembly Module</h4><div><strong>Entry:</strong> ${esc(report.wasmModule)}</div><div><strong>Execution:</strong> Browser-native wasm32 UIKit sandbox</div></div>`
      : '';

  inspectorResult.innerHTML = `
    <div class="verdict ${cls}">
      <div><strong>${esc(report.classification)}</strong> — ${esc(report.filename)} (${report.archiveSizeBytes} bytes, ${report.entryCount} ZIP entries)</div>
      <div style="margin-top:4px;font-weight:400">${esc(report.summary)}</div>
      <div style="margin-top:4px;font-family:var(--mono);font-size:11px">Recommended target: ${esc(report.recommendedTarget)}</div>
    </div>
    <div class="kv-grid">
      <div class="kv-card">
        <h4>Info.plist (${esc(report.plistFormat || 'none')})</h4>
        ${plistRows}
      </div>
      ${machoHtml}
    </div>
  `;
}

async function handleInspectBytes(u8, filename) {
  try {
    const report = await inspectArchive(u8, filename);
    renderInspection(report);
    appendLog(`# inspected ${filename} -> ${report.classification} (${report.recommendedTarget})`);
  } catch (err) {
    inspectorResult.innerHTML = `<div class="verdict verdict-err">Inspection failed: ${esc(err.message)}</div>`;
  }
}

fileInput.addEventListener('change', async () => {
  const file = fileInput.files?.[0];
  if (!file) return;
  const buf = new Uint8Array(await file.arrayBuffer());
  await handleInspectBytes(buf, file.name);
});

dropzone.addEventListener('dragover', (e) => {
  e.preventDefault();
  dropzone.classList.add('dragover');
});
dropzone.addEventListener('dragleave', () => dropzone.classList.remove('dragover'));
dropzone.addEventListener('drop', async (e) => {
  e.preventDefault();
  dropzone.classList.remove('dragover');
  const file = e.dataTransfer?.files?.[0];
  if (!file) return;
  const buf = new Uint8Array(await file.arrayBuffer());
  await handleInspectBytes(buf, file.name);
});

dropzone.addEventListener('click', async (e) => {
  const btn = e.target.closest('button[data-sample]');
  if (!btn) return;
  const sample = buildSyntheticArtifact(btn.dataset.sample);
  await handleInspectBytes(sample.bytes, sample.filename);
});

// ---- Boot WASM engine ----
async function boot() {
  const resp = await fetch('/ios_uikit_runtime.wasm');
  if (!resp.ok) throw new Error(`Failed to fetch wasm: HTTP ${resp.status}`);
  const bytes = await resp.arrayBuffer();
  engine = await createSimEngine(bytes);

  // Check optional remote macOS beam bridge status
  try {
    const beam = await fetch('/api/beam/status').then((r) => r.json());
    beamBadge.textContent = beam.configured
      ? `Beam Bridge: ${beam.remoteUrl}`
      : 'Beam Bridge: Local WASM Only';
  } catch {
    // static-only deployment without API server
  }

  appendLog('apksim iOS Browser Simulator ready (wasm32 CoreGraphics runtime loaded)');
  runConsoleCommand('display');
  startLoop();

  // Auto-inspect default synthetic sample so the panel immediately shows live output
  const sample = buildSyntheticArtifact('ipa-arm64-unencrypted');
  await handleInspectBytes(sample.bytes, sample.filename);
}

boot().catch((err) => {
  appendLog(`FATAL boot error: ${err.message}`);
});
