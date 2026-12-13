/* MIDI Klavye — tablet/telefon için dokunmatik MIDI klavye ve sampler
 * Bağımlılık yok. iOS Safari, Android Chrome ve masaüstü tarayıcılarda çalışır.
 */
'use strict';

// ------------------------------------------------------------------
// Yardımcılar
// ------------------------------------------------------------------
const $ = (s) => document.querySelector(s);
const NOTE_LETTERS = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const NOTE_SOLFEGE = ['Do', 'Do#', 'Re', 'Re#', 'Mi', 'Fa', 'Fa#', 'Sol', 'Sol#', 'La', 'La#', 'Si'];
const isBlack = (n) => [1, 3, 6, 8, 10].includes(n % 12);
const noteName = (n, style = 'letter') =>
  (style === 'solfege' ? NOTE_SOLFEGE : NOTE_LETTERS)[n % 12] + (Math.floor(n / 12) - 1);
const midiToFreq = (n) => 440 * Math.pow(2, (n - 69) / 12);
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);

// ------------------------------------------------------------------
// Ayarlar (localStorage)
// ------------------------------------------------------------------
const DEFAULTS = {
  instrument: 'synth:piano',
  octave: 4,
  volume: 0.8,
  labels: 'letter',
  keyWidth: 56,
  rows: 1,
  velocityByPos: true,
  midiOut: '',
  midiCh: 1,
  localSound: true,
  midiIn: true,
  pads: null,
};
const settings = Object.assign({}, DEFAULTS, JSON.parse(localStorage.getItem('mk-settings') || '{}'));
const saveSettings = () => localStorage.setItem('mk-settings', JSON.stringify(settings));

// ------------------------------------------------------------------
// IndexedDB — kullanıcı sesleri
// ------------------------------------------------------------------
const DB = {
  db: null,
  open() {
    return new Promise((res, rej) => {
      const r = indexedDB.open('midi-klavye', 1);
      r.onupgradeneeded = () => r.result.createObjectStore('sounds', { keyPath: 'id' });
      r.onsuccess = () => { this.db = r.result; res(); };
      r.onerror = () => rej(r.error);
    });
  },
  tx(mode, fn) {
    return new Promise((res, rej) => {
      const t = this.db.transaction('sounds', mode);
      const store = t.objectStore('sounds');
      const out = fn(store);
      t.oncomplete = () => res(out && out.result !== undefined ? out.result : out);
      t.onerror = () => rej(t.error);
      t.onabort = () => rej(t.error);
    });
  },
  all() { return this.tx('readonly', (s) => s.getAll()); },
  put(rec) { return this.tx('readwrite', (s) => { s.put(rec); }); },
  del(id) { return this.tx('readwrite', (s) => { s.delete(id); }); },
};

// ------------------------------------------------------------------
// Ses motoru
// ------------------------------------------------------------------
const Engine = {
  ctx: null, master: null, noise: null,

  init() {
    if (this.ctx) return;
    const AC = window.AudioContext || window.webkitAudioContext;
    this.ctx = new AC({ latencyHint: 'interactive' });
    // iOS 17+: sessiz anahtar açıkken de ses çalsın
    try { if (navigator.audioSession) navigator.audioSession.type = 'playback'; } catch (e) {}
    const comp = this.ctx.createDynamicsCompressor();
    comp.threshold.value = -12; comp.knee.value = 10; comp.ratio.value = 4;
    comp.attack.value = 0.003; comp.release.value = 0.15;
    this.master = this.ctx.createGain();
    this.master.gain.value = settings.volume;
    this.master.connect(comp).connect(this.ctx.destination);
    // beyaz gürültü (davullar için)
    const len = this.ctx.sampleRate;
    this.noise = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const d = this.noise.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
  },

  resume() {
    if (!this.ctx) this.init();
    if (this.ctx.state !== 'running') this.ctx.resume();
    // eski iOS sürümleri için kısa sessiz bir tampon çal
    const b = this.ctx.createBuffer(1, 1, 22050);
    const s = this.ctx.createBufferSource();
    s.buffer = b; s.connect(this.ctx.destination); s.start(0);
  },

  setVolume(v) { if (this.master) this.master.gain.setTargetAtTime(v, this.ctx.currentTime, 0.02); },

  // Zarf ile release: voice.stop()
  release(gainNode, t, rel) {
    const g = gainNode.gain;
    g.cancelScheduledValues(t);
    g.setValueAtTime(g.value, t);
    g.setTargetAtTime(0, t, Math.max(0.005, rel / 4));
  },
};

// Dahili synth enstrümanları
const SYNTHS = {
  piano:  { name: 'Piyano', osc: [{ t: 'triangle', m: 1, g: 0.55 }, { t: 'sine', m: 2, g: 0.18 }, { t: 'sine', m: 3, g: 0.06 }], a: 0.004, d: 1.6, s: 0.0, r: 0.35, f: 5000, fEnv: 1 },
  epiano: { name: 'Elektrik Piyano', osc: [{ t: 'sine', m: 1, g: 0.6 }, { t: 'sine', m: 4, g: 0.12 }, { t: 'sine', m: 7, g: 0.03 }], a: 0.003, d: 2.2, s: 0.15, r: 0.5, f: 8000 },
  organ:  { name: 'Org', osc: [{ t: 'sine', m: 0.5, g: 0.25 }, { t: 'sine', m: 1, g: 0.35 }, { t: 'sine', m: 2, g: 0.2 }, { t: 'sine', m: 3, g: 0.12 }, { t: 'sine', m: 4, g: 0.07 }], a: 0.01, d: 0.1, s: 1.0, r: 0.08, f: 9000 },
  synth:  { name: 'Synth Lead', osc: [{ t: 'sawtooth', m: 1, g: 0.3, det: -8 }, { t: 'sawtooth', m: 1, g: 0.3, det: 8 }, { t: 'square', m: 0.5, g: 0.12 }], a: 0.01, d: 0.4, s: 0.6, r: 0.25, f: 2800, q: 4 },
  pad:    { name: 'Pad', osc: [{ t: 'sawtooth', m: 1, g: 0.22, det: -12 }, { t: 'sawtooth', m: 1, g: 0.22, det: 12 }, { t: 'triangle', m: 2, g: 0.1 }], a: 0.5, d: 1.0, s: 0.8, r: 1.2, f: 1600, q: 1 },
  bass:   { name: 'Bas', osc: [{ t: 'square', m: 1, g: 0.3 }, { t: 'sine', m: 0.5, g: 0.5 }], a: 0.005, d: 0.5, s: 0.5, r: 0.12, f: 900, q: 6, fEnv: 1 },
  pluck:  { name: 'Pluck', osc: [{ t: 'sawtooth', m: 1, g: 0.4 }, { t: 'triangle', m: 2, g: 0.15 }], a: 0.002, d: 0.35, s: 0.0, r: 0.2, f: 3500, q: 3, fEnv: 1 },
  strings:{ name: 'Yaylılar', osc: [{ t: 'sawtooth', m: 1, g: 0.18, det: -6 }, { t: 'sawtooth', m: 1, g: 0.18, det: 6 }, { t: 'sawtooth', m: 2, g: 0.08, det: 3 }], a: 0.25, d: 0.5, s: 0.85, r: 0.6, f: 3000, q: 0.7 },
};

function playSynth(presetId, note, vel, when) {
  const ctx = Engine.ctx, p = SYNTHS[presetId] || SYNTHS.piano;
  const t = when || ctx.currentTime;
  const freq = midiToFreq(note);
  const out = ctx.createGain();
  const filt = ctx.createBiquadFilter();
  filt.type = 'lowpass'; filt.Q.value = p.q || 0.5;
  const fBase = Math.min(18000, p.f * (0.6 + vel * 0.6));
  if (p.fEnv) {
    filt.frequency.setValueAtTime(fBase, t);
    filt.frequency.setTargetAtTime(Math.max(300, fBase * 0.25), t + 0.01, p.d / 2);
  } else filt.frequency.value = fBase;
  filt.connect(out); out.connect(Engine.master);

  const peak = 0.35 * (0.25 + vel * 0.75);
  const g = out.gain;
  g.setValueAtTime(0, t);
  g.linearRampToValueAtTime(peak, t + p.a);
  g.setTargetAtTime(peak * p.s, t + p.a, p.d / 3);

  const oscs = p.osc.map((o) => {
    const osc = ctx.createOscillator();
    osc.type = o.t;
    osc.frequency.value = freq * o.m;
    if (o.det) osc.detune.value = o.det;
    const og = ctx.createGain(); og.gain.value = o.g;
    osc.connect(og).connect(filt);
    osc.start(t);
    return osc;
  });
  // piyano gibi sönümlü seslerde kendiliğinden kapan
  if (p.s === 0) oscs.forEach((o) => o.stop(t + p.a + p.d * 3 + 0.1));

  return {
    stop(at) {
      const ts = Math.max(at || ctx.currentTime, ctx.currentTime);
      Engine.release(out, ts, p.r);
      oscs.forEach((o) => { try { o.stop(ts + p.r * 2 + 0.05); } catch (e) {} });
    },
  };
}

// Dahili davul sesleri (sentezlenmiş)
const DRUMS = {
  kick: 'Kick', snare: 'Snare', hat: 'Hi-hat', openhat: 'Açık hi-hat', clap: 'Clap',
  tomlo: 'Tom (pes)', tomhi: 'Tom (tiz)', rim: 'Rim', cowbell: 'Cowbell', crash: 'Crash',
};
function playDrum(id, vel) {
  const ctx = Engine.ctx, t = ctx.currentTime, M = Engine.master;
  const v = 0.3 + vel * 0.7;
  const env = (node, peak, dec) => {
    const g = ctx.createGain();
    g.gain.setValueAtTime(peak * v, t);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dec);
    node.connect(g).connect(M);
    return g;
  };
  const noise = (dec, type, freq, q, peak) => {
    const s = ctx.createBufferSource(); s.buffer = Engine.noise;
    const f = ctx.createBiquadFilter(); f.type = type; f.frequency.value = freq; if (q) f.Q.value = q;
    s.connect(f); env(f, peak, dec); s.start(t); s.stop(t + dec + 0.05);
  };
  const tone = (type, f0, f1, dec, peak) => {
    const o = ctx.createOscillator(); o.type = type;
    o.frequency.setValueAtTime(f0, t);
    if (f1) o.frequency.exponentialRampToValueAtTime(f1, t + dec * 0.6);
    env(o, peak, dec); o.start(t); o.stop(t + dec + 0.05);
  };
  switch (id) {
    case 'kick': tone('sine', 160, 42, 0.5, 1.0); tone('triangle', 400, 60, 0.04, 0.4); break;
    case 'snare': tone('triangle', 200, 160, 0.12, 0.5); noise(0.22, 'highpass', 1500, 0, 0.6); break;
    case 'hat': noise(0.06, 'highpass', 7500, 0, 0.45); break;
    case 'openhat': noise(0.35, 'highpass', 7000, 0, 0.4); break;
    case 'clap':
      [0, 0.012, 0.024].forEach((dt) => {
        const s = ctx.createBufferSource(); s.buffer = Engine.noise;
        const f = ctx.createBiquadFilter(); f.type = 'bandpass'; f.frequency.value = 1200; f.Q.value = 1.2;
        const g = ctx.createGain();
        g.gain.setValueAtTime(0.7 * v, t + dt);
        g.gain.exponentialRampToValueAtTime(0.0001, t + dt + (dt === 0.024 ? 0.2 : 0.03));
        s.connect(f).connect(g).connect(M); s.start(t + dt); s.stop(t + dt + 0.25);
      });
      break;
    case 'tomlo': tone('sine', 140, 80, 0.4, 0.8); break;
    case 'tomhi': tone('sine', 240, 150, 0.3, 0.7); break;
    case 'rim': tone('square', 800, 0, 0.03, 0.3); noise(0.02, 'bandpass', 3000, 2, 0.4); break;
    case 'cowbell': tone('square', 545, 0, 0.3, 0.15); tone('square', 815, 0, 0.3, 0.15); break;
    case 'crash': noise(1.4, 'highpass', 4500, 0, 0.45); noise(0.8, 'bandpass', 9000, 1, 0.2); break;
  }
  return { stop() {} };
}

// Kullanıcı sesleri (sampler)
const Sounds = {
  list: [],          // {id, name, rootNote, loop, trim, type, data, buffer}
  byId(id) { return this.list.find((s) => s.id === id); },

  async load() {
    try { await DB.open(); } catch (e) { console.warn('IndexedDB açılamadı', e); return; }
    const recs = await DB.all();
    recs.sort((a, b) => (a.created || 0) - (b.created || 0));
    this.list = recs;
  },

  // AudioContext hazır olduktan sonra tamponları çöz
  async decodeAll() {
    await Promise.all(this.list.map((s) => this.decode(s).catch((e) => { s.error = true; console.warn(e); })));
  },

  decode(s) {
    if (s.buffer) return Promise.resolve(s.buffer);
    const copy = s.data.slice(0);
    return new Promise((res, rej) => {
      // Eski Safari callback tabanlı API ister
      const p = Engine.ctx.decodeAudioData(copy, (b) => { s.buffer = b; res(b); }, rej);
      if (p && p.catch) p.catch(rej);
    });
  },

  async add(name, data, type, opts = {}) {
    const rec = { id: uid(), name, data, type, rootNote: opts.rootNote ?? 60, loop: false, trim: 0, created: Date.now() };
    await this.decode(rec);
    if (opts.autoTrim) rec.trim = detectStart(rec.buffer);
    const { buffer, ...toStore } = rec;
    await DB.put(toStore);
    this.list.push(rec);
    return rec;
  },

  async update(rec) {
    const { buffer, error, ...toStore } = rec;
    await DB.put(toStore);
  },

  async remove(id) {
    await DB.del(id);
    this.list = this.list.filter((s) => s.id !== id);
  },
};

function detectStart(buf) {
  const d = buf.getChannelData(0);
  let peak = 0;
  for (let i = 0; i < d.length; i++) peak = Math.max(peak, Math.abs(d[i]));
  const th = Math.max(0.02, peak * 0.08);
  for (let i = 0; i < d.length; i++) {
    if (Math.abs(d[i]) > th) return Math.max(0, i / buf.sampleRate - 0.01);
  }
  return 0;
}

function playSample(snd, note, vel, oneShot) {
  const ctx = Engine.ctx;
  if (!snd || !snd.buffer) return { stop() {} };
  const t = ctx.currentTime;
  const src = ctx.createBufferSource();
  src.buffer = snd.buffer;
  src.playbackRate.value = Math.pow(2, (note - snd.rootNote) / 12);
  if (snd.loop) { src.loop = true; src.loopStart = snd.trim || 0; src.loopEnd = snd.buffer.duration; }
  const g = ctx.createGain();
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(0.9 * (0.2 + vel * 0.8), t + 0.003);
  src.connect(g).connect(Engine.master);
  src.start(t, snd.trim || 0);
  return {
    stop(at) {
      if (oneShot) return;
      const ts = Math.max(at || ctx.currentTime, ctx.currentTime);
      Engine.release(g, ts, 0.12);
      try { src.stop(ts + 0.3); } catch (e) {}
    },
  };
}

// Enstrüman kimliği: "synth:piano" | "sample:<id>"
function playInstrument(instId, note, vel) {
  const [kind, id] = instId.split(':');
  if (kind === 'sample') return playSample(Sounds.byId(id), note, vel, false);
  return playSynth(id, note, vel);
}

// ------------------------------------------------------------------
// MIDI
// ------------------------------------------------------------------
const MIDI = {
  access: null, out: null,
  async init() {
    const st = $('#midiStatus');
    if (!navigator.requestMIDIAccess) {
      st.textContent = 'Bu tarayıcı Web MIDI desteklemiyor (iPhone/iPad Safari dahil). Dahili sesler ve kendi sesleriniz yine çalışır. Harici MIDI için Android/masaüstünde Chrome veya Edge kullanın.';
      $('#setMidiOut').disabled = true;
      return;
    }
    try {
      this.access = await navigator.requestMIDIAccess({ sysex: false });
    } catch (e) {
      st.textContent = 'MIDI erişimine izin verilmedi.';
      return;
    }
    this.access.onstatechange = () => this.refresh();
    this.refresh();
  },
  refresh() {
    const sel = $('#setMidiOut');
    const outs = [...this.access.outputs.values()];
    sel.innerHTML = '<option value="">Kapalı</option>' +
      outs.map((o) => `<option value="${o.id}">${escapeHtml(o.name)}</option>`).join('');
    sel.value = outs.some((o) => o.id === settings.midiOut) ? settings.midiOut : '';
    this.out = this.access.outputs.get(sel.value) || null;
    const ins = [...this.access.inputs.values()];
    $('#midiStatus').textContent = `${outs.length} MIDI çıkışı, ${ins.length} MIDI girişi bulundu.`;
    ins.forEach((i) => { i.onmidimessage = (e) => this.onMessage(e); });
  },
  setOut(id) { this.out = (this.access && this.access.outputs.get(id)) || null; },
  send(bytes) { if (this.out) try { this.out.send(bytes); } catch (e) {} },
  noteOn(n, vel) { this.send([0x90 | (settings.midiCh - 1), n, clamp(Math.round(vel * 127), 1, 127)]); },
  noteOff(n) { this.send([0x80 | (settings.midiCh - 1), n, 0]); },
  sustain(on) { this.send([0xB0 | (settings.midiCh - 1), 64, on ? 127 : 0]); },
  onMessage(e) {
    if (!settings.midiIn) return;
    const [st, d1, d2] = e.data;
    const cmd = st & 0xf0;
    if (cmd === 0x90 && d2 > 0) Player.noteOn('midi' + d1, d1, d2 / 127, { local: true, noOut: true });
    else if (cmd === 0x80 || (cmd === 0x90 && d2 === 0)) Player.noteOff('midi' + d1, { noOut: true });
    else if (cmd === 0xB0 && d1 === 64) setSustain(d2 >= 64, true);
  },
};

// ------------------------------------------------------------------
// Çalma yöneticisi (tuşlar, padler, sustain)
// ------------------------------------------------------------------
const Player = {
  active: new Map(),     // key -> {voice, note}
  sustained: [],         // sustain basılıyken bırakılan sesler
  sustain: false,

  noteOn(key, note, vel, opts = {}) {
    if (note < 0 || note > 127) return;
    if (this.active.has(key)) this.noteOff(key, opts);
    const sendOut = !opts.noOut && MIDI.out;
    if (sendOut) MIDI.noteOn(note, vel);
    let voice = null;
    if (!sendOut || settings.localSound || opts.local) voice = playInstrument(settings.instrument, note, vel);
    this.active.set(key, { voice, note, out: !!sendOut });
    highlight(note, true);
  },

  noteOff(key, opts = {}) {
    const a = this.active.get(key);
    if (!a) return;
    this.active.delete(key);
    if (a.out && !opts.noOut) MIDI.noteOff(a.note);
    if (a.voice) {
      if (this.sustain) this.sustained.push(a.voice);
      else a.voice.stop();
    }
    if (![...this.active.values()].some((x) => x.note === a.note)) highlight(a.note, false);
  },

  setSustain(on) {
    this.sustain = on;
    if (!on) { this.sustained.forEach((v) => v.stop()); this.sustained = []; }
  },

  allOff() {
    [...this.active.keys()].forEach((k) => this.noteOff(k));
    this.setSustain(false);
  },
};

function setSustain(on, fromMidi) {
  Player.setSustain(on);
  $('#sustainBtn').setAttribute('aria-pressed', on);
  if (!fromMidi) MIDI.sustain(on);
}

// ------------------------------------------------------------------
// Klavye arayüzü
// ------------------------------------------------------------------
const keyEls = new Map(); // note -> [el,...]

function buildKeyboard() {
  const kb = $('#keyboard');
  kb.innerHTML = '';
  keyEls.clear();
  const W = kb.clientWidth - 8;
  const rows = settings.rows;
  const whitesPerRow = Math.max(7, Math.floor(W / settings.keyWidth));
  const ww = W / whitesPerRow;
  let note = (settings.octave + 1) * 12; // C<octave>

  const rowEls = [];
  for (let r = 0; r < rows; r++) {
    const row = document.createElement('div');
    row.className = 'kb-row';
    let whiteIdx = 0;
    while (whiteIdx < whitesPerRow && note <= 127) {
      const el = document.createElement('div');
      el.dataset.note = note;
      if (isBlack(note)) {
        el.className = 'key black';
        const bw = ww * 0.62;
        el.style.width = bw + 'px';
        el.style.left = (whiteIdx * ww - bw / 2) + 'px';
      } else {
        el.className = 'key white' + (note % 12 === 0 ? ' c-key' : '');
        el.style.width = ww + 'px';
        el.style.left = (whiteIdx * ww) + 'px';
        if (note % 12 === 0) el.dataset.oct = noteName(note);
        whiteIdx++;
      }
      if (settings.labels !== 'none') el.textContent = noteName(note, settings.labels).replace(/-?\d+$/, '');
      row.appendChild(el);
      if (!keyEls.has(note)) keyEls.set(note, []);
      keyEls.get(note).push(el);
      note++;
    }
    // satır sonunda kalan siyah tuş taşmasın
    if (isBlack(note)) note++;
    rowEls.push(row);
  }
  // yüksek notalar üstte
  rowEls.reverse().forEach((r) => kb.appendChild(r));
  // basılı notaları yeniden işaretle
  Player.active.forEach((a) => highlight(a.note, true));
  $('#octLabel').textContent = 'C' + settings.octave;
}

function highlight(note, on) {
  (keyEls.get(note) || []).forEach((el) => el.classList.toggle('down', on));
}

function keyFromPoint(x, y) {
  const el = document.elementFromPoint(x, y);
  if (!el || !el.classList || !el.classList.contains('key')) return null;
  return el;
}

function velocityFor(el, y) {
  if (!settings.velocityByPos) return 0.8;
  const r = el.getBoundingClientRect();
  return clamp(0.35 + ((y - r.top) / r.height) * 0.65, 0.2, 1);
}

// Çoklu dokunuş: her parmak (pointerId) bir notayı tutar; kaydırınca glissando
const pointers = new Map(); // pointerId -> el
function setupKeyboardInput() {
  const kb = $('#keyboard');
  kb.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    const el = keyFromPoint(e.clientX, e.clientY);
    if (!el) return;
    pointers.set(e.pointerId, el);
    Player.noteOn('p' + e.pointerId, +el.dataset.note, velocityFor(el, e.clientY));
  });
  kb.addEventListener('pointermove', (e) => {
    if (!pointers.has(e.pointerId)) return;
    const el = keyFromPoint(e.clientX, e.clientY);
    const prev = pointers.get(e.pointerId);
    if (el === prev) return;
    if (!el) { Player.noteOff('p' + e.pointerId); pointers.set(e.pointerId, null); return; }
    pointers.set(e.pointerId, el);
    Player.noteOn('p' + e.pointerId, +el.dataset.note, velocityFor(el, e.clientY));
  });
  const end = (e) => {
    if (!pointers.has(e.pointerId)) return;
    pointers.delete(e.pointerId);
    Player.noteOff('p' + e.pointerId);
  };
  kb.addEventListener('pointerup', end);
  kb.addEventListener('pointercancel', end);
  kb.addEventListener('contextmenu', (e) => e.preventDefault());
}

// Bilgisayar klavyesi
const KEYMAP = { a: 0, w: 1, s: 2, e: 3, d: 4, f: 5, t: 6, g: 7, y: 8, h: 9, u: 10, j: 11, k: 12, o: 13, l: 14, p: 15, ';': 16, 'ş': 16 };
function setupComputerKeys() {
  window.addEventListener('keydown', (e) => {
    if (e.repeat || e.metaKey || e.ctrlKey || document.querySelector('dialog[open]')) return;
    const k = e.key.toLowerCase();
    if (k === 'z') return changeOctave(-1);
    if (k === 'x') return changeOctave(1);
    if (k === ' ') { e.preventDefault(); return setSustain(true); }
    if (k in KEYMAP) {
      ensureAudio();
      Player.noteOn('k' + k, (settings.octave + 1) * 12 + KEYMAP[k], 0.8);
    }
  });
  window.addEventListener('keyup', (e) => {
    const k = e.key.toLowerCase();
    if (k === ' ') return setSustain(false);
    if (k in KEYMAP) Player.noteOff('k' + k);
  });
  window.addEventListener('blur', () => Player.allOff());
  document.addEventListener('visibilitychange', () => { if (document.hidden) Player.allOff(); });
}

function changeOctave(d) {
  settings.octave = clamp(settings.octave + d, 0, 8);
  saveSettings();
  buildKeyboard();
}

// ------------------------------------------------------------------
// Padler
// ------------------------------------------------------------------
const PAD_COLORS = ['#e74c3c', '#e67e22', '#f1c40f', '#2ecc71', '#1abc9c', '#3498db', '#9b59b6', '#e84393',
                    '#c0392b', '#d35400', '#16a085', '#27ae60', '#2980b9', '#8e44ad', '#6c5ce7', '#00b894'];
function defaultPads() {
  const drums = ['kick', 'snare', 'hat', 'openhat', 'clap', 'tomlo', 'tomhi', 'crash'];
  const pads = drums.map((id) => ({ src: 'drum:' + id, note: 60, mode: 'oneshot' }));
  [48, 52, 55, 60, 64, 67, 71, 72].forEach((n) => pads.push({ src: 'synth:pluck', note: n, mode: 'hold' }));
  return pads;
}
if (!Array.isArray(settings.pads) || settings.pads.length !== 16) settings.pads = defaultPads();

let padEditing = false;
function padLabel(p) {
  const [kind, id] = p.src.split(':');
  if (kind === 'drum') return DRUMS[id] || id;
  if (kind === 'sample') { const s = Sounds.byId(id); return s ? s.name : '(silinmiş ses)'; }
  return (SYNTHS[id] ? SYNTHS[id].name : id) + ' ' + noteName(p.note, settings.labels === 'solfege' ? 'solfege' : 'letter');
}

function buildPads() {
  const grid = $('#padGrid');
  grid.innerHTML = '';
  settings.pads.forEach((p, i) => {
    const el = document.createElement('div');
    el.className = 'pad';
    el.dataset.i = i;
    el.style.setProperty('--pad-color', PAD_COLORS[i]);
    el.textContent = padLabel(p);
    grid.appendChild(el);
  });
}

function triggerPad(i, vel) {
  const p = settings.pads[i];
  const [kind, id] = p.src.split(':');
  let voice;
  if (kind === 'drum') voice = playDrum(id, vel);
  else if (kind === 'sample') voice = playSample(Sounds.byId(id), p.note, vel, p.mode === 'oneshot');
  else voice = playSynth(id, p.note, vel);
  if (MIDI.out && kind !== 'drum') MIDI.noteOn(p.note, vel);
  return voice;
}

function setupPadInput() {
  const grid = $('#padGrid');
  const held = new Map(); // pointerId -> {i, voice}
  grid.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    const el = e.target.closest('.pad');
    if (!el) return;
    const i = +el.dataset.i;
    if (padEditing) return openPadDialog(i);
    const r = el.getBoundingClientRect();
    const vel = settings.velocityByPos ? clamp(0.4 + ((e.clientY - r.top) / r.height) * 0.6, 0.3, 1) : 0.9;
    const voice = triggerPad(i, vel);
    held.set(e.pointerId, { i, voice, el });
    el.classList.add('down');
  });
  const end = (e) => {
    const h = held.get(e.pointerId);
    if (!h) return;
    held.delete(e.pointerId);
    h.el.classList.remove('down');
    const p = settings.pads[h.i];
    if (p.mode === 'hold' && h.voice) h.voice.stop();
    if (MIDI.out && !p.src.startsWith('drum:')) MIDI.noteOff(p.note);
  };
  grid.addEventListener('pointerup', end);
  grid.addEventListener('pointercancel', end);
  grid.addEventListener('contextmenu', (e) => e.preventDefault());

  $('#padEditBtn').addEventListener('click', () => {
    padEditing = !padEditing;
    $('#padEditBtn').setAttribute('aria-pressed', padEditing);
    $('#pads').classList.toggle('editing', padEditing);
    $('#padHint').textContent = padEditing ? 'Ayarlamak için bir pada dokunun' : '';
  });
}

let editingPad = -1;
function fillNoteSelect(sel, value) {
  let html = '';
  for (let n = 21; n <= 108; n++) html += `<option value="${n}">${noteName(n)}${settings.labels === 'solfege' ? ' (' + noteName(n, 'solfege') + ')' : ''}</option>`;
  sel.innerHTML = html;
  sel.value = value;
}
function openPadDialog(i) {
  editingPad = i;
  const p = settings.pads[i];
  $('#padDlgTitle').textContent = `Pad ${i + 1}`;
  const src = $('#padSource');
  src.innerHTML =
    '<optgroup label="Davul">' + Object.entries(DRUMS).map(([k, v]) => `<option value="drum:${k}">${v}</option>`).join('') + '</optgroup>' +
    (Sounds.list.length ? '<optgroup label="Seslerim">' + Sounds.list.map((s) => `<option value="sample:${s.id}">${escapeHtml(s.name)}</option>`).join('') + '</optgroup>' : '') +
    '<optgroup label="Enstrüman">' + Object.entries(SYNTHS).map(([k, v]) => `<option value="synth:${k}">${v.name}</option>`).join('') + '</optgroup>';
  src.value = p.src;
  if (!src.value) src.selectedIndex = 0;
  fillNoteSelect($('#padNote'), p.note);
  $('#padMode').value = p.mode;
  updatePadNoteField();
  $('#padDlg').showModal();
}
function updatePadNoteField() {
  const v = $('#padSource').value;
  $('#padNoteField').hidden = v.startsWith('drum:');
}
function readPadDialog() {
  return { src: $('#padSource').value, note: +$('#padNote').value, mode: $('#padMode').value };
}

// ------------------------------------------------------------------
// Enstrüman seçici
// ------------------------------------------------------------------
function buildInstrumentSelect() {
  const sel = $('#instrument');
  sel.innerHTML =
    '<optgroup label="Dahili sesler">' + Object.entries(SYNTHS).map(([k, v]) => `<option value="synth:${k}">${v.name}</option>`).join('') + '</optgroup>' +
    (Sounds.list.length ? '<optgroup label="Seslerim">' + Sounds.list.map((s) => `<option value="sample:${s.id}">${escapeHtml(s.name)}</option>`).join('') + '</optgroup>' : '');
  sel.value = settings.instrument;
  if (sel.value !== settings.instrument) { settings.instrument = 'synth:piano'; sel.value = settings.instrument; }
}

// ------------------------------------------------------------------
// Seslerim paneli
// ------------------------------------------------------------------
function renderSoundList() {
  const ul = $('#soundList');
  if (!Sounds.list.length) {
    ul.innerHTML = '<li class="empty">Henüz ses yok. Bir dosya yükleyin veya kayıt yapın.</li>';
  } else {
    ul.innerHTML = '';
    Sounds.list.forEach((s) => {
      const li = document.createElement('li');
      li.innerHTML = `
        <input class="name" value="${escapeHtml(s.name)}" aria-label="Ses adı">
        <button class="btn play" title="Dinle">▶</button>
        <div class="ctrls">
          Kök nota <select class="root"></select>
          <label class="check" style="margin:0"><input type="checkbox" class="loop"> Döngü</label>
          <button class="btn use">Klavyede çal</button>
          <button class="btn danger del" title="Sil">Sil</button>
          ${s.error ? '<span style="color:#ff8080">Bu cihaz bu dosya biçimini çözemedi</span>' : ''}
          ${s.buffer ? `<span>${s.buffer.duration.toFixed(1)} sn</span>` : ''}
        </div>`;
      fillNoteSelect(li.querySelector('.root'), s.rootNote);
      li.querySelector('.loop').checked = !!s.loop;
      li.querySelector('.name').addEventListener('change', async (e) => {
        s.name = e.target.value.trim() || 'Ses'; await Sounds.update(s); buildInstrumentSelect(); buildPads();
      });
      li.querySelector('.root').addEventListener('change', async (e) => { s.rootNote = +e.target.value; await Sounds.update(s); });
      li.querySelector('.loop').addEventListener('change', async (e) => { s.loop = e.target.checked; await Sounds.update(s); });
      li.querySelector('.play').addEventListener('click', () => {
        ensureAudio();
        const v = playSample(s, s.rootNote, 0.9, false);
        setTimeout(() => v.stop(), Math.min(4000, (s.buffer ? s.buffer.duration : 1) * 1000));
      });
      li.querySelector('.use').addEventListener('click', () => {
        settings.instrument = 'sample:' + s.id; saveSettings(); buildInstrumentSelect();
        $('#soundsDlg').close(); setMode('keys');
      });
      li.querySelector('.del').addEventListener('click', async () => {
        if (!confirm(`"${s.name}" silinsin mi?`)) return;
        await Sounds.remove(s.id);
        if (settings.instrument === 'sample:' + s.id) settings.instrument = 'synth:piano';
        saveSettings(); buildInstrumentSelect(); buildPads(); renderSoundList();
      });
      ul.appendChild(li);
    });
  }
  if (navigator.storage && navigator.storage.estimate) {
    navigator.storage.estimate().then(({ usage, quota }) => {
      $('#storageInfo').textContent = `Kullanılan alan: ${(usage / 1048576).toFixed(1)} MB / ${(quota / 1048576).toFixed(0)} MB`;
    });
  }
}

// Dosya adından kök nota tahmini: "piano_C4.wav", "bass-F#2.mp3", "kick 36.wav"
function guessRoot(name) {
  const base = name.replace(/\.[^.]+$/, '');
  const m = base.match(/(?:^|[^A-Za-z])([A-Ga-g])([#b]?)(-?\d)(?![\d])/);
  if (m) {
    let n = NOTE_LETTERS.indexOf(m[1].toUpperCase());
    if (m[2] === '#') n++; if (m[2] === 'b') n--;
    return clamp((+m[3] + 1) * 12 + n, 0, 127);
  }
  const num = base.match(/(?:^|[^\d])(\d{2,3})$/);
  if (num && +num[1] <= 127) return +num[1];
  return 60;
}

async function handleFiles(files) {
  ensureAudio();
  const status = $('#recStatus');
  let ok = 0, fail = [];
  for (const f of files) {
    status.textContent = `Yükleniyor: ${f.name}…`;
    try {
      const data = await f.arrayBuffer();
      await Sounds.add(f.name.replace(/\.[^.]+$/, ''), data, f.type, { rootNote: guessRoot(f.name), autoTrim: false });
      ok++;
    } catch (e) {
      console.warn(e); fail.push(f.name);
    }
  }
  status.textContent = (ok ? `${ok} ses eklendi. ` : '') + (fail.length ? `Çözülemedi: ${fail.join(', ')}` : '');
  buildInstrumentSelect(); renderSoundList();
}

// Mikrofonla kayıt
const Rec = {
  mr: null, chunks: [], stream: null, timer: null,
  async toggle() {
    if (this.mr && this.mr.state === 'recording') return this.mr.stop();
    ensureAudio();
    if (!navigator.mediaDevices || !window.MediaRecorder) {
      alert('Bu tarayıcı ses kaydını desteklemiyor.'); return;
    }
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
    } catch (e) { alert('Mikrofon izni verilmedi.'); return; }
    const types = ['audio/mp4', 'audio/webm;codecs=opus', 'audio/webm', 'audio/ogg'];
    const mimeType = types.find((t) => MediaRecorder.isTypeSupported && MediaRecorder.isTypeSupported(t));
    this.mr = new MediaRecorder(this.stream, mimeType ? { mimeType } : undefined);
    this.chunks = [];
    this.mr.ondataavailable = (e) => { if (e.data.size) this.chunks.push(e.data); };
    this.mr.onstop = async () => {
      clearInterval(this.timer);
      this.stream.getTracks().forEach((t) => t.stop());
      $('#recBtn').classList.remove('rec-on'); $('#recBtn').textContent = '🎙️ Kaydet';
      const blob = new Blob(this.chunks, { type: this.mr.mimeType || mimeType || 'audio/mp4' });
      try {
        const n = Sounds.list.filter((s) => s.name.startsWith('Kayıt')).length + 1;
        await Sounds.add('Kayıt ' + n, await blob.arrayBuffer(), blob.type, { rootNote: 60, autoTrim: true });
        $('#recStatus').textContent = 'Kayıt eklendi. Kök notayı sesin perdesine göre ayarlayabilirsiniz.';
      } catch (e) {
        console.warn(e); $('#recStatus').textContent = 'Kayıt çözülemedi.';
      }
      buildInstrumentSelect(); renderSoundList();
    };
    this.mr.start();
    const t0 = Date.now();
    $('#recBtn').classList.add('rec-on'); $('#recBtn').textContent = '⏹ Durdur';
    this.timer = setInterval(() => { $('#recStatus').textContent = `Kaydediliyor… ${((Date.now() - t0) / 1000).toFixed(1)} sn`; }, 100);
  },
};

// ------------------------------------------------------------------
// Mod, ayarlar, başlatma
// ------------------------------------------------------------------
let mode = 'keys';
function setMode(m) {
  mode = m;
  Player.allOff();
  $('#keyboard').hidden = m !== 'keys';
  $('#pads').hidden = m !== 'pads';
  $('#octaveGroup').style.visibility = m === 'keys' ? '' : 'hidden';
  $('#modeBtn').textContent = m === 'keys' ? 'Pad' : 'Klavye';
  document.body.className = 'mode-' + m;
  if (m === 'keys') buildKeyboard(); else buildPads();
}

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

let audioReady = false;
function ensureAudio() {
  Engine.resume();
  if (!audioReady) {
    audioReady = true;
    Engine.setVolume(settings.volume);
    Sounds.decodeAll().then(() => { buildPads(); if ($('#soundsDlg').open) renderSoundList(); });
  }
}

function setupSettings() {
  const d = $('#settingsDlg');
  $('#settingsBtn').addEventListener('click', () => {
    $('#setLabels').value = settings.labels;
    $('#setKeyWidth').value = settings.keyWidth;
    $('#keyWidthVal').textContent = settings.keyWidth + ' px';
    $('#setRows').value = settings.rows;
    $('#setVelocity').checked = settings.velocityByPos;
    $('#setLocal').checked = settings.localSound;
    $('#setMidiIn').checked = settings.midiIn;
    $('#setMidiCh').value = settings.midiCh;
    d.showModal();
  });
  $('#setMidiCh').innerHTML = Array.from({ length: 16 }, (_, i) => `<option value="${i + 1}">${i + 1}</option>`).join('');
  $('#setLabels').addEventListener('change', (e) => { settings.labels = e.target.value; saveSettings(); buildKeyboard(); buildPads(); });
  $('#setKeyWidth').addEventListener('input', (e) => {
    settings.keyWidth = +e.target.value; $('#keyWidthVal').textContent = settings.keyWidth + ' px'; saveSettings(); buildKeyboard();
  });
  $('#setRows').addEventListener('change', (e) => { settings.rows = +e.target.value; saveSettings(); buildKeyboard(); });
  $('#setVelocity').addEventListener('change', (e) => { settings.velocityByPos = e.target.checked; saveSettings(); });
  $('#setLocal').addEventListener('change', (e) => { settings.localSound = e.target.checked; saveSettings(); });
  $('#setMidiIn').addEventListener('change', (e) => { settings.midiIn = e.target.checked; saveSettings(); });
  $('#setMidiCh').addEventListener('change', (e) => { settings.midiCh = +e.target.value; saveSettings(); });
  $('#setMidiOut').addEventListener('change', (e) => { Player.allOff(); settings.midiOut = e.target.value; MIDI.setOut(e.target.value); saveSettings(); });
}

async function main() {
  // Açılış ekranı: iOS ses kilidini ilk dokunuşla aç
  const unlock = $('#unlock');
  const doUnlock = () => { ensureAudio(); unlock.classList.add('hidden'); };
  unlock.addEventListener('pointerdown', doUnlock);
  document.addEventListener('pointerdown', () => Engine.ctx && Engine.ctx.state !== 'running' && Engine.ctx.resume(), true);

  await Sounds.load();
  buildInstrumentSelect();

  $('#instrument').addEventListener('change', (e) => { Player.allOff(); settings.instrument = e.target.value; saveSettings(); e.target.blur(); });
  $('#octDown').addEventListener('click', () => changeOctave(-1));
  $('#octUp').addEventListener('click', () => changeOctave(1));
  $('#volume').value = settings.volume;
  $('#volume').addEventListener('input', (e) => { settings.volume = +e.target.value; Engine.setVolume(settings.volume); saveSettings(); });
  // Sustain: dokun-aç/kapat
  $('#sustainBtn').addEventListener('click', () => setSustain(!Player.sustain));
  $('#modeBtn').addEventListener('click', () => setMode(mode === 'keys' ? 'pads' : 'keys'));

  $('#soundsBtn').addEventListener('click', () => { renderSoundList(); $('#soundsDlg').showModal(); });
  $('#fileInput').addEventListener('change', (e) => { handleFiles([...e.target.files]); e.target.value = ''; });
  $('#recBtn').addEventListener('click', () => Rec.toggle());

  $('#padSource').addEventListener('change', () => {
    updatePadNoteField();
    const v = $('#padSource').value;
    if (v.startsWith('sample:')) { const s = Sounds.byId(v.slice(7)); if (s) $('#padNote').value = s.rootNote; }
  });
  $('#padTest').addEventListener('click', () => {
    ensureAudio();
    const backup = settings.pads[editingPad];
    settings.pads[editingPad] = readPadDialog();
    const v = triggerPad(editingPad, 0.9);
    setTimeout(() => { v.stop(); if (MIDI.out) MIDI.noteOff(settings.pads[editingPad].note); }, 800);
    settings.pads[editingPad] = backup;
  });
  $('#padSave').addEventListener('click', () => {
    settings.pads[editingPad] = readPadDialog();
    saveSettings(); buildPads(); $('#padDlg').close();
  });

  setupSettings();
  setupKeyboardInput();
  setupPadInput();
  setupComputerKeys();
  setMode('keys');
  MIDI.init();

  let rt;
  window.addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(() => mode === 'keys' && buildKeyboard(), 120); });

  // Çevrimdışı kullanım
  if ('serviceWorker' in navigator && location.protocol !== 'file:') {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }
}

main();
