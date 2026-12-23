// macho-inspector.js
// 100% client-side (Browser + Node ESM) .ipa / .app.zip ZIP, Info.plist (XML + bplist00),
// and Thin/FAT Mach-O header & load-command inspector.

const textDecoder = new TextDecoder('utf-8');
const textEncoder = new TextEncoder();

// ---- ZIP Reader (supports Stored=0 and Deflate=8) ----

async function inflateRaw(bytes) {
  if (typeof DecompressionStream !== 'undefined') {
    const ds = new DecompressionStream('deflate-raw');
    const writer = ds.writable.getWriter();
    writer.write(bytes);
    writer.close();
    const out = await new Response(ds.readable).arrayBuffer();
    return new Uint8Array(out);
  }
  // Node.js fallback (dynamic import so browsers ignore it)
  if (typeof process !== 'undefined' && process.versions?.node) {
    const zlib = await import('node:zlib');
    return new Uint8Array(zlib.inflateRawSync(bytes));
  }
  throw new Error('Deflate decompression unavailable in this environment');
}

export function parseZipDirectory(u8) {
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  // Find End of Central Directory signature 0x06054b50 from the end
  let eocd = -1;
  const minOffset = Math.max(0, u8.byteLength - 65557);
  for (let i = u8.byteLength - 22; i >= minOffset; i--) {
    if (view.getUint32(i, true) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('Not a valid ZIP / .ipa / .app.zip archive (missing EOCD)');

  const cdEntries = view.getUint16(eocd + 10, true);
  const cdOffset = view.getUint32(eocd + 16, true);
  const entries = [];
  let pos = cdOffset;

  for (let i = 0; i < cdEntries && pos + 46 <= u8.byteLength; i++) {
    if (view.getUint32(pos, true) !== 0x02014b50) break;
    const method = view.getUint16(pos + 10, true);
    const compSize = view.getUint32(pos + 20, true);
    const uncompSize = view.getUint32(pos + 24, true);
    const nameLen = view.getUint16(pos + 28, true);
    const extraLen = view.getUint16(pos + 30, true);
    const commentLen = view.getUint16(pos + 32, true);
    const localOffset = view.getUint32(pos + 42, true);
    const name = textDecoder.decode(u8.subarray(pos + 46, pos + 46 + nameLen));
    entries.push({ name, method, compSize, uncompSize, localOffset });
    pos += 46 + nameLen + extraLen + commentLen;
  }
  return entries;
}

export async function readZipEntry(u8, entry) {
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const lo = entry.localOffset;
  if (view.getUint32(lo, true) !== 0x04034b50) {
    throw new Error(`Invalid local file header for ${entry.name}`);
  }
  const nameLen = view.getUint16(lo + 26, true);
  const extraLen = view.getUint16(lo + 28, true);
  const dataStart = lo + 30 + nameLen + extraLen;
  const slice = u8.subarray(dataStart, dataStart + entry.compSize);
  if (entry.method === 0) return slice;
  if (entry.method === 8) return inflateRaw(slice);
  throw new Error(`Unsupported ZIP compression method ${entry.method} for ${entry.name}`);
}

// ---- Binary Plist (bplist00) Parser ----

export function parseBinaryPlist(u8) {
  if (u8.byteLength < 40) throw new Error('Binary plist too short');
  const magic = textDecoder.decode(u8.subarray(0, 8));
  if (magic !== 'bplist00') throw new Error(`Unsupported binary plist header: ${magic}`);

  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const trailer = u8.byteLength - 32;
  const offsetIntSize = u8[trailer + 6];
  const objectRefSize = u8[trailer + 7];
  const numObjects = Number(view.getBigUint64(trailer + 8, false));
  const topObject = Number(view.getBigUint64(trailer + 16, false));
  const offsetTableOffset = Number(view.getBigUint64(trailer + 24, false));

  function readUIntBE(off, size) {
    let v = 0;
    for (let i = 0; i < size; i++) v = v * 256 + u8[off + i];
    return v;
  }

  const offsets = new Array(numObjects);
  for (let i = 0; i < numObjects; i++) {
    offsets[i] = readUIntBE(offsetTableOffset + i * offsetIntSize, offsetIntSize);
  }

  function readLength(off, info) {
    if (info !== 0x0f) return { len: info, next: off };
    const marker = u8[off];
    if ((marker & 0xf0) !== 0x10) throw new Error('Expected int length in bplist00');
    const byteCount = 1 << (marker & 0x0f);
    return { len: readUIntBE(off + 1, byteCount), next: off + 1 + byteCount };
  }

  function parseObject(idx, depth = 0) {
    if (depth > 64) return null;
    const off = offsets[idx];
    const marker = u8[off];
    const type = (marker & 0xf0) >> 4;
    const info = marker & 0x0f;

    if (type === 0x0) {
      if (info === 0x00) return null;
      if (info === 0x08) return false;
      if (info === 0x09) return true;
      return null;
    }
    if (type === 0x1) {
      const byteCount = 1 << info;
      if (byteCount === 8) return Number(view.getBigInt64(off + 1, false));
      return readUIntBE(off + 1, byteCount);
    }
    if (type === 0x2) {
      const byteCount = 1 << info;
      if (byteCount === 4) return view.getFloat32(off + 1, false);
      if (byteCount === 8) return view.getFloat64(off + 1, false);
      return 0;
    }
    if (type === 0x3) {
      const secs = view.getFloat64(off + 1, false);
      // Apple epoch 2001-01-01
      return new Date(Date.UTC(2001, 0, 1) + secs * 1000).toISOString();
    }
    if (type === 0x4) {
      const { len, next } = readLength(off + 1, info);
      return `<data ${len}B>`;
    }
    if (type === 0x5) {
      const { len, next } = readLength(off + 1, info);
      return textDecoder.decode(u8.subarray(next, next + len));
    }
    if (type === 0x6) {
      const { len, next } = readLength(off + 1, info);
      let s = '';
      for (let i = 0; i < len; i++) {
        s += String.fromCharCode(view.getUint16(next + i * 2, false));
      }
      return s;
    }
    if (type === 0x8) {
      return readUIntBE(off + 1, info + 1);
    }
    if (type === 0xa) {
      const { len, next } = readLength(off + 1, info);
      const arr = [];
      for (let i = 0; i < len; i++) {
        const ref = readUIntBE(next + i * objectRefSize, objectRefSize);
        arr.push(parseObject(ref, depth + 1));
      }
      return arr;
    }
    if (type === 0xd) {
      const { len, next } = readLength(off + 1, info);
      const obj = {};
      for (let i = 0; i < len; i++) {
        const kRef = readUIntBE(next + i * objectRefSize, objectRefSize);
        const vRef = readUIntBE(next + (len + i) * objectRefSize, objectRefSize);
        const k = parseObject(kRef, depth + 1);
        const v = parseObject(vRef, depth + 1);
        obj[String(k)] = v;
      }
      return obj;
    }
    return null;
  }

  return parseObject(topObject);
}

// ---- XML Plist Parser (pure JS, no DOMParser needed) ----

function decodeXmlEntities(s) {
  return s
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, '&');
}

export function parseXmlPlist(xmlText) {
  // Tokenize tags and text
  const tokens = [];
  const re = /<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<!DOCTYPE[\s\S]*?>|<\/?([a-zA-Z0-9_-]+)(?:\s[^>]*)?\/?>|([^<]+)/g;
  let m;
  while ((m = re.exec(xmlText)) !== null) {
    const raw = m[0];
    if (raw.startsWith('<!--') || raw.startsWith('<?') || raw.startsWith('<!DOCTYPE')) continue;
    if (raw.startsWith('</')) {
      tokens.push({ kind: 'close', tag: m[1] });
    } else if (raw.startsWith('<')) {
      tokens.push({ kind: raw.endsWith('/>') ? 'self' : 'open', tag: m[1] });
    } else if (raw.trim().length > 0) {
      tokens.push({ kind: 'text', value: decodeXmlEntities(raw.trim()) });
    }
  }

  let idx = 0;
  function readValue() {
    while (idx < tokens.length) {
      const t = tokens[idx++];
      if (t.kind === 'self') {
        if (t.tag === 'true') return true;
        if (t.tag === 'false') return false;
        if (t.tag === 'dict') return {};
        if (t.tag === 'array') return [];
        if (t.tag === 'string') return '';
        continue;
      }
      if (t.kind === 'open') {
        if (t.tag === 'plist') return readValue();
        if (t.tag === 'dict') {
          const obj = {};
          while (idx < tokens.length) {
            const next = tokens[idx];
            if (next.kind === 'close' && next.tag === 'dict') { idx++; break; }
            if (next.kind === 'open' && next.tag === 'key') {
              idx++;
              let key = '';
              if (tokens[idx]?.kind === 'text') key = tokens[idx++].value;
              if (tokens[idx]?.kind === 'close' && tokens[idx].tag === 'key') idx++;
              obj[key] = readValue();
            } else {
              idx++;
            }
          }
          return obj;
        }
        if (t.tag === 'array') {
          const arr = [];
          while (idx < tokens.length) {
            const next = tokens[idx];
            if (next.kind === 'close' && next.tag === 'array') { idx++; break; }
            arr.push(readValue());
          }
          return arr;
        }
        if (t.tag === 'string' || t.tag === 'date' || t.tag === 'data') {
          let val = '';
          if (tokens[idx]?.kind === 'text') val = tokens[idx++].value;
          if (tokens[idx]?.kind === 'close' && tokens[idx].tag === t.tag) idx++;
          return t.tag === 'data' ? `<data base64:${val.length}>` : val;
        }
        if (t.tag === 'integer') {
          let val = '0';
          if (tokens[idx]?.kind === 'text') val = tokens[idx++].value;
          if (tokens[idx]?.kind === 'close' && tokens[idx].tag === 'integer') idx++;
          return parseInt(val, 10);
        }
        if (t.tag === 'real') {
          let val = '0';
          if (tokens[idx]?.kind === 'text') val = tokens[idx++].value;
          if (tokens[idx]?.kind === 'close' && tokens[idx].tag === 'real') idx++;
          return parseFloat(val);
        }
      }
    }
    return null;
  }

  return readValue();
}

export function parsePlist(u8) {
  if (u8.byteLength >= 8 && textDecoder.decode(u8.subarray(0, 8)) === 'bplist00') {
    return { format: 'bplist00', data: parseBinaryPlist(u8) };
  }
  const text = textDecoder.decode(u8);
  return { format: 'xml', data: parseXmlPlist(text) };
}

// ---- Mach-O Parser (Thin 32/64 & FAT/Universal) ----

const CPU_TYPE_X86_64 = 0x01000007;
const CPU_TYPE_ARM = 0x0000000c;
const CPU_TYPE_ARM64 = 0x0100000c;

const PLATFORM_NAMES = {
  1: 'PLATFORM_MACOS',
  2: 'PLATFORM_IOS',
  3: 'PLATFORM_TVOS',
  4: 'PLATFORM_WATCHOS',
  5: 'PLATFORM_BRIDGEOS',
  6: 'PLATFORM_MACCATALYST',
  7: 'PLATFORM_IOSSIMULATOR',
  8: 'PLATFORM_TVOSSIMULATOR',
  9: 'PLATFORM_WATCHOSSIMULATOR',
  11: 'PLATFORM_VISIONOS',
  12: 'PLATFORM_VISIONOSSIMULATOR',
};

function cpuName(cputype, cpusubtype) {
  const sub = cpusubtype & 0x00ffffff;
  if (cputype === CPU_TYPE_ARM64) return sub === 2 ? 'arm64e' : 'arm64';
  if (cputype === CPU_TYPE_X86_64) return 'x86_64';
  if (cputype === CPU_TYPE_ARM) return 'armv7';
  return `cpu(0x${(cputype >>> 0).toString(16)})`;
}

function decodeVersion(v) {
  const major = (v >>> 16) & 0xffff;
  const minor = (v >>> 8) & 0xff;
  const patch = v & 0xff;
  return patch ? `${major}.${minor}.${patch}` : `${major}.${minor}`;
}

function readCString(u8, start, maxLen) {
  let end = start;
  const limit = Math.min(u8.byteLength, start + maxLen);
  while (end < limit && u8[end] !== 0) end++;
  return textDecoder.decode(u8.subarray(start, end));
}

function parseMachOSlice(u8, sliceOffset, sliceSize) {
  const view = new DataView(u8.buffer, u8.byteOffset + sliceOffset, sliceSize);
  if (sliceSize < 28) throw new Error('Mach-O slice truncated');
  const magic = view.getUint32(0, false); // inspect big-endian raw magic bytes
  let is64 = false;
  let le = true;
  if (magic === 0xcffaedfe) { is64 = true; le = true; }        // MH_MAGIC_64 little-endian
  else if (magic === 0xfeedfacf) { is64 = true; le = false; }  // MH_MAGIC_64 big-endian
  else if (magic === 0xcefaedfe) { is64 = false; le = true; }  // MH_MAGIC little-endian
  else if (magic === 0xfeedface) { is64 = false; le = false; } // MH_MAGIC big-endian
  else throw new Error(`Unknown Mach-O magic 0x${magic.toString(16)}`);

  const cputype = view.getUint32(4, le);
  const cpusubtype = view.getUint32(8, le);
  const filetype = view.getUint32(12, le);
  const ncmds = view.getUint32(16, le);
  const sizeofcmds = view.getUint32(20, le);
  const headerSize = is64 ? 32 : 28;

  let platform = 'UNKNOWN';
  let platformId = 0;
  let minos = null;
  let sdk = null;
  let cryptid = 0;
  let hasEncryptionInfo = false;
  let hasCodeSignature = false;
  const dylibs = [];

  let off = headerSize;
  const cmdLimit = Math.min(sliceSize, headerSize + sizeofcmds);

  for (let i = 0; i < ncmds && off + 8 <= cmdLimit; i++) {
    const cmd = view.getUint32(off, le);
    const cmdsize = view.getUint32(off + 4, le);
    if (cmdsize < 8 || off + cmdsize > sliceSize) break;

    if (cmd === 0x32 && cmdsize >= 24) { // LC_BUILD_VERSION
      platformId = view.getUint32(off + 8, le);
      platform = PLATFORM_NAMES[platformId] || `PLATFORM_${platformId}`;
      minos = decodeVersion(view.getUint32(off + 12, le));
      sdk = decodeVersion(view.getUint32(off + 16, le));
    } else if (cmd === 0x25 && cmdsize >= 16) { // LC_VERSION_MIN_IPHONEOS
      if (platform === 'UNKNOWN') {
        platformId = 2;
        platform = 'PLATFORM_IOS';
      }
      minos = decodeVersion(view.getUint32(off + 8, le));
      sdk = decodeVersion(view.getUint32(off + 12, le));
    } else if ((cmd === 0x21 || cmd === 0x2c) && cmdsize >= 20) {
      // LC_ENCRYPTION_INFO (0x21) / LC_ENCRYPTION_INFO_64 (0x2c)
      hasEncryptionInfo = true;
      cryptid = view.getUint32(off + 16, le);
    } else if (cmd === 0x1d) { // LC_CODE_SIGNATURE
      hasCodeSignature = true;
    } else if ((cmd === 0x0c || cmd === 0x80000018) && cmdsize >= 24) {
      // LC_LOAD_DYLIB / LC_LOAD_WEAK_DYLIB
      const nameOff = view.getUint32(off + 8, le);
      if (nameOff < cmdsize) {
        const dylibPath = readCString(u8, sliceOffset + off + nameOff, cmdsize - nameOff);
        dylibs.push(dylibPath);
      }
    }
    off += cmdsize;
  }

  return {
    bits: is64 ? 64 : 32,
    arch: cpuName(cputype, cpusubtype),
    filetype,
    platform,
    platformId,
    minos,
    sdk,
    hasEncryptionInfo,
    cryptid,
    fairPlayEncrypted: cryptid !== 0,
    hasCodeSignature,
    dylibs,
  };
}

export function parseMachO(u8) {
  if (u8.byteLength < 8) throw new Error('Binary too small to be Mach-O');
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength);
  const magicBE = view.getUint32(0, false);

  if (magicBE === 0xcafebabe || magicBE === 0xcafebabf) {
    // FAT / Universal binary (always big-endian header)
    const isFat64 = magicBE === 0xcafebabf;
    const nfat = view.getUint32(4, false);
    const slices = [];
    const entrySize = isFat64 ? 32 : 20;
    for (let i = 0; i < nfat; i++) {
      const base = 8 + i * entrySize;
      const offset = isFat64 ? Number(view.getBigUint64(base + 8, false)) : view.getUint32(base + 8, false);
      const size = isFat64 ? Number(view.getBigUint64(base + 16, false)) : view.getUint32(base + 12, false);
      if (offset + size <= u8.byteLength) {
        slices.push(parseMachOSlice(u8, offset, size));
      }
    }
    return { container: 'FAT', sliceCount: slices.length, slices };
  }

  return {
    container: 'THIN',
    sliceCount: 1,
    slices: [parseMachOSlice(u8, 0, u8.byteLength)],
  };
}

// ---- Full Artifact Inspector (.ipa / .app.zip / WASM bundle) ----

export async function inspectArchive(u8, filename = 'artifact.ipa') {
  const entries = parseZipDirectory(u8);
  const entryNames = entries.map((e) => e.name);

  // Locate Info.plist inside Payload/*.app/Info.plist or *.app/Info.plist
  const plistEntry = entries.find((e) => /(^|\/)[^/]+\.app\/Info\.plist$/.test(e.name));
  const wasmEntry = entries.find((e) => /\.wasm$/i.test(e.name));

  let plist = null;
  let plistFormat = null;
  let appDir = null;

  if (plistEntry) {
    appDir = plistEntry.name.slice(0, plistEntry.name.length - 'Info.plist'.length);
    const plistBytes = await readZipEntry(u8, plistEntry);
    const parsed = parsePlist(plistBytes);
    plist = parsed.data;
    plistFormat = parsed.format;
  }

  let macho = null;
  let executablePath = null;
  if (appDir && plist?.CFBundleExecutable) {
    executablePath = `${appDir}${plist.CFBundleExecutable}`;
    const execEntry = entries.find((e) => e.name === executablePath);
    if (execEntry) {
      const execBytes = await readZipEntry(u8, execEntry);
      // Only parse as Mach-O if not a WASM file
      if (!(execBytes[0] === 0x00 && execBytes[1] === 0x61 && execBytes[2] === 0x73 && execBytes[3] === 0x6d)) {
        macho = parseMachO(execBytes);
      }
    }
  }

  // Classify execution strategy
  let classification = 'UNKNOWN';
  let browserRunnable = false;
  let summary = '';
  let recommendedTarget = '';

  if (wasmEntry) {
    classification = 'WASM_BROWSER_NATIVE';
    browserRunnable = true;
    summary = `Contains WebAssembly module (${wasmEntry.name}). Runs 100% locally in the browser WASM UIKit runtime without macOS.`;
    recommendedTarget = 'local-browser-wasm';
  } else if (macho) {
    const anyEncrypted = macho.slices.some((s) => s.fairPlayEncrypted);
    const anySimulator = macho.slices.some((s) => s.platform === 'PLATFORM_IOSSIMULATOR');
    const anyIosDevice = macho.slices.some((s) => s.platform === 'PLATFORM_IOS');
    const arches = macho.slices.map((s) => s.arch).join(', ');

    if (anyEncrypted) {
      classification = 'FAIRPLAY_ENCRYPTED_IPA';
      browserRunnable = false;
      summary = `FairPlay DRM encrypted (cryptid=1, ${arches}). Cannot execute in browser or simulator; requires unencrypted developer/ad-hoc build.`;
      recommendedTarget = 'blocked-fairplay-drm';
    } else if (anySimulator) {
      classification = 'UNENCRYPTED_IOS_SIMULATOR_APP';
      browserRunnable = false;
      summary = `Unencrypted iOS Simulator Mach-O (${arches}, PLATFORM_IOSSIMULATOR). Cannot execute native Darwin Mach-O/dyld_shared_cache inside browser WASM; bridge via remote macOS apksim beam worker.`;
      recommendedTarget = 'remote-macos-beam-simulator';
    } else if (anyIosDevice) {
      classification = 'UNENCRYPTED_IOS_ARM64_IPA';
      browserRunnable = false;
      summary = `Unencrypted iOS Device Mach-O (${arches}, PLATFORM_IOS, cryptid=0). Requires Apple Silicon macOS Darwin/dyld runtime (local apksim or remote macOS beam worker); cannot execute unmodified ARM64 Mach-O inside browser WASM.`;
      recommendedTarget = 'remote-macos-beam-arm64';
    } else {
      classification = 'OTHER_MACHO_BUNDLE';
      browserRunnable = false;
      summary = `Mach-O bundle (${arches}, ${macho.slices.map((s) => s.platform).join(', ')}).`;
      recommendedTarget = 'remote-macos-beam';
    }
  } else {
    summary = 'Archive parsed, but no Mach-O executable or WASM module was found.';
    recommendedTarget = 'inspect-only';
  }

  return {
    filename,
    archiveSizeBytes: u8.byteLength,
    entryCount: entries.length,
    entries: entryNames.slice(0, 64),
    plistFormat,
    plist,
    executablePath,
    wasmModule: wasmEntry ? wasmEntry.name : null,
    macho,
    classification,
    browserRunnable,
    recommendedTarget,
    summary,
  };
}

// ---- Synthetic Test/Demo Artifact Generators (Real ZIP + Real Mach-O + Real Plist) ----

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ 0xffffffff) >>> 0;
}

export function buildStoredZip(files) {
  // files: [{ name: string, data: Uint8Array }]
  const localParts = [];
  const cdParts = [];
  let offset = 0;

  for (const f of files) {
    const nameBytes = textEncoder.encode(f.name);
    const data = f.data;
    const crc = crc32(data);

    const lh = new Uint8Array(30 + nameBytes.length);
    const lhv = new DataView(lh.buffer);
    lhv.setUint32(0, 0x04034b50, true);
    lhv.setUint16(4, 20, true);
    lhv.setUint16(8, 0, true); // stored
    lhv.setUint32(14, crc, true);
    lhv.setUint32(18, data.length, true);
    lhv.setUint32(22, data.length, true);
    lhv.setUint16(26, nameBytes.length, true);
    lh.set(nameBytes, 30);

    localParts.push(lh, data);

    const cd = new Uint8Array(46 + nameBytes.length);
    const cdv = new DataView(cd.buffer);
    cdv.setUint32(0, 0x02014b50, true);
    cdv.setUint16(4, 20, true);
    cdv.setUint16(6, 20, true);
    cdv.setUint16(10, 0, true);
    cdv.setUint32(16, crc, true);
    cdv.setUint32(20, data.length, true);
    cdv.setUint32(24, data.length, true);
    cdv.setUint16(28, nameBytes.length, true);
    cdv.setUint32(42, offset, true);
    cd.set(nameBytes, 46);
    cdParts.push(cd);

    offset += lh.length + data.length;
  }

  const cdOffset = offset;
  let cdSize = 0;
  for (const p of cdParts) cdSize += p.length;

  const eocd = new Uint8Array(22);
  const ev = new DataView(eocd.buffer);
  ev.setUint32(0, 0x06054b50, true);
  ev.setUint16(8, files.length, true);
  ev.setUint16(10, files.length, true);
  ev.setUint32(12, cdSize, true);
  ev.setUint32(16, cdOffset, true);

  const total = cdOffset + cdSize + eocd.length;
  const out = new Uint8Array(total);
  let p = 0;
  for (const part of [...localParts, ...cdParts, eocd]) {
    out.set(part, p);
    p += part.length;
  }
  return out;
}

export function buildBinaryPlistDict(dict) {
  // Encodes a flat { string: string | boolean | number } dictionary as real bplist00
  const keys = Object.keys(dict);
  const objects = [];
  const keyRefs = [];
  const valRefs = [];

  // Placeholder for root dict at index 0
  objects.push(null);

  function encodeAsciiString(s) {
    const bytes = textEncoder.encode(s);
    if (bytes.length < 15) {
      const b = new Uint8Array(1 + bytes.length);
      b[0] = 0x50 | bytes.length;
      b.set(bytes, 1);
      return b;
    }
    const b = new Uint8Array(3 + bytes.length);
    b[0] = 0x5f;
    b[1] = 0x10; // 1-byte int length
    b[2] = bytes.length;
    b.set(bytes, 3);
    return b;
  }

  for (const k of keys) {
    keyRefs.push(objects.length);
    objects.push(encodeAsciiString(k));
    const v = dict[k];
    valRefs.push(objects.length);
    if (typeof v === 'boolean') {
      objects.push(new Uint8Array([v ? 0x09 : 0x08]));
    } else {
      objects.push(encodeAsciiString(String(v)));
    }
  }

  // Build root dict object (objectRefSize = 1 since < 256 objects)
  const dictObj = new Uint8Array(1 + keys.length * 2);
  dictObj[0] = 0xd0 | keys.length;
  for (let i = 0; i < keys.length; i++) dictObj[1 + i] = keyRefs[i];
  for (let i = 0; i < keys.length; i++) dictObj[1 + keys.length + i] = valRefs[i];
  objects[0] = dictObj;

  const header = textEncoder.encode('bplist00');
  const offsets = [];
  let cursor = header.length;
  for (const obj of objects) {
    offsets.push(cursor);
    cursor += obj.length;
  }
  const offsetTableOffset = cursor;
  const offsetIntSize = 2; // uint16 offsets
  const offsetTable = new Uint8Array(objects.length * offsetIntSize);
  const otv = new DataView(offsetTable.buffer);
  for (let i = 0; i < objects.length; i++) otv.setUint16(i * 2, offsets[i], false);

  const trailer = new Uint8Array(32);
  const tv = new DataView(trailer.buffer);
  trailer[6] = offsetIntSize;
  trailer[7] = 1; // objectRefSize
  tv.setBigUint64(8, BigInt(objects.length), false);
  tv.setBigUint64(16, 0n, false);
  tv.setBigUint64(24, BigInt(offsetTableOffset), false);

  const out = new Uint8Array(offsetTableOffset + offsetTable.length + 32);
  out.set(header, 0);
  let p = header.length;
  for (const obj of objects) { out.set(obj, p); p += obj.length; }
  out.set(offsetTable, p); p += offsetTable.length;
  out.set(trailer, p);
  return out;
}

export function buildSyntheticMachOSlice({
  cputype = CPU_TYPE_ARM64,
  cpusubtype = 0,
  platformId = 2, // 2=PLATFORM_IOS, 7=PLATFORM_IOSSIMULATOR
  minos = (17 << 16) | (0 << 8),
  sdk = (18 << 16) | (2 << 8),
  cryptid = 0,
  dylibs = [
    '/System/Library/Frameworks/UIKit.framework/UIKit',
    '/System/Library/Frameworks/Foundation.framework/Foundation',
    '/usr/lib/libobjc.A.dylib',
  ],
}) {
  const cmds = [];

  // LC_BUILD_VERSION (24 bytes)
  const bv = new Uint8Array(24);
  const bvv = new DataView(bv.buffer);
  bvv.setUint32(0, 0x32, true);
  bvv.setUint32(4, 24, true);
  bvv.setUint32(8, platformId, true);
  bvv.setUint32(12, minos, true);
  bvv.setUint32(16, sdk, true);
  bvv.setUint32(20, 0, true);
  cmds.push(bv);

  // LC_ENCRYPTION_INFO_64 (24 bytes)
  const enc = new Uint8Array(24);
  const env = new DataView(enc.buffer);
  env.setUint32(0, 0x2c, true);
  env.setUint32(4, 24, true);
  env.setUint32(8, 0x4000, true);
  env.setUint32(12, 0x10000, true);
  env.setUint32(16, cryptid, true);
  env.setUint32(20, 0, true);
  cmds.push(enc);

  // LC_LOAD_DYLIB for each framework
  for (const d of dylibs) {
    const nb = textEncoder.encode(d + '\0');
    const size = Math.ceil((24 + nb.length) / 8) * 8;
    const dl = new Uint8Array(size);
    const dlv = new DataView(dl.buffer);
    dlv.setUint32(0, 0x0c, true);
    dlv.setUint32(4, size, true);
    dlv.setUint32(8, 24, true); // name offset
    dl.set(nb, 24);
    cmds.push(dl);
  }

  // LC_CODE_SIGNATURE (16 bytes)
  const cs = new Uint8Array(16);
  const csv = new DataView(cs.buffer);
  csv.setUint32(0, 0x1d, true);
  csv.setUint32(4, 16, true);
  cmds.push(cs);

  const sizeofcmds = cmds.reduce((acc, c) => acc + c.length, 0);
  const out = new Uint8Array(32 + sizeofcmds);
  const hv = new DataView(out.buffer);
  hv.setUint32(0, 0xfeedfacf, true); // MH_MAGIC_64 little-endian
  hv.setUint32(4, cputype, true);
  hv.setUint32(8, cpusubtype, true);
  hv.setUint32(12, 2, true); // MH_EXECUTE
  hv.setUint32(16, cmds.length, true);
  hv.setUint32(20, sizeofcmds, true);
  hv.setUint32(24, 0x00200085, true); // flags
  let p = 32;
  for (const c of cmds) { out.set(c, p); p += c.length; }
  return out;
}

export function buildFatMachO(slicesWithCpu) {
  // slicesWithCpu: [{ cputype, cpusubtype, bytes }]
  const headerSize = 8 + slicesWithCpu.length * 20;
  let offset = Math.ceil(headerSize / 16) * 16;
  const entries = slicesWithCpu.map((s) => {
    const off = offset;
    offset += Math.ceil(s.bytes.length / 16) * 16;
    return { ...s, offset: off };
  });
  const out = new Uint8Array(offset);
  const v = new DataView(out.buffer);
  v.setUint32(0, 0xcafebabe, false); // FAT_MAGIC BE
  v.setUint32(4, entries.length, false);
  entries.forEach((e, i) => {
    const base = 8 + i * 20;
    v.setUint32(base, e.cputype, false);
    v.setUint32(base + 4, e.cpusubtype, false);
    v.setUint32(base + 8, e.offset, false);
    v.setUint32(base + 12, e.bytes.length, false);
    v.setUint32(base + 16, 4, false);
    out.set(e.bytes, e.offset);
  });
  return out;
}

export function buildSyntheticArtifact(kind) {
  if (kind === 'ipa-arm64-unencrypted') {
    const plist = buildBinaryPlistDict({
      CFBundleIdentifier: 'dev.example.sampleapp',
      CFBundleName: 'SampleApp',
      CFBundleExecutable: 'SampleApp',
      CFBundleShortVersionString: '1.4.0',
      MinimumOSVersion: '17.0',
      LSRequiresIPhoneOS: true,
    });
    const macho = buildSyntheticMachOSlice({ cputype: CPU_TYPE_ARM64, platformId: 2, cryptid: 0 });
    return {
      filename: 'SampleApp-arm64-dev.ipa',
      bytes: buildStoredZip([
        { name: 'Payload/SampleApp.app/Info.plist', data: plist },
        { name: 'Payload/SampleApp.app/SampleApp', data: macho },
      ]),
    };
  }
  if (kind === 'app-simulator-fat') {
    const xml = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.example.simdemo</string>
  <key>CFBundleName</key><string>SimDemo</string>
  <key>CFBundleExecutable</key><string>SimDemo</string>
  <key>CFBundleShortVersionString</key><string>2.0.1</string>
  <key>MinimumOSVersion</key><string>17.0</string>
  <key>DTPlatformName</key><string>iphonesimulator</string>
</dict></plist>`;
    const arm64Slice = buildSyntheticMachOSlice({ cputype: CPU_TYPE_ARM64, platformId: 7, cryptid: 0 });
    const x64Slice = buildSyntheticMachOSlice({ cputype: CPU_TYPE_X86_64, platformId: 7, cryptid: 0 });
    const fat = buildFatMachO([
      { cputype: CPU_TYPE_ARM64, cpusubtype: 0, bytes: arm64Slice },
      { cputype: CPU_TYPE_X86_64, cpusubtype: 3, bytes: x64Slice },
    ]);
    return {
      filename: 'SimDemo-iphonesimulator.app.zip',
      bytes: buildStoredZip([
        { name: 'SimDemo.app/Info.plist', data: textEncoder.encode(xml) },
        { name: 'SimDemo.app/SimDemo', data: fat },
      ]),
    };
  }
  if (kind === 'ipa-encrypted') {
    const plist = buildBinaryPlistDict({
      CFBundleIdentifier: 'dev.example.storeapp',
      CFBundleName: 'StoreApp',
      CFBundleExecutable: 'StoreApp',
      CFBundleShortVersionString: '3.2.0',
      MinimumOSVersion: '16.4',
    });
    const macho = buildSyntheticMachOSlice({ cputype: CPU_TYPE_ARM64, platformId: 2, cryptid: 1 });
    return {
      filename: 'StoreApp-appstore-encrypted.ipa',
      bytes: buildStoredZip([
        { name: 'Payload/StoreApp.app/Info.plist', data: plist },
        { name: 'Payload/StoreApp.app/StoreApp', data: macho },
      ]),
    };
  }
  // wasm-bundle
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.apksim.wasmkit.demo</string>
  <key>CFBundleName</key><string>WasmUIKitDemo</string>
  <key>CFBundleExecutable</key><string>WasmUIKitDemo.wasm</string>
  <key>MinimumOSVersion</key><string>17.0</string>
  <key>APKSIMRuntime</key><string>wasm32-coregraphics</string>
</dict></plist>`;
  const wasmMagic = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]);
  return {
    filename: 'WasmUIKitDemo.app.zip',
    bytes: buildStoredZip([
      { name: 'WasmUIKitDemo.app/Info.plist', data: textEncoder.encode(xml) },
      { name: 'WasmUIKitDemo.app/WasmUIKitDemo.wasm', data: wasmMagic },
    ]),
  };
}
