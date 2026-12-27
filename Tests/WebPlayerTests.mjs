import { sidSource, webLoaderScript, webModules } from './WebSourceSupport.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
const wrapper = await sidSource('sidplayer.js');
const { SidPlayer, parseSidHeader } = await import(
  `data:text/javascript;base64,${Buffer.from(wrapper).toString('base64')}`
);
const source = await sidSource('sid-player-worklet.js');
const Engine = new Function(
  'sampleRate',
  source.slice(0, source.indexOf('class SidPlayerWorklet')) + '; return SidPlayerProcessor;'
)(44100);

function sid(code = [0x60], version = 2, playOffset = code.length - 1) {
  const data = new Uint8Array((version === 1 ? 0x76 : 0x7c) + code.length);
  data.set(Buffer.from('PSID'));
  const put = (value, offset) => {
    data[offset] = value >> 8;
    data[offset + 1] = value & 255;
  };
  put(version, 4);
  put(data.length - code.length, 6);
  put(0x1000, 8);
  put(0x1000, 10);
  put(0x1000 + playOffset, 12);
  put(1, 14);
  put(1, 16);
  if (version > 1) data[0x77] = 0x20;
  data.set(code, data.length - code.length);
  return data;
}
function engine(data) {
  const p = new Engine();
  p.loadSID(data);
  p.initSubtune(0);
  return p;
}

test('clock flags select PAL/NTSC VBI and CIA pacing', () => {
  for (const [flag, calls] of [
    [4, 50],
    [8, 60],
    [0, 50],
    [12, 50],
  ]) {
    const data = sid([0x60, 0xee, 0x00, 0xd4, 0x60], 2, 1);
    data[0x77] |= flag;
    assert.equal(
      parseSidHeader(data).clockPreference,
      ['unknown', 'pal', 'ntsc', 'both'][flag >> 2]
    );
    const p = engine(data);
    for (let i = 0; i < 44100; i++) p.playSample();
    assert.equal(p.getChannelsData().frequencies[0], calls);
    data[0x15] = 1;
    const cia = engine(data);
    for (let i = 0; i < 44100; i++) cia.playSample();
    assert.equal(cia.getChannelsData().frequencies[0], 60);
  }
});

test('clock override rebuilds the same position and preserves seek determinism', () => {
  const data = sid([0x60, 0xee, 0x00, 0xd4, 0x60], 2, 1);
  data[0x77] |= 8;
  const p = engine(data);
  for (let i = 0; i < 44100; i++) p.playSample();
  p.setClockMode('pal');
  p.advanceSeek(Number.MAX_SAFE_INTEGER);
  assert.equal(p.getChannelsData().frequencies[0], 50);
  assert.equal(p.getChannelsData().clock, 'pal');
  p.setClockMode('auto');
  p.advanceSeek(Number.MAX_SAFE_INTEGER);
  assert.equal(p.getChannelsData().frequencies[0], 60);
  assert.equal(p.getChannelsData().clock, 'ntsc');
});

test('clock changes during preparation preserve the complete seek target', () => {
  const p = engine(sid());
  p.beginSeek(5);
  p.advanceSeek(4410);
  p.setClockMode('ntsc');
  p.advanceSeek(8820);
  p.setClockMode('pal');
  p.advanceSeek(Number.MAX_SAFE_INTEGER);
  assert.ok(Math.abs(p.getChannelsData().playtime - 5) < 2 / 44100);
  assert.equal(p.getChannelsData().clock, 'pal');
  p.playSample();
  p.setClockMode('ntsc');
  p.advanceSeek(Number.MAX_SAFE_INTEGER);
  assert.ok(Math.abs(p.getChannelsData().playtime - 5) < 4 / 44100);
});

test('CIA latch changes during play take effect after the running interval', () => {
  const data = sid(
    [0x60, 0xa9, 0, 0x8d, 4, 0xdc, 0xa9, 0x10, 0x8d, 5, 0xdc, 0xee, 0, 0xd4, 0x60],
    2,
    1
  );
  data[0x77] |= 8;
  data[0x15] = 1;
  const p = engine(data);
  for (let i = 0; i < 22050; i++) p.playSample();
  const expected = 1 + ((0.5 - 17046 / 1022727) * 1022727) / 4097;
  assert.ok(Math.abs(p.getChannelsData().frequencies[0] - expected) < 1.5);
});
function audioMock() {
  let release;
  const module = new Promise((resolve) => {
    release = resolve;
  });
  const nodes = [];
  globalThis.window = {
    AudioContext: class {
      state = 'running';
      destination = {};
      audioWorklet = { addModule: () => module };
      createBuffer() {
        return {};
      }
      createBufferSource() {
        return { connect() {}, start() {}, disconnect() {} };
      }
    },
  };
  globalThis.AudioWorkletNode = class {
    messages = [];
    port = { postMessage: (message) => this.messages.push(message) };
    constructor() {
      nodes.push(this);
    }
    connect() {}
    disconnect() {}
  };
  return { nodes, release };
}

async function ui({ hasOwn = true, languages, language } = {}) {
  class Element {
    listeners = {};
    handlers = {};
    attributes = new Map();
    style = {};
    dataset = {};
    disabled = true;
    value = '';
    children = [];
    classes = new Set();
    classList = {
      add: (...names) => names.forEach((n) => this.classes.add(n)),
      remove: (...names) => names.forEach((n) => this.classes.delete(n)),
      contains: (name) => this.classes.has(name),
    };
    addEventListener(name, fn) {
      (this.handlers[name] ||= []).push(fn);
      this.listeners[name] = (...args) =>
        [...this.handlers[name]].map((handler) => handler(...args))[0];
    }
    removeEventListener(name, fn) {
      this.handlers[name] = (this.handlers[name] || []).filter((handler) => handler !== fn);
    }
    appendChild(child) {
      if (child.parentElement)
        child.parentElement.children = child.parentElement.children.filter(
          (item) => item !== child
        );
      this.children.push(child);
      if (typeof child === 'object') child.parentElement = this;
    }
    append(...children) {
      children.forEach((child) => this.appendChild(child));
    }
    prepend(child) {
      this.appendChild(child);
      this.children.unshift(this.children.pop());
    }
    replaceChildren(...children) {
      this.children = children;
    }
    removeAttribute() {}
    setAttribute(name, value) {
      this.attributes.set(name, value);
    }
    getAttribute(name) {
      return this.attributes.get(name) ?? null;
    }
    querySelector() {
      return null;
    }
    querySelectorAll() {
      return [];
    }
    getContext() {
      return {};
    }
    showModal() {
      this.open = true;
    }
    close() {
      this.open = false;
    }
    focus() {}
  }
  let release;
  const module = new Promise((resolve) => {
    release = resolve;
  });
  const elements = new Map();
  const search = new Element();
  search.dataset.l10nAttrs = 'placeholder aria-label';
  search.setAttribute('placeholder', 'Search titles or folders');
  search.setAttribute('aria-label', 'Search titles or folders');
  elements.set('library-search', search);
  const fileInput = new Element();
  const fileLabel = { nodeType: 3, data: ' Collection JSON file ' };
  const fileField = { childNodes: [fileLabel, fileInput] };
  const storageValues = new Map();
  const context = vm.createContext({
    console,
    Uint8Array,
    WeakMap,
    setTimeout,
    clearTimeout,
    queueMicrotask,
    performance,
    TextEncoder,
    AbortController,
    DOMException,
    navigator: {
      languages,
      language,
      locks: { request: (_name, _options, action) => Promise.resolve().then(action) },
    },
    document: {
      documentElement: { lang: 'en' },
      querySelectorAll(selector) {
        return selector === '[data-l10n]' ? [fileField] : [search];
      },
      getElementById(id) {
        if (!elements.has(id)) elements.set(id, new Element());
        return elements.get(id);
      },
      createElement(tagName) {
        const element = new Element();
        element.tagName = tagName;
        return element;
      },
      createTextNode(value) {
        return value;
      },
    },
    window: {
      addEventListener() {},
      confirm() {
        return true;
      },
      matchMedia() {
        return { matches: true };
      },
      AudioContext: class {
        state = 'running';
        destination = {};
        audioWorklet = { addModule: () => module };
        createBuffer() {
          return {};
        }
        createBufferSource() {
          return { connect() {}, start() {}, disconnect() {} };
        }
      },
    },
    AudioWorkletNode: class {
      messages = [];
      port = { postMessage: (message) => this.messages.push(message) };
      connect() {}
    },
    localStorage: {
      getItem(key) {
        return storageValues.get(key) ?? null;
      },
      setItem(key, value) {
        storageValues.set(key, value);
      },
      removeItem(key) {
        storageValues.delete(key);
      },
    },
    requestAnimationFrame() {},
    WORKLET_URL: 'fixture',
    LOOP_WORKER_SOURCE: source.slice(0, source.indexOf('class SidPlayerWorklet')),
  });
  context.window.document = context.document;
  if (!hasOwn) vm.runInContext('Object.hasOwn = undefined;', context);
  vm.runInContext(wrapper.replace(/^export /gm, ''), context);
  vm.runInContext(
    `const webDependencies = {
    './sid': { SidPlayer, parseSidHeader, sidFileDiagnostic },
    './audio-assets': { workletURL: WORKLET_URL, loopWorkerSource: LOOP_WORKER_SOURCE }
  };`,
    context
  );
  const requireModule = vm.runInContext(
    webLoaderScript(
      {
        app: [
          'addUserFiles',
          'refreshPlaylistUI',
          'collectDroppedFiles',
          'handleDroppedFiles',
          'droppedPaths',
        ],
        'listening-ui': ['startWebScope'],
        'collection-ui': [
          'collectionUI',
          'refreshCollectionPreview',
          'renderCollectionUI',
          'applyCollectionImport',
        ],
        'collection-audit-ui': ['auditUI', 'applyWebAudit'],
        'history-ui': ['openWebHistoryEditor', 'playWebHistoryReference'],
      },
      { 'history-ui': ['historyEditor'] }
    ),
    context
  );
  const app = requireModule('./app.js');
  for (const name of [
    'app',
    'analysis-ui',
    'collection',
    'collection-audit',
    'collection-audit-ui',
    'collection-ui',
    'history-ui',
    'listening-ui',
  ]) {
    const api = requireModule(`./${name}.js`);
    for (const key of Object.keys(api)) {
      Object.defineProperty(context, key, {
        get: () => api[key],
        set: (value) => {
          api[key] = value;
        },
      });
    }
  }
  await app.webListeningReady;
  context.valid = sid();
  vm.runInContext(
    "trackList = [{name:'Valid',buffer:valid,isUser:true},{name:'Invalid',buffer:new Uint8Array(5),isUser:true}]",
    context
  );
  return {
    elements,
    fileField,
    fileInput,
    release,
    run: (code) => vm.runInContext(code, context),
  };
}

test('the local player starts without Object.hasOwn', async () => {
  const page = await ui({ hasOwn: false });
  assert.equal(page.elements.get('player').inert, false);
  assert.equal(typeof page.elements.get('load-sid').listeners.click, 'function');
});

test('the first preferred browser language selects the web player language at startup', async () => {
  for (const [preferences, expected] of [
    [{ languages: ['de-CH', 'en'] }, 'de'],
    [{ languages: ['fr-FR', 'de-DE'], language: 'de-DE' }, 'en'],
    [{ languages: [], language: 'de-AT' }, 'de'],
    [{ language: 'en-GB' }, 'en'],
    [{}, 'en'],
  ]) {
    const page = await ui(preferences);
    const german = expected === 'de';
    const search = german ? 'Titel oder Ordner suchen' : 'Search titles or folders';
    assert.equal(page.run('document.documentElement.lang'), expected);
    assert.equal(page.elements.get('library-search').getAttribute('placeholder'), search);
    assert.equal(page.elements.get('library-search').getAttribute('aria-label'), search);
    assert.equal(
      page.fileField.childNodes[0].data,
      german ? ' JSON-Sammlungsdatei ' : ' Collection JSON file '
    );
    assert.equal(page.fileField.childNodes[1], page.fileInput);
    page.run("navigator.languages = ['ja-JP'];");
    const footer = page.elements.get('footer-state');
    page.run('setPlayingUI(false)');
    assert.equal(footer.textContent, german ? '■ BEREIT' : '■ IDLE');
  }
});

test('imported built-in names follow the UI while regular list names stay verbatim', async () => {
  for (const [language, imported, expected] of [
    ['en-US', 'Lieblings-Subtunes', 'Favorite subtunes'],
    ['de-AT', 'Favorite subtunes', 'Lieblings-Subtunes'],
  ]) {
    const page = await ui({ languages: [language] });
    page.run(`
      webListeningStore.document.lists = [
        { id: 'built-in', name: '${imported}', kind: 'subtuneFavorites', entries: [] },
        { id: 'own', name: '${imported}', kind: 'regular', entries: [] }
      ];
      refreshPlaylistUI();
    `);
    const options = page.elements.get('list-picker').children;
    assert.equal(options.find((o) => o.value === 'built-in').textContent, expected);
    assert.equal(options.find((o) => o.value === 'own').textContent, imported);
  }
});

test('German playback labels and diagnostics preserve SID metadata', async () => {
  const page = await ui({ languages: ['de-DE'] });
  page.run(`
    valid.set([77, 117, 115, 105, 99], 0x16);
    valid.set([76, 105, 98, 114, 97, 114, 121], 0x36);
    trackList[0].name = 'Favorites';
  `);
  await page.run('loadTrack(0, false)');
  assert.equal(page.elements.get('meta-title').textContent, 'Music');
  assert.equal(page.elements.get('meta-author').textContent, 'Library');
  assert.equal(page.elements.get('queue-title').textContent, 'Bibliothek');
  assert.equal(
    page.elements.get('position-scrubber').getAttribute('aria-valuetext'),
    '0 Minuten, 0 Sekunden von 6 Minuten, 0 Sekunden'
  );
  page.run(
    "listeningQueue.kind = 'savedList'; listeningQueue.name = 'Favorites'; refreshPlaylistUI();"
  );
  assert.equal(page.elements.get('queue-title').textContent, 'Favorites');
  await page.run('loadTrack(1, false)');
  assert.equal(
    page.elements.get('error-display').textContent,
    'Laden fehlgeschlagen: Der SID-Header ist unvollständig.'
  );
});

test('PSID v1 has no model flags; truncated and overlapping headers are rejected', () => {
  assert.equal(parseSidHeader(sid([0x60], 1)).prefModel, 6581);
  assert.equal(parseSidHeader(sid([0x60, 0x30, 0, 0, 0, 0x60], 1)).prefModel, 6581);
  const bad = sid();
  bad[7] = 1;
  assert.equal(parseSidHeader(bad), null);
});
test('indirect pointer bytes wrap at the zero-page boundary', () => {
  for (const opcode of [0xa1, 0xb1]) {
    const p = engine(
      sid([
        0xa9,
        0,
        0x85,
        0xff,
        0xa9,
        0x20,
        0x85,
        0,
        0xa9,
        0x30,
        0x8d,
        0,
        1,
        0xa9,
        0x11,
        0x8d,
        0,
        0x20,
        0xa9,
        0x22,
        0x8d,
        0,
        0x30,
        opcode,
        0xff,
        0x8d,
        1,
        0xd4,
        0x60,
      ])
    );
    assert.equal(p.getChannelsData().frequencies[0], 0x1100);
  }
});
test('noise restart reproduces the fresh beginning', () => {
  const p = engine(
    sid([
      0xa9, 15, 0x8d, 0x18, 0xd4, 0xa9, 0, 0x8d, 5, 0xd4, 0xa9, 0xf0, 0x8d, 6, 0xd4, 0xa9, 0x20,
      0x8d, 1, 0xd4, 0xa9, 0x81, 0x8d, 4, 0xd4, 0x60,
    ])
  );
  const first = Array.from({ length: 4000 }, () => p.playSample());
  p.seek(0);
  assert.deepEqual(
    Array.from({ length: 4000 }, () => p.playSample()),
    first
  );
});
test('seek preserves ENV3-dependent CPU decisions and following audio', () => {
  const code = [
    0xa9, 15, 0x8d, 0x18, 0xd4, 0xa9, 0, 0x8d, 0x13, 0xd4, 0xa9, 0xf0, 0x8d, 0x14, 0xd4, 0xa9, 0x11,
    0x8d, 0x12, 0xd4, 0xa9, 0x20, 0x8d, 1, 0xd4, 0x60,
  ];
  const offset = code.length;
  code.push(0xad, 0x1c, 0xd4, 0xc9, 0x80, 0x90, 5, 0xa9, 0x50, 0x8d, 1, 0xd4, 0x60);
  const played = engine(sid(code, 2, offset)),
    skipped = engine(sid(code, 2, offset));
  for (let i = 0; i < 44100; i++) played.playSample();
  skipped.seek(1);
  assert.equal(skipped.getChannelsData().frequencies[0], 0x5000);
  assert.deepEqual(
    Array.from({ length: 1000 }, () => skipped.playSample()),
    Array.from({ length: 1000 }, () => played.playSample())
  );
});
test('seek and subtune restart restore RAM before a non-idempotent init', () => {
  const p = engine(sid([0xee, 0, 0x20, 0xad, 0, 0x20, 0x8d, 1, 0xd4, 0x60]));
  assert.equal(p.getChannelsData().frequencies[0], 256);
  for (let i = 0; i < 1000; i++) p.playSample();
  p.seek(0);
  assert.equal(p.getChannelsData().frequencies[0], 256);
  p.initSubtune(0);
  assert.equal(p.getChannelsData().frequencies[0], 256);
});
test('file model flags change filtered audio for each SID chip', () => {
  for (const chip of [0, 1, 2]) {
    const address = [0xd400, 0xd420, 0xd440][chip];
    const code = [];
    for (const [offset, value] of [
      [0x18, 0x1f],
      [5, 0],
      [6, 0xf0],
      [1, 0x20],
      [4, 0x21],
      [0x16, 0x40],
      [0x17, 1],
    ]) {
      code.push(0xa9, value, 0x8d, (address + offset) & 255, (address + offset) >> 8);
    }
    code.push(0x60);
    const render = (model) => {
      const data = sid(code, 4);
      data[0x7a] = chip > 0 ? 0x42 : 0;
      data[0x7b] = chip > 1 ? 0x44 : 0;
      if (chip === 0) data[0x77] = model === 6581 ? 0x10 : 0x20;
      if (chip === 1) data[0x77] |= model === 6581 ? 0x40 : 0x80;
      if (chip === 2) data[0x76] = model === 6581 ? 1 : 2;
      const p = engine(data);
      return Array.from({ length: 4000 }, () => p.playSample());
    };
    assert.notDeepEqual(render(6581), render(8580));
  }
});
test('concurrent play requests create one connected worklet', async () => {
  const mock = audioMock(),
    player = new SidPlayer();
  await player.loadBuffer(sid());
  const first = player.play('fixture'),
    second = player.play('fixture');
  mock.release();
  await Promise.all([first, second]);
  assert.equal(mock.nodes.length, 1);
  assert.equal(mock.nodes[0].messages.filter((m) => m.type === 'play').length, 1);
});
test('stop during audio setup prevents late playback', async () => {
  const mock = audioMock(),
    player = new SidPlayer();
  await player.loadBuffer(sid());
  const pending = player.play('fixture');
  player.stop();
  mock.release();
  await pending;
  assert.equal(player.playing, false);
  assert.equal(mock.nodes.flatMap((n) => n.messages).filter((m) => m.type === 'play').length, 0);
});
test('an existing worklet receives one load and metadata callback', async () => {
  const mock = audioMock(),
    player = new SidPlayer();
  mock.release();
  await player.setupAudio('fixture');
  let loaded = 0;
  player.watchLoaded(() => loaded++);
  await player.loadBuffer(sid());
  player.setSubtune(0);
  await player.play('fixture');
  const node = mock.nodes[0];
  node.port.onmessage({ data: { type: 'loaded', generation: player.loadGen, metadata: {} } });
  assert.equal(loaded, 1);
  assert.equal(node.messages.filter((m) => m.type === 'load').length, 1);
});
test('unload invalidates an outstanding fetch', async () => {
  let release;
  globalThis.fetch = () =>
    new Promise((resolve) => {
      release = resolve;
    });
  const player = new SidPlayer(),
    pending = player.load('fixture');
  player.unload();
  release({ ok: true, arrayBuffer: async () => sid().buffer });
  await pending;
  assert.equal(player.loaded, false);
  assert.equal(player.pendingData, null);
});

test('worklet seek yields between blocks and a newer seek replaces it', () => {
  const Worklet = new Function(
    'sampleRate',
    'AudioWorkletProcessor',
    'registerProcessor',
    source + '; return SidPlayerWorklet;'
  )(
    44100,
    class {
      port = { postMessage() {} };
    },
    () => {}
  );
  const worklet = new Worklet();
  const send = (data) => worklet.port.onmessage({ data });
  send({ type: 'load', data: sid(), generation: 1 });
  send({ type: 'seek', seconds: 300 });
  const outputs = [[new Float32Array(128), new Float32Array(128)]];
  worklet.process([], outputs, {});
  assert.equal(worklet.seeking, true);
  send({ type: 'seek', seconds: 0 });
  worklet.process([], outputs, {});
  assert.equal(worklet.seeking, false);
  assert.equal(worklet.engine.getChannelsData().playtime, 0);
});

test('a failed UI selection cannot play the previously loaded title', async () => {
  const page = await ui();
  page.release();
  await page.run('loadTrack(0, true)');
  await page.run('loadTrack(1, true)');
  await page.elements.get('play-btn').listeners.click();
  assert.equal(page.elements.get('play-btn').disabled, true);
  assert.equal(page.run('player.loaded'), false);
  assert.equal(page.run('player.playing'), false);
  assert.match(page.elements.get('error-display').textContent, /SID header is incomplete/);
});

test('Stop during initial autoplay setup leaves the UI idle after setup completes', async () => {
  const page = await ui();
  const pending = page.run('loadTrack(0, true)');
  await Promise.resolve();
  await Promise.resolve();
  assert.equal(page.run('playingState'), true);
  await page.elements.get('play-btn').listeners.click();
  page.release();
  await pending;
  assert.equal(page.run('player.playing'), false);
  assert.equal(page.run('playingState'), false);
  assert.equal(page.elements.get('footer-state').textContent, '■ IDLE');
});

test('audit repair cancels autoplay still waiting for a track buffer', async () => {
  for (const finishDuringWrite of [true, false]) {
    const page = await ui();
    page.release();
    page.run(`
      let finishBuffer, finishWrite, writeStarted;
      const bufferGate = new Promise(resolve => { finishBuffer = resolve; });
      const writeGate = new Promise(resolve => { finishWrite = resolve; });
      const writing = new Promise(resolve => { writeStarted = resolve; });
      const originalLoadBuffer = player.loadBuffer.bind(player);
      player.loadBuffer = async (...args) => { await bufferGate; return originalLoadBuffer(...args); };
      auditUI.report = { tracks: [] }; auditUI.selected.add('selected');
      auditWebCollection = async () => ({ tracks: [] });
      repairWebAudit = before => { const result = collectionClone(before); result[0].favorites = ['repaired']; return result; };
      webPersonalStorage.apply = async () => { writeStarted(); await writeGate; };
    `);
    const loading = page.run('loadTrack(0, true)');
    const applying = page.run('applyWebAudit()');
    await page.run('writing');
    if (finishDuringWrite) {
      page.run('finishBuffer()');
      await loading;
    }
    page.run('finishWrite()');
    await applying;
    if (!finishDuringWrite) {
      page.run('finishBuffer()');
      await loading;
    }
    assert.equal(page.run('player.loaded'), true);
    assert.equal(page.run('player.playing'), false);
    assert.equal(page.run('playingState'), false);
    assert.equal(page.elements.get('play-btn').disabled, false);
    assert.equal(page.run('webCollectionBusy'), false);
    await page.elements.get('play-btn').listeners.click();
    assert.equal(page.run('player.playing'), true);
  }
});

test('audit repair interrupts a history start before the playing UI is set', async () => {
  const page = await ui();
  page.run(`
    let enteredSetup;
    const starting = new Promise(resolve => { enteredSetup = resolve; });
    const realSetupAudio = player.setupAudio.bind(player);
    player.setupAudio = (...args) => { enteredSetup(); return realSetupAudio(...args); };
    trackList[0].id = 'valid';
    webCatalogEntry = () => ({ fingerprint: 'fixture' });
    auditUI.report = { tracks: [] }; auditUI.selected.add('selected');
    auditWebCollection = async () => ({ tracks: [] });
    repairWebAudit = before => { const result = collectionClone(before); result[0].favorites = ['repaired']; return result; };
    webPersonalStorage.apply = async () => {};
  `);
  const loading = page.run(
    "playWebHistoryReference({ trackID: 'valid', fingerprint: 'fixture' }, 12)"
  );
  await page.run('starting');
  assert.equal(page.run('playingState'), false);
  await page.run('applyWebAudit()');
  page.release();
  await loading;
  assert.equal(page.run('player.playing'), false);
  assert.equal(page.run('playingState'), false);
  await page.elements.get('play-btn').listeners.click();
  assert.equal(page.run('player.playing'), true);
  assert.equal(page.run('playingState'), true);
});

test('the first theme click switches a dark system default to light', async () => {
  const page = await ui();
  assert.equal(page.elements.get('theme-btn').textContent, 'LIGHT');
  page.elements.get('theme-btn').listeners.click();
  assert.equal(page.elements.get('player').classList.contains('theme-light'), true);
  assert.equal(page.elements.get('theme-btn').textContent, 'DARK');
});

test('seek before the first audio node is sent between load and play', async () => {
  const mock = audioMock(),
    player = new SidPlayer();
  await player.loadBuffer(sid());
  player.seek(12);
  const pending = player.play('fixture');
  mock.release();
  await pending;
  const messages = mock.nodes[0].messages;
  const load = messages.findIndex((m) => m.type === 'load'),
    seek = messages.findIndex((m) => m.type === 'seek'),
    play = messages.findIndex((m) => m.type === 'play');
  assert.ok(load < seek && seek < play);
  assert.equal(messages[seek].seconds, 12);
  assert.equal(player.pendingSeekSeconds, null);
});
test('a different file or subtune clears a buffered seek', async () => {
  const player = new SidPlayer();
  await player.loadBuffer(sid());
  player.seek(12);
  player.setSubtune(0);
  assert.equal(player.pendingSeekSeconds, null);
  player.seek(5);
  await player.loadBuffer(sid());
  assert.equal(player.pendingSeekSeconds, null);
});
test('late visualizer messages cannot advance the next file or subtune', async () => {
  const mock = audioMock(),
    player = new SidPlayer();
  mock.release();
  await player.loadBuffer(sid());
  await player.play('fixture');
  const node = mock.nodes[0],
    oldGeneration = player.loadGen;
  let visuals = 0;
  player.watchVisuals(() => visuals++);
  player.setSubtune(0);
  node.port.onmessage({ data: { type: 'visualizer', generation: oldGeneration, data: {} } });
  assert.equal(visuals, 0);
  node.port.onmessage({ data: { type: 'visualizer', generation: player.loadGen, data: {} } });
  assert.equal(visuals, 1);
});
test('explicit search selection is stable after the visible filter changes', async () => {
  const page = await ui();
  page.release();
  page.run(
    `files = [{name:'Alpha.sid', arrayBuffer: async () => valid.buffer}, {name:'Beta.sid', arrayBuffer: async () => valid.buffer}]`
  );
  await page.run('addUserFiles(files, false)');
  page.elements.get('library-search').value = 'Alpha';
  await page.run("startWebScope('visible')");
  assert.equal(page.run('listeningQueue.items.length'), 1);
  page.elements.get('library-search').value = 'Beta';
  page.run('refreshPlaylistUI()');
  assert.match(page.run('listeningQueue.current.trackID'), /Alpha/);
});
test('reselecting one moved file keeps the old identity until the user accepts its audit preview', async () => {
  const page = await ui();
  page.release();
  page.run(
    `trackList=[];currentIdx=-1;files=[{name:'A.sid',webkitRelativePath:'Old/A.sid',arrayBuffer:async()=>valid.buffer}]`
  );
  await page.run('addUserFiles(files,false);');
  await page.run('loadTrack(0,false)');
  const id = page.run('trackList[0].id');
  page.run(
    `trackList=[];currentIdx=-1;pendingWebRestore=true;files=[{name:'A.sid',webkitRelativePath:'Moved/A.sid',arrayBuffer:async()=>valid.buffer}]`
  );
  await page.run('addUserFiles(files,true)');
  assert.notEqual(page.run('trackList[0].id'), id);
  assert.equal(page.run('webListeningStore.document.catalog[0].path'), 'Old/A.sid');
  assert.equal(page.run('webListeningStore.document.catalog[1].path'), 'Moved/A.sid');
  assert.equal(page.run('playingState'), false);
});
test('two incoming identical copies cannot both relink to one old identity', async () => {
  const page = await ui();
  page.release();
  page.run(
    `trackList=[];currentIdx=-1;files=[{name:'A.sid',webkitRelativePath:'Old/A.sid',arrayBuffer:async()=>valid.buffer}]`
  );
  await page.run('addUserFiles(files,false)');
  const old = page.run('trackList[0].id');
  page.run(
    `trackList=[];currentIdx=-1;pendingWebRestore=true;files=['First','Second'].map(folder=>({name:'A.sid',webkitRelativePath:folder+'/A.sid',arrayBuffer:async()=>valid.buffer}))`
  );
  await page.run('addUserFiles(files,false)');
  assert.equal(page.run('trackList.length'), 2);
  assert.notEqual(page.run('trackList[0].id'), old);
  assert.notEqual(page.run('trackList[1].id'), old);
  assert.notEqual(page.run('trackList[0].id'), page.run('trackList[1].id'));
});

test('file drops retain readable files when legacy entry URLs fail after the drag store closes', async () => {
  const page = await ui();
  const result =
    await page.run(`(async()=>{const file={name:'Fallback.sid',arrayBuffer:async()=>valid.buffer};
    const dt={files:[file],items:[{kind:'file',getAsFile:()=>file,webkitGetAsEntry:()=>({isFile:true,fullPath:'/Folder/Fallback.sid',file:(_ok,fail)=>queueMicrotask(()=>{dt.files=[];fail(Error('Malformed legacy URI'));})})}]};
    const result=await collectDroppedFiles(dt);return{count:result.files.length,same:result.files[0]===file,
      path:droppedPaths.get(file),failed:result.unreadable.length};})()`);
  assert.equal(result.count, 1);
  assert.equal(result.same, true);
  assert.equal(result.path, 'Folder/Fallback.sid');
  assert.equal(result.failed, 0);
});

test('directory drop handles are captured before awaiting and retain relative nested paths', async () => {
  const page = await ui();
  const result =
    await page.run(`(async()=>{const file={name:'Nested.sid',arrayBuffer:async()=>valid.buffer};
    const leaf={kind:'file',name:'Nested.sid',getFile:async()=>file},folder={kind:'directory',name:'Folder',async *values(){yield leaf;}};
    let captured=0;const dt={files:[],items:[{kind:'file',getAsFileSystemHandle:()=>{captured++;return Promise.resolve(folder);}}]};
    const task=collectDroppedFiles(dt);const immediate=captured;const result=await task;return{immediate,count:result.files.length,path:droppedPaths.get(file)};})()`);
  assert.equal(result.immediate, 1);
  assert.equal(result.count, 1);
  assert.equal(result.path, 'Folder/Nested.sid');
});

test('modern directory drops keep earlier files and siblings after traversal failures', async () => {
  const page = await ui();
  const result = await page.run(`(async () => {
    const leaf = name => ({kind:'file', name, getFile: async () => ({name})});
    const blocked = {kind:'directory', name:'Locked', async *values() { throw Error('unreadable'); }};
    const folder = {kind:'directory', name:'Folder', async *values() {
      yield leaf('First.sid'); yield blocked; yield leaf('Last.sid'); throw Error('iterator failed');
    }};
    const direct = {name:'Direct.sid'};
    return JSON.stringify(await collectDroppedFiles({files:[direct], items:[
      {kind:'file', getAsFileSystemHandle:async () => folder}, {kind:'file', getAsFile:() => direct},
    ]}));
  })()`);
  const { files, unreadable } = JSON.parse(result);
  assert.deepEqual(
    files.map((file) => file.name),
    ['First.sid', 'Last.sid', 'Direct.sid']
  );
  assert.deepEqual(unreadable, ['Folder/Locked', 'Folder']);
});

test('an empty legacy fallback preserves a modern directory read error', async () => {
  const page = await ui();
  const result = await page.run(`(async () => {
    const handle = {kind:'directory', name:'Locked', async *values() { throw Error('unreadable'); }};
    const entry = {isDirectory:true, fullPath:'/Locked', createReader:() => ({readEntries:ok => ok([])})};
    return JSON.stringify(await collectDroppedFiles({items:[
      {kind:'file', getAsFileSystemHandle:async () => handle, webkitGetAsEntry:() => entry},
    ]}));
  })()`);
  assert.deepEqual(JSON.parse(result), { files: [], unreadable: ['Locked'] });
});

test('legacy directory drop shows a partial import warning after loading the readable files', async () => {
  const page = await ui();
  page.release();
  await page.run(`(async () => {
    trackList = []; currentIdx = -1;
    const file = (name) => ({name, arrayBuffer: async () => valid.buffer});
    const leaf = (name) => ({isFile:true, fullPath:'/Folder/'+name, file:ok => ok(file(name))});
    const blocked = {isDirectory:true, fullPath:'/Folder/Locked', createReader:() => ({
      readEntries:(_ok, fail) => fail(Error('unreadable'))
    })};
    const folder = {isDirectory:true, fullPath:'/Folder', createReader() {
      const batches = [[leaf('First.sid'), blocked, leaf('Last.sid')], []];
      return { readEntries:ok => ok(batches.shift()) };
    }};
    await handleDroppedFiles({preventDefault() {}, dataTransfer:{files:[file('Direct.sid')], items:[
      {kind:'file', webkitGetAsEntry:() => folder},
    ]}});
  })()`);
  assert.deepEqual(
    JSON.parse(page.run('JSON.stringify(trackList.map(track => track.sourcePath))')),
    ['Folder/First.sid', 'Folder/Last.sid', 'Direct.sid']
  );
  assert.equal(page.elements.get('drop-warning').hidden, false);
  assert.match(page.elements.get('drop-warning').textContent, /Folder\/Locked/);
});

test('Open Folder clears drop warnings and suppresses a late warning from an older drop', async () => {
  const page = await ui();
  page.release();
  await page.run(`(async () => {
    function failedDrop(fullPath, readEntries) {
      return handleDroppedFiles({preventDefault() {}, dataTransfer:{files:[], items:[
        {kind:'file', webkitGetAsEntry:() => ({isDirectory:true, fullPath, createReader:() => ({readEntries})})},
      ]}});
    }
    await failedDrop('/Initial', (_ok, fail) => fail(Error('unreadable')));
    window.fixtureDrop = failedDrop;
  })()`);
  const warning = page.elements.get('drop-warning');
  const picker = page.elements.get('folder-input').listeners.change;
  const selection = () => picker({ target: { files: [{ name: 'Retry.txt' }], value: 'fixture' } });
  assert.equal(warning.hidden, false);
  selection();
  assert.equal(warning.hidden, true, 'Ordnerauswahl räumt die bisherige Warnung auf');

  const olderReadStarted = page.run(
    'new Promise(resolve => window.markOlderReadStarted = resolve)'
  );
  const olderDrop = page.run(`window.fixtureDrop('/Older', (_ok, fail) => {
    window.finishOlderDrop = () => fail(Error('unreadable'));
    window.markOlderReadStarted();
  })`);
  await olderReadStarted;
  selection();
  page.run('window.finishOlderDrop()');
  await olderDrop;
  assert.equal(warning.hidden, true, 'Überholter Drop setzt die Warnung nicht erneut');
});

test('a late folder drop cannot import or replace a newer playback selection', async () => {
  const page = await ui();
  page.release();
  const result = await page.run(`(async () => {
    trackList = []; currentIdx = -1;
    const file = (name) => ({name, arrayBuffer: async () => valid.buffer});
    const drop = (dataTransfer) => handleDroppedFiles({preventDefault() {}, dataTransfer});
    let finishTraversal;
    const slowHandle = new Promise((resolve) => { finishTraversal = resolve; });
    const older = drop({items:[{kind:'file', getAsFileSystemHandle:() => slowHandle}]});
    await drop({files:[file('Newer.sid')]});
    finishTraversal({kind:'file', name:'Older.sid', getFile:async () => file('Older.sid')});
    await older;
    return JSON.stringify({loaded:trackList.map(track => track.sourcePath), current:trackList[currentIdx].sourcePath});
  })()`);
  assert.deepEqual(JSON.parse(result), { loaded: ['Newer.sid'], current: 'Newer.sid' });
});

test('a folder picker can select its track while a drop is waiting for audio setup', async () => {
  const page = await ui();
  const olderDrop = page.run(`
    trackList = []; currentIdx = -1;
    handleDroppedFiles({preventDefault() {}, dataTransfer: {
      files: [{name: 'Older.sid', arrayBuffer: async () => valid.buffer}],
    }})
  `);
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.run('!!player.audioSetupPromise'), true);

  const newer = sid([0xea, 0x60]);
  page.elements.get('folder-input').listeners.change({
    target: {
      files: [{ name: 'Newer.sid', arrayBuffer: async () => newer.buffer }],
      value: 'fixture',
    },
  });
  await new Promise((resolve) => setImmediate(resolve));
  const currentBeforeAudioReady = page.run('trackList[currentIdx].sourcePath');
  page.release();
  await olderDrop;
  await new Promise((resolve) => setImmediate(resolve));

  assert.equal(currentBeforeAudioReady, 'Newer.sid');
  assert.equal(page.run("player.workletNode.messages.filter(m => m.type === 'play').length"), 1);
  const loaded = page.run("player.workletNode.messages.find(m => m.type === 'load').data");
  assert.deepEqual(loaded, newer);
  assert.equal(page.run('playingState'), true);
});

test('a newer folder picker cancels pending drop autoplay while its files are still reading', async () => {
  const page = await ui();
  const olderDrop = page.run(`
    trackList = []; currentIdx = -1;
    handleDroppedFiles({preventDefault() {}, dataTransfer: {
      files: [{name: 'Older.sid', arrayBuffer: async () => valid.buffer}],
    }})
  `);
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.run('!!player.audioSetupPromise'), true);

  let finishReading;
  const contents = new Promise((resolve) => {
    finishReading = resolve;
  });
  page.elements.get('folder-input').listeners.change({
    target: { files: [{ name: 'Newer.sid', arrayBuffer: () => contents }], value: 'fixture' },
  });
  page.release();
  await olderDrop;
  const playsBeforeRead = page.run(
    "player.workletNode.messages.filter(m => m.type === 'play').length"
  );
  const playingBeforeRead = page.run('playingState');
  finishReading(sid([0xea, 0x60]).buffer);
  await new Promise((resolve) => setImmediate(resolve));

  assert.equal(playsBeforeRead, 0);
  assert.equal(playingBeforeRead, false);
  assert.equal(page.run('trackList[currentIdx].sourcePath'), 'Newer.sid');
  assert.equal(page.run("player.workletNode.messages.filter(m => m.type === 'play').length"), 1);
});

test('a picker cancels pending drop autoplay while an audit is saving history', async () => {
  const page = await ui();
  const olderDrop = page.run(`
    trackList = []; currentIdx = -1;
    handleDroppedFiles({preventDefault() {}, dataTransfer: {
      files: [{name: 'Older.sid', arrayBuffer: async () => valid.buffer}],
    }})
  `);
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.run('!!player.audioSetupPromise'), true);

  const auditing = page.run(`
    let finishHistory;
    const historyGate = new Promise(resolve => { finishHistory = resolve; });
    webHistoryStore.save = () => historyGate;
    auditUI.report = { tracks: [] };
    auditUI.selected.add('selected');
    auditWebCollection = async () => ({ tracks: [] });
    repairWebAudit = before => {
      const result = collectionClone(before);
      result[0].favorites = ['repaired'];
      return result;
    };
    webPersonalStorage.apply = async () => {};
    applyWebAudit();
  `);
  assert.equal(page.run('webCollectionBusy'), false);

  let finishReading;
  const contents = new Promise((resolve) => {
    finishReading = resolve;
  });
  page.elements.get('folder-input').listeners.change({
    target: { files: [{ name: 'Newer.sid', arrayBuffer: () => contents }], value: 'fixture' },
  });
  page.release();
  await olderDrop;
  const countPlays = () =>
    page.run("player.workletNode.messages.filter(m => m.type === 'play').length");
  const playsDuringAudit = countPlays();
  page.run('finishHistory()');
  await auditing;
  const playsAfterAudit = countPlays();

  finishReading(sid([0xea, 0x60]).buffer);
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(playsDuringAudit, 0);
  assert.equal(playsAfterAudit, 0);
  assert.equal(page.run('trackList[currentIdx].sourcePath'), 'Newer.sid');
  assert.equal(countPlays(), 1);
});

async function startDelayedDrop(page, { includeDamaged = false } = {}) {
  const pending = page.run(`
    let startReading, finishReading;
    const reading = new Promise(resolve => { startReading = resolve; });
    const contents = new Promise(resolve => { finishReading = resolve; });
    const slow = {name:'Delayed.sid', arrayBuffer:() => { startReading(); return contents; }};
    const damaged = {name:'Damaged.sid', arrayBuffer:async () => new ArrayBuffer(0)};
    const files = ${includeDamaged} ? [damaged, slow] : [slow];
    handleDroppedFiles({preventDefault() {}, dataTransfer:{files}})
  `);
  await page.run('reading');
  return () => {
    page.run('finishReading(valid.buffer)');
    return pending;
  };
}

test('clearing the library discards an unfinished import and its autoplay', async () => {
  const page = await ui();
  page.release();
  seedSequenceFiles(page);
  await page.run('loadTrack(0, false)');
  const finish = await startDelayedDrop(page);
  page.elements.get('clear-library').listeners.click();
  await finish();
  assert.deepEqual(Array.from(page.run('webListeningStore.document.libraryIDs')), []);
  assert.equal(page.run('trackList.length'), 0);
  assert.equal(page.run('webListeningStore.document.session'), null);
  assert.equal(page.run('webListeningStore.document.queue'), null);
  assert.equal(page.run('currentIdx'), -1);
  assert.equal(page.run('player.playing'), false);
});

test('a text drop leaves an unfinished file import and its autoplay intact', async () => {
  const page = await ui();
  page.release();
  page.run('trackList = []; currentIdx = -1');
  const finish = await startDelayedDrop(page);
  await page.run(`handleDroppedFiles({preventDefault() {}, dataTransfer:{
    files:[], items:[{kind:'string', type:'text/uri-list'}]
  }})`);
  await finish();
  assert.equal(page.run('trackList[currentIdx]?.sourcePath'), 'Delayed.sid');
  assert.equal(page.run('player.playing'), true);
});

test(
  'a superseded drop abandons files and diagnostics while reading file contents',
  { timeout: 2000 },
  async () => {
    const page = await ui();
    page.release();
    page.run('trackList = []; currentIdx = -1');
    const finish = await startDelayedDrop(page, { includeDamaged: true });
    await page.run(`handleDroppedFiles({preventDefault() {}, dataTransfer:{
      files:[{name:'Newer.sid', arrayBuffer:async () => valid.buffer}]
    }})`);
    assert.equal(page.run('trackList[currentIdx]?.sourcePath'), 'Newer.sid');
    assert.equal(page.run('player.playing'), true);
    await finish();
    assert.deepEqual(Array.from(page.run('trackList.map(t => t.sourcePath)')), ['Newer.sid']);
    assert.equal(page.run('webAuditImportIssues.length'), 0);
  }
);

test('only the latest seek completion can resume the listening clock', async () => {
  const mock = audioMock(),
    player = new SidPlayer();
  mock.release();
  await player.loadBuffer(sid());
  await player.play('fixture');
  player.seek(200);
  const first = player.seekRequest;
  player.seek(300);
  const second = player.seekRequest;
  const node = mock.nodes[0];
  node.port.onmessage({
    data: { type: 'seekComplete', generation: player.loadGen, request: first },
  });
  assert.equal(player.seeking, true);
  node.port.onmessage({
    data: { type: 'seekComplete', generation: player.loadGen - 1, request: second },
  });
  assert.equal(player.seeking, true);
  node.port.onmessage({
    data: { type: 'seekComplete', generation: player.loadGen, request: second },
  });
  assert.equal(player.seeking, false);
  player.setClockMode('ntsc');
  assert.equal(player.seeking, true);
  await player.loadBuffer(sid());
  assert.equal(player.seeking, false);
});

test('a note editor keeps its original subtune when playback changes behind the dialog', async () => {
  const model = await ui();
  model.run(
    "valid[15]=3;trackList=[{id:'one',name:'One',buffer:valid,isUser:true}];webListeningStore.document.catalog=[{id:'one',path:'A/One.sid',fingerprint:'123456789abcdef0',size:valid.length,name:'One',subtunesCount:3}]"
  );
  await model.run('loadTrack(0,false)');
  model.run(
    "openWebHistoryEditor('note');setSubtune(2);document.getElementById('history-note-scope').value='file';document.getElementById('history-note-scope').listeners.change();document.getElementById('history-note-scope').value='subtune';document.getElementById('history-note-scope').listeners.change()"
  );
  assert.equal(model.run('historyEditor.reference.subtune'), 0);
});

test('collection apply during initial audio setup invalidates the old play and resumes the requested playback once', async () => {
  const page = await ui();
  await page.run(`trackList=[{id:'one',name:'One',buffer:valid,isUser:true}];
    webListeningStore.document.catalog=[{id:'one',path:'A/One.sid',fingerprint:'123456789abcdef0',md5:collectionMD5(valid),size:valid.length,name:'One',subtunesCount:1}];
    webListeningStore.document.libraryIDs=['one']; loadTrack(0,false)`);
  page.run(`collectionUI.document=emptyCollectionDocument();collectionUI.document.favorites=[{path:'A/One.sid',md5:collectionMD5(valid)}];
    $('collection-dialog').showModal();refreshCollectionPreview();renderCollectionUI()`);
  const oldPlay = page.elements.get('play-btn').listeners.click();
  assert.equal(page.run('playingState'), true);
  assert.equal(page.run('player.playing'), false);
  const importing = page.run('applyCollectionImport()');
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setImmediate(resolve));
  assert.equal(page.run('webListeningStore.document.favorites.includes("one")'), true);
  assert.equal(page.run('webCollectionBusy'), true);
  page.release();
  await Promise.all([oldPlay, importing]);
  assert.equal(page.run('player.playing'), true);
  assert.equal(page.run('playingState'), true);
  assert.equal(page.run('player.workletNode.messages.filter(m=>m.type==="play").length'), 1);
});

test('collection audit repairs moved references while playing and resumes audio', async () => {
  const page = await ui();
  const { listeningFileFingerprint } = webModules(['listening']);
  const fingerprint = listeningFileFingerprint(sid());
  page.release();
  await page.run(`trackList=[{id:'new',sourcePath:'New/One.sid',name:'One',buffer:valid,isUser:true}];
    const fingerprint='${fingerprint}', md5=collectionMD5(valid);
    webListeningStore.document.catalog=[
      {id:'old',path:'Old/One.sid',name:'One',fingerprint,md5,size:valid.length,subtunesCount:1},
      {id:'new',path:'New/One.sid',name:'One',fingerprint,md5,size:valid.length,subtunesCount:1}
    ];
    webListeningStore.document.libraryIDs=['old','new'];
    webListeningStore.document.favorites=['old'];
    loadTrack(0,false)`);
  await page.elements.get('play-btn').listeners.click();
  assert.equal(page.run('player.playing'), true);
  page.elements.get('audit-open').listeners.click();
  await page.elements.get('audit-start').listeners.click();
  const row = page.elements
    .get('audit-rows')
    .children.find((element) => element.children.some((child) => child.tagName === 'label'));
  const checkbox = row.children.find((element) => element.tagName === 'label').children[0];
  checkbox.checked = true;
  checkbox.listeners.change();
  await page.elements.get('audit-apply').listeners.click();
  assert.equal(page.run('webListeningStore.document.favorites[0]'), 'new');
  assert.equal(page.run('player.playing'), true);
  assert.equal(page.run('player.workletNode.messages.filter(m=>m.type==="play").length'), 2);
});

test('a delayed close event from the previous dialog cannot invalidate a newly opened preview', async () => {
  const page = await ui(),
    dialog = page.elements.get('collection-dialog');
  page.elements.get('collection-open').listeners.click();
  page.run('collectionUI.document=emptyCollectionDocument();refreshCollectionPreview()');
  const generation = page.run('collectionUI.generation');
  dialog.listeners.close();
  assert.equal(page.run('collectionUI.generation'), generation);
  assert.equal(page.run('collectionUI.preview!=null'), true);
  dialog.open = false;
  dialog.listeners.close();
  assert.equal(page.run('collectionUI.document'), null);
  assert.equal(page.run('collectionUI.generation'), generation + 1);
});

test('analysis mask is copied and reaches a new audio node before the buffered seek and play', async () => {
  const mock = audioMock(),
    player = new SidPlayer(),
    mask = Array(9).fill(false);
  mask[4] = true;
  assert.equal(player.setMutedChannels(mask), true);
  mask[4] = false;
  await player.loadBuffer(sid());
  player.seek(12);
  const pending = player.play('fixture');
  mock.release();
  await pending;
  const messages = mock.nodes[0].messages,
    mute = messages.findIndex((m) => m.type === 'setMutedChannels');
  assert.equal(messages[mute].muted[4], true);
  assert(mute < messages.findIndex((m) => m.type === 'seek'));
  assert(mute < messages.findIndex((m) => m.type === 'play'));
});
test('clearing and reselecting the library keeps analysis callbacks and ignores an invisible solo', async () => {
  const page = await ui();
  page.run(`valid[5]=4;valid[0x7a]=0x42;valid[0x7b]=0x44;
    trackList=[{id:'one',name:'One',buffer:valid,isUser:true}];
    webListeningStore.document.catalog=[{id:'one',path:'One.sid',name:'One',fingerprint:'123456789abcdef0',size:valid.length,subtunesCount:1}];
    webListeningStore.document.libraryIDs=['one'];`);
  await page.run('loadTrack(0,false)');
  assert.deepEqual(Array.from(page.run('activeWebSIDChips()')), [0, 1, 2]);
  page.run('webAnalysisMix.toggleSolo(8);applyWebAnalysisMix()');
  page.elements.get('clear-library').listeners.click();
  page.run(`valid[5]=2;valid[0x7a]=0;valid[0x7b]=0;
    trackList=[{id:'two',name:'Two',buffer:valid,isUser:true}];
    webListeningStore.document.catalog.push({id:'two',path:'Two.sid',name:'Two',fingerprint:'abcdef0123456789',size:valid.length,subtunesCount:1});
    webListeningStore.document.libraryIDs=['two'];`);
  await page.run('loadTrack(0,false)');
  assert.deepEqual(Array.from(page.run('activeWebSIDChips()')), [0]);
  assert.deepEqual(Array.from(page.run('player.mutedChannels.slice(0,3)')), [false, false, false]);
  assert.equal(page.run('webAnalysisMix.soloChannels.has(8)'), true);
  assert.equal(page.run('typeof player.visualCallback'), 'function');
});

function seedSequenceFiles(page) {
  page.run(`trackList=[{id:'one',name:'One',buffer:valid,isUser:true},{id:'two',name:'Two',buffer:valid,isUser:true}];
    webListeningStore.document.catalog=trackList.map(t=>({id:t.id,path:t.name+'.sid',name:t.name,fingerprint:'123456789abcdef0',size:valid.length,subtunesCount:1}));
    webListeningStore.document.libraryIDs=['one','two'];`);
}
test('ending a queue during its pending start prevents late queue restoration', async () => {
  const page = await ui();
  seedSequenceFiles(page);
  const pending = page.run('startWebScope("library")');
  for (let i = 0; i < 4; i++) await Promise.resolve();
  page.elements.get('end-queue').listeners.click();
  page.release();
  await pending;
  assert.equal(page.run('listeningQueue'), null);
  assert.equal(page.run('webListeningStore.document.queue'), null);
  assert.equal(page.run('player.playing'), false);
});
test('ending a queue during pending navigation prevents copying the old queue back', async () => {
  const page = await ui();
  seedSequenceFiles(page);
  await page.run('loadTrack(0,false)');
  const pending = page.run('advanceWebQueue(true,true)');
  for (let i = 0; i < 4; i++) await Promise.resolve();
  page.elements.get('end-queue').listeners.click();
  page.release();
  await pending;
  assert.equal(page.run('listeningQueue'), null);
  assert.equal(page.run('webListeningStore.document.queue'), null);
});
test('clearing the library invalidates a pending queue start and its saved queue', async () => {
  const page = await ui();
  seedSequenceFiles(page);
  const pending = page.run('startWebScope("library")');
  for (let i = 0; i < 4; i++) await Promise.resolve();
  page.elements.get('clear-library').listeners.click();
  page.release();
  await pending;
  assert.equal(page.run('listeningQueue'), null);
  assert.equal(page.run('webListeningStore.document.queue'), null);
  assert.equal(page.run('trackList.length'), 0);
});
