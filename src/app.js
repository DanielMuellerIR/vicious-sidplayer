const { applyWebLocalization, t, webProblem } = require('./localization.js');
const accessibility = require('./accessibility.js');
const analysisUI = require('./analysis-ui.js');
const audioAssets = require('./audio-assets');
const auditView = require('./collection-audit-ui.js');
const audit = require('./collection-audit.js');
const collectionView = require('./collection-ui.js');
const collectionData = require('./collection.js');
const historyView = require('./history-ui.js');
const libraryView = require('./listening-ui.js');
const listeningData = require('./listening.js');
const sid = require('./sid');

// Verbindet Web Audio, Dateiauswahl, Playlist und Visualisierung.

// Format seconds as M:SS
function fmtTime(sec) {
  const s = Math.max(0, Math.floor(sec));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

// SID waveform bitmasks
const WF_TRI = 0x10;
const WF_SAW = 0x20;
const WF_PULSE = 0x40;
const WF_NOISE = 0x80;

// Computes procedural waveform sample (-1..1) at phase frac (0..1)
function sidWaveSample(frac, wf, duty) {
  if (wf & WF_NOISE) return Math.random() * 2 - 1;
  if (wf & WF_PULSE) return frac < duty ? 1 : -1;
  if (wf & WF_SAW) return 2 * frac - 1;
  if (wf & WF_TRI) return frac < 0.5 ? 4 * frac - 1 : 3 - 4 * frac;
  return 0;
}

function wfName(wf) {
  if (wf & WF_NOISE) return 'NOI';
  if (wf & WF_PULSE) return 'PUL';
  if (wf & WF_SAW) return 'SAW';
  if (wf & WF_TRI) return 'TRI';
  return '---';
}

const SCRUB_MAX = 360; // Fallback ohne bekannte Dateilänge.
function currentWebDuration() {
  return listeningData.listeningSIDDuration(currentMetadata, currentSubtune) ?? SCRUB_MAX;
}
function refreshWebDuration() {
  positionScrubber.max = String(currentWebDuration());
  timeTotal.textContent = fmtTime(currentWebDuration());
  accessibility.refreshWebMediaAccessibility();
  timeTotal.title =
    listeningData.listeningSIDDuration(currentMetadata, currentSubtune) === null
      ? t('Fallback duration')
      : t('Duration embedded in the SID file');
}

applyWebLocalization(document);

// ─── DOM References ─────────────────────────────────────────────────────────
const $ = (id) => document.getElementById(id);
const playerEl = $('player');
const trackSelect = $('track-select');
const fileInput = $('file-input');
const folderInput = $('folder-input');
const autoNextCheck = $('auto-next');
const subtuneControls = $('subtune-controls');
const subtuneLabel = $('subtune-label');
const prevSubtuneBtn = $('prev-subtune');
const nextSubtuneBtn = $('next-subtune');
const playBtn = $('play-btn');
const timeCurrent = $('time-current');
const positionScrubber = $('position-scrubber');
const timeTotal = $('time-total');
const volumeSlider = $('volume-slider');
const trackListContainer = $('track-list');
const metaTitle = $('meta-title');
const metaAuthor = $('meta-author');
const metaInfo = $('meta-info');
const clockSelect = $('clock-mode');
const metaClock = $('meta-clock');
const errorDisplay = $('error-display');
const dropWarning = $('drop-warning');
const themeBtn = $('theme-btn');
const footerState = $('footer-state');
const canvas = $('oscilloscope');
const folderLabel = $('folder-label');

// ─── Setup folder picker directory attributes ────────────────────────────────
if (folderInput) {
  folderInput.setAttribute('webkitdirectory', '');
  folderInput.setAttribute('directory', '');
}

// ─── Player State ───────────────────────────────────────────────────────────
const player = new sid.SidPlayer();
let trackList = []; // Array of { id, name, composer, year, isUser, buffer, base64Key }
let currentIdx = -1;
let currentSubtune = 0;
let totalSubtunesCount = 1;
let currentMetadata = null;
let playingState = false;
let userVolume = 0.3;
let trackLoadGeneration = 0;
let playbackGeneration = 0;
let webListeningStore;
let listeningQueue = null;
let pendingWebRestore = false;
let webAdvanceInProgress = false;
let lastWebSessionBucket = -1;

// Scrubber seeking state
let isSeeking = false;
let seekTimer = null;

// Oscilloscope visualizer state
let phases = [0, 0, 0];
let traceColors = ['#00f0ff', '#a3e635', '#ec4899'];
const lastVisuals = {
  envelopes: [0, 0, 0],
  frequencies: [0, 0, 0],
  gates: [0, 0, 0],
  waveforms: [0, 0, 0],
  pulsewidths: [0.5, 0.5, 0.5],
  playtime: 0,
};

// No built-in tracks — all SIDs come from user via drag & drop or file picker
trackList = [];
$('player').inert = true;
const webListeningReady = libraryView.initializeListeningUI().then(() => {
  $('player').inert = false;
  refreshWebDuration();
  refreshPlaylistUI();
});

// ─── Event Listeners ────────────────────────────────────────────────────────
$('load-sid').addEventListener('click', () => fileInput.click());
folderLabel.addEventListener('click', () => folderInput.click());
fileInput.addEventListener('change', importPickedFiles);
folderInput.addEventListener('change', importPickedFiles);

let fileSelectionRevision = 0;
let fileImportQueue = Promise.resolve();
let pendingFileAutoplay = null;
function beginFileSelection() {
  dropWarning.hidden = true;
  // Eine Bibliotheksprüfung kann die UI-Generation erhöhen, bevor sie Audio anhält.
  if (pendingFileAutoplay === player.playGen && !player.playing) {
    ++playbackGeneration;
    player.stop();
    setPlayingUI(false);
  }
  // Prüfungen und Sammlungsimporte warten nur auf die aktuelle Auswahl.
  fileImportQueue = Promise.resolve();
  return ++fileSelectionRevision;
}

function importPickedFiles(e) {
  player.resumeContext();
  const files = Array.from(e.target.files || []);
  if (files.length) {
    addUserFiles(files, true, beginFileSelection());
  }
  e.target.value = '';
}

trackSelect.addEventListener('change', (e) => {
  const val = e.target.value;
  if (val !== '') {
    loadTrack(Number(val), true);
  }
});

volumeSlider.addEventListener('input', (e) => {
  userVolume = Number(e.target.value);
  player.setVolume(userVolume);
  accessibility.refreshWebMediaAccessibility();
});

playBtn.addEventListener('click', async () => {
  if (currentIdx === -1 || playBtn.disabled) return;
  const generation = ++playbackGeneration;
  if (playingState) {
    player.stop();
    setPlayingUI(false);
  } else {
    try {
      player.resumeContext();
      setPlayingUI(true);
      await player.play(audioAssets.workletURL);
      if (generation === playbackGeneration) setPlayingUI(player.playing);
    } catch (err) {
      if (generation !== playbackGeneration) return;
      showError(webProblem(err, 'Could not start playback.'));
      setPlayingUI(false);
    }
  }
});

positionScrubber.addEventListener('input', (e) => {
  isSeeking = true;
  const target = Number(e.target.value);
  timeCurrent.textContent = fmtTime(target);

  if (seekTimer) clearTimeout(seekTimer);
  seekTimer = setTimeout(() => {
    historyView.seekWebPlayback(target);
    lastVisuals.playtime = target;
    isSeeking = false;
    seekTimer = null;
  }, 120);
});

prevSubtuneBtn.addEventListener('click', () => {
  if (totalSubtunesCount <= 1) return;
  const prev = (currentSubtune - 1 + totalSubtunesCount) % totalSubtunesCount;
  setSubtune(prev);
});

nextSubtuneBtn.addEventListener('click', () => {
  if (totalSubtunesCount <= 1) return;
  const next = (currentSubtune + 1) % totalSubtunesCount;
  setSubtune(next);
});

// Keyboard Shortcuts
window.addEventListener('keydown', (e) => {
  if (
    e.defaultPrevented ||
    e.isComposing ||
    e.ctrlKey ||
    e.altKey ||
    e.metaKey ||
    document.querySelector('dialog[open]') ||
    document.activeElement?.isContentEditable
  )
    return;
  if (
    document.activeElement &&
    ['INPUT', 'SELECT', 'TEXTAREA', 'BUTTON'].includes(document.activeElement.tagName)
  )
    return;

  const key = e.key.toLowerCase();

  // Space -> Play/Stop
  if (e.key === ' ' || e.key === 'Spacebar') {
    e.preventDefault();
    if (!playBtn.disabled) playBtn.click();
  }

  // M -> Mute/Unmute
  if (key === 'm') {
    e.preventDefault();
    if (volumeSlider.value > 0) {
      volumeSlider.dataset.prevVal = volumeSlider.value;
      volumeSlider.value = 0;
      player.setVolume(0);
    } else {
      const prevVal = volumeSlider.dataset.prevVal || 0.3;
      volumeSlider.value = prevVal;
      player.setVolume(Number(prevVal));
    }
  }

  accessibility.refreshWebMediaAccessibility();

  // Left/Right -> seek 5s
  if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
    e.preventDefault();
    if (currentIdx === -1) return;
    const diff = e.key === 'ArrowLeft' ? -5 : 5;
    const pt = Math.max(0, Math.min(currentWebDuration(), lastVisuals.playtime + diff));
    historyView.seekWebPlayback(pt);
    lastVisuals.playtime = pt;
    positionScrubber.value = pt;
    timeCurrent.textContent = fmtTime(pt);
    accessibility.refreshWebMediaAccessibility();
  }

  // Up/Down -> change tracks
  if (e.key === 'ArrowUp' || e.key === 'ArrowDown') {
    e.preventDefault();
    if (trackList.length <= 1) return;
    libraryView.advanceWebQueue(e.key !== 'ArrowUp', playingState);
  }
});

// ─── Drag and Drop ──────────────────────────────────────────────────────────
const droppedPaths = new WeakMap();
let dragDepth = 0;
window.addEventListener('dragenter', (e) => {
  e.preventDefault();
  dragDepth++;
  playerEl.classList.add('drag-over');
});
window.addEventListener('dragover', (e) => {
  e.preventDefault();
  e.dataTransfer.dropEffect = 'copy';
});
window.addEventListener('dragleave', (e) => {
  e.preventDefault();
  dragDepth--;
  if (dragDepth <= 0) {
    dragDepth = 0;
    playerEl.classList.remove('drag-over');
  }
});
window.addEventListener('drop', handleDroppedFiles);

async function handleDroppedFiles(e) {
  e.preventDefault();
  dragDepth = 0;
  playerEl.classList.remove('drag-over');
  const transfer = e.dataTransfer;
  if (
    !transfer?.files?.length &&
    !Array.from(transfer?.items || []).some((item) => item.kind === 'file')
  )
    return;
  player.resumeContext();
  const revision = beginFileSelection();

  const { files, unreadable } = await collectDroppedFiles(transfer);
  if (revision !== fileSelectionRevision) return;
  const sids = files.filter((f) => f.name.toLowerCase().endsWith('.sid'));
  if (unreadable.length) {
    const paths = unreadable.slice(0, 5).join(', ');
    const remaining = unreadable.length > 5 ? ` (+${unreadable.length - 5})` : '';
    dropWarning.textContent = t(
      'Could not read: {paths}{remaining}. Use Open Folder to try again.',
      {
        paths,
        remaining,
      }
    );
    dropWarning.hidden = false;
  } else if (files.length && !sids.length) {
    showError(t('No .sid files found in drop.'));
  }
  try {
    if (sids.length) {
      // Das globale Drop-Ereignis kann vor dem Initialisieren der Bibliothek ankommen.
      await webListeningReady;
      if (revision === fileSelectionRevision) await addUserFiles(sids, true, revision);
    }
  } catch (error) {
    if (revision === fileSelectionRevision)
      showError(webProblem(error, 'Could not import the dropped files.'));
  }
}

function readDropValue(read) {
  try {
    return read();
  } catch (_) {
    return undefined;
  }
}

async function collectDroppedFiles(dt) {
  // Der Drag-Datenspeicher ist nur während des Drop-Handlers lesbar. Alle
  // Zugriffe vor dem ersten await sichern; die alten Entry-URLs scheitern
  // unter file:// in manchen Browsern, normale File-Objekte bleiben lesbar.
  const fallback = Array.from(dt.files || []);
  const captured = Array.from(dt.items || [])
    .filter((item) => item.kind === 'file')
    .map((item) => ({
      file: readDropValue(() => item.getAsFile?.()),
      entry: readDropValue(() => item.webkitGetAsEntry?.()),
      handle: Promise.resolve(readDropValue(() => item.getAsFileSystemHandle?.())).catch(
        () => null
      ),
    }));
  if (!captured.length) return { files: fallback, unreadable: [] };
  const files = [];
  const unreadable = [];
  const represented = new Set();
  for (const item of captured) {
    const handle = await item.handle;
    let result = { files: [], unreadable: [] };
    if (handle) await walkFileHandle(handle, '', result);
    // Bei einem vollständigen Fehlschlag eine alternative Browser-API versuchen.
    // Teilbäume mit Treffern behalten ihre Dateien und ihre einzelnen Lesefehler.
    if (item.entry && (!handle || (!result.files.length && result.unreadable.length))) {
      const entryResult = { files: [], unreadable: [] };
      await walkEntry(item.entry, entryResult);
      if (entryResult.files.length || entryResult.unreadable.length) result = entryResult;
    }
    if (
      !result.files.length &&
      item.file &&
      !item.entry?.isDirectory &&
      handle?.kind !== 'directory'
    ) {
      if (item.entry?.fullPath)
        droppedPaths.set(
          item.file,
          item.entry.fullPath.startsWith('/') ? item.entry.fullPath.slice(1) : item.entry.fullPath
        );
      result.files.push(item.file);
      result.unreadable.length = 0;
    } else if (!handle && !item.entry) {
      result.unreadable.push(t('Unknown dropped item'));
    }
    if (
      item.file &&
      (result.files.length || item.entry?.isDirectory || handle?.kind === 'directory')
    )
      represented.add(item.file);
    for (const file of result.files) {
      represented.add(file);
      files.push(file);
    }
    for (const path of result.unreadable) unreadable.push(path);
  }
  for (const file of fallback) if (!represented.has(file)) files.push(file);
  return { files, unreadable: [...new Set(unreadable)] };
}

async function walkFileHandle(handle, parent, result) {
  const path = parent ? parent + '/' + handle.name : handle.name;
  try {
    if (handle.kind === 'file') {
      const file = await handle.getFile();
      droppedPaths.set(file, path);
      result.files.push(file);
    } else {
      for await (const child of handle.values()) await walkFileHandle(child, path, result);
    }
  } catch (_) {
    result.unreadable.push(path);
  }
}

async function walkEntry(entry, result) {
  const path = (entry.fullPath || entry.name || t('Unknown dropped item')).replace(/^\//, '');
  try {
    if (entry.isFile) {
      const file = await new Promise((res, rej) => entry.file(res, rej));
      droppedPaths.set(file, path);
      result.files.push(file);
    } else if (entry.isDirectory) {
      const reader = entry.createReader();
      while (true) {
        const batch = await new Promise((res, rej) => reader.readEntries(res, rej));
        if (!batch.length) break;
        for (const child of batch) await walkEntry(child, result);
      }
    }
  } catch (_) {
    result.unreadable.push(path);
  }
}

// ─── Playlist & Loading Controller ──────────────────────────────────────────
function addUserFiles(files, playFirst, revision = fileSelectionRevision) {
  const pending = importUserFiles(files, revision);
  fileImportQueue = pending.catch(() => {});
  // Das Audio-Worklet kann noch laden, während die nächste Auswahl importiert wird.
  return pending.then((index) => {
    if (playFirst && index !== undefined && revision === fileSelectionRevision)
      return loadTrack(index, true, 0, true, revision);
  });
}

async function importUserFiles(files, revision) {
  if (collectionView.webCollectionBusy || revision !== fileSelectionRevision) return;
  const sids = files.filter((f) => f.name.toLowerCase().endsWith('.sid'));
  if (!sids.length) return;
  const imported = [];
  // Auch Lesefehler erst übernehmen, wenn diese Auswahl nach dem Lesen noch aktuell ist.
  const importIssues = new Map(auditView.webAuditImportIssues.map((issue) => [issue.id, issue]));
  for (const file of sids) {
    const sourcePath = file.webkitRelativePath || droppedPaths.get(file) || file.name;
    const issueID = 'import:' + sourcePath;
    try {
      if (file.size > audit.auditMaximumFileBytes) {
        importIssues.set(issueID, {
          id: issueID,
          kind: 'unsupported',
          paths: [sourcePath],
          detail: t('SID files larger than 32 MiB are not read.'),
          canRepair: false,
        });
        continue;
      }
      const readable =
        typeof file.slice === 'function' ? file.slice(0, audit.auditMaximumFileBytes + 1) : file;
      const bytes = new Uint8Array(await readable.arrayBuffer());
      if (revision !== fileSelectionRevision) return;
      if (bytes.byteLength > audit.auditMaximumFileBytes) {
        importIssues.set(issueID, {
          id: issueID,
          kind: 'unsupported',
          paths: [sourcePath],
          detail: t('SID files larger than 32 MiB are not read.'),
          canRepair: false,
        });
        continue;
      }
      if (!bytes.length) throw new Error('Empty SID file');
      importIssues.delete(issueID);
      const fingerprint = listeningData.listeningFileFingerprint(bytes);
      imported.push({ sourcePath, bytes, fingerprint, md5: collectionData.collectionMD5(bytes) });
    } catch (_) {
      importIssues.set(issueID, {
        id: issueID,
        kind: 'damaged',
        paths: [sourcePath],
        detail: t('This SID file could not be read or is empty.'),
        canRepair: false,
      });
    }
    if (revision !== fileSelectionRevision) return;
  }
  // Nur die aktuelle Auswahl darf den Bestand ändern. Bis zur Übernahme
  // aller Titel gibt es ab hier keinen weiteren asynchronen Dateizugriff.
  if (collectionView.webCollectionBusy || revision !== fileSelectionRevision) return;
  const relinking = pendingWebRestore || libraryView.missingWebFileCount() > 0;
  const catalog = webListeningStore.document.catalog;
  const catalogByID = new Map(catalog.map((t) => [t.id, t]));
  const loaded = new Map(trackList.map((t, index) => [t.id, index]));
  const libraryIDs = new Set(webListeningStore.document.libraryIDs);
  let firstAddedIdx = -1;
  auditView.webAuditImportIssues = [...importIssues.values()].slice(-200000);
  for (const { sourcePath, bytes, fingerprint, md5 } of imported) {
    try {
      const exactID = sourcePath + ':' + fingerprint;
      // Ein anderer Pfad bleibt bis zur ausdrücklichen Prüfbericht-Vorschau
      // ein neuer Eintrag; ein eindeutiger Fingerabdruck allein reicht nicht.
      const old = catalogByID.get(exactID);
      const id = old?.id || exactID,
        metadata = sid.parseSidHeader(bytes);
      const item = {
        id,
        path: sourcePath,
        name: sourcePath.replace(/\.sid$/i, ''),
        fingerprint,
        md5,
        size: bytes.length,
        subtunesCount: metadata?.subtunesCount || 1,
      };
      if (old) Object.assign(old, item);
      else {
        catalog.push(item);
        catalogByID.set(id, item);
      }
      libraryIDs.add(id);
      if (!loaded.has(id)) {
        loaded.set(id, trackList.length);
        trackList.push({
          id,
          sourcePath,
          name: item.name,
          isUser: true,
          buffer: bytes,
        });
      }
      if (firstAddedIdx < 0) firstAddedIdx = loaded.get(id);
    } catch (_) {}
  }
  webListeningStore.document.libraryIDs = [...libraryIDs];
  if (historyView.webHistoryStore.document.version === 2 && !historyView.webHistoryStore.readOnly)
    collectionData.bindCollectionHistory(
      historyView.webHistoryStore.document,
      collectionView.webCollectionTracks()
    );
  const restored = pendingWebRestore && (await libraryView.restoreWebListeningAfterImport());
  libraryView.persistWebListening();
  refreshPlaylistUI();
  if (!relinking && !restored && firstAddedIdx >= 0) return firstAddedIdx;
}
function refreshPlaylistUI() {
  libraryView.renderListeningUI();
}

async function loadTrack(
  index,
  autoplay,
  subtune = 0,
  updateListeningQueue = true,
  fileRevision = null
) {
  if (collectionView.webCollectionBusy) return false;
  if (index < 0 || index >= trackList.length) return;
  const generation = ++trackLoadGeneration;
  const playbackIntent = ++playbackGeneration;

  historyView.observeWebHistory(false, true);
  currentIdx = index;
  const track = trackList[index];

  setPlayingUI(false);
  player.stop();
  analysisUI.clearWebLoopMarkers();
  playBtn.disabled = true;
  positionScrubber.disabled = true;
  subtuneControls.style.display = 'none';
  showError(null);

  // Clean scrubber
  Object.assign(lastVisuals, {
    envelopes: [0, 0, 0],
    frequencies: [0, 0, 0],
    gates: [0, 0, 0],
    waveforms: [0, 0, 0],
    pulsewidths: [0.5, 0.5, 0.5],
    chips: null,
    playtime: 0,
  });
  if (seekTimer) clearTimeout(seekTimer);
  seekTimer = null;
  isSeeking = false;
  positionScrubber.value = 0;
  timeCurrent.textContent = '0:00';

  metaTitle.textContent = track.name;
  metaAuthor.textContent = track.composer || t('Unknown Composer');
  metaInfo.textContent = track.year ? `Hewson © ${track.year}` : t('C64 Chiptune');

  // Highlight active row in UI
  const rows = trackListContainer.querySelectorAll('.track-row');
  rows.forEach((r, idx) => {
    if (idx === index) r.classList.add('active');
    else r.classList.remove('active');
  });
  trackSelect.value = String(index);

  try {
    if (track.isUser && track.buffer) {
      await player.loadBuffer(track.buffer, subtune);
    } else {
      // Fallback to URL fetch
      await player.load(track.url || `audio/${track.id}.sid`, subtune);
    }
  } catch (err) {
    if (generation !== trackLoadGeneration) return;
    showError(
      t('Load failed: {reason}', { reason: webProblem(err, 'Could not read the SID file.') })
    );
    return;
  }
  if (generation !== trackLoadGeneration) return false;
  currentSubtune = subtune;
  refreshWebDuration();
  subtuneLabel.textContent = t('SUBTUNE: {index}/{count}', {
    index: subtune + 1,
    count: totalSubtunesCount,
  });
  if (updateListeningQueue) {
    libraryView.makeDefaultWebQueue(index);
    pendingWebRestore = false;
  }
  libraryView.persistWebListening();
  refreshPlaylistUI();

  playBtn.disabled = false;
  positionScrubber.disabled = false;

  if (
    autoplay &&
    playbackIntent === playbackGeneration &&
    (fileRevision === null || fileRevision === fileSelectionRevision)
  ) {
    const playGeneration = ++playbackGeneration;
    let playerGeneration;
    try {
      player.resumeContext();
      setPlayingUI(true);
      const starting = player.play(audioAssets.workletURL);
      playerGeneration = player.playGen;
      if (fileRevision !== null) pendingFileAutoplay = playerGeneration;
      await starting;
      if (generation === trackLoadGeneration && playGeneration === playbackGeneration) {
        setPlayingUI(player.playing);
      }
    } catch (e) {
      if (generation !== trackLoadGeneration || playGeneration !== playbackGeneration) return;
      setPlayingUI(false);
      showError(webProblem(e, 'Could not start playback.'));
      console.error('Autoplay failed:', e);
    } finally {
      if (pendingFileAutoplay === playerGeneration) pendingFileAutoplay = null;
    }
  }
  return generation === trackLoadGeneration;
}

function setPlayingUI(isPlaying) {
  if (!isPlaying) historyView.observeWebHistory(false, true);
  playingState = isPlaying;
  playBtn.textContent = isPlaying ? t('■ STOP') : t('▶ PLAY');
  footerState.textContent = isPlaying ? t('▶ ACTIVE') : t('■ IDLE');
  footerState.style.color = isPlaying ? 'var(--accent-color)' : 'var(--text-color)';
}

function setSubtune(sub) {
  analysisUI.clearWebLoopMarkers();
  if (collectionView.webCollectionBusy) return;
  if (!Number.isInteger(sub) || sub < 0 || sub >= totalSubtunesCount) return;
  historyView.observeWebHistory(false, true);
  currentSubtune = sub;
  refreshWebDuration();
  player.setSubtune(sub);
  lastVisuals.playtime = 0;
  listeningQueue?.updateSubtune(sub, trackList[currentIdx]?.id);
  libraryView.persistWebListening();
  refreshPlaylistUI();
  subtuneLabel.textContent = t('SUBTUNE: {index}/{count}', {
    index: sub + 1,
    count: totalSubtunesCount,
  });
}

function showError(msg) {
  if (msg) {
    errorDisplay.textContent = msg;
    errorDisplay.style.display = 'block';
  } else {
    errorDisplay.style.display = 'none';
  }
}

// ─── Setup Callbacks ────────────────────────────────────────────────────────
function effectiveClock() {
  return player.clockMode === 'auto'
    ? currentMetadata?.clockPreference === 'ntsc'
      ? 'ntsc'
      : 'pal'
    : player.clockMode;
}
function updateClockLabel() {
  const clock = effectiveClock();
  metaClock.textContent = clock.toUpperCase() + (player.clockMode === 'auto' ? ' (AUTO)' : '');
}
clockSelect.addEventListener('change', () => {
  historyView.observeWebHistory(false, true);
  player.setClockMode(clockSelect.value);
  updateClockLabel();
});

function bindWebPlayerCallbacks() {
  player.watchLoaded((meta) => {
    currentMetadata = meta;
    analysisUI.applyWebAnalysisMix();
    updateClockLabel();
    currentSubtune = 0;
    totalSubtunesCount = meta.subtunesCount || 1;
    refreshWebDuration();

    metaTitle.textContent = meta.title || trackList[currentIdx].name;
    metaAuthor.textContent = meta.author || t('Unknown Composer');
    metaInfo.textContent = meta.info || t('C64 Chiptune');

    // Toggle subtune HUD
    if (totalSubtunesCount > 1) {
      subtuneControls.style.display = 'inline-flex';
      subtuneLabel.textContent = t('SUBTUNE: {index}/{count}', {
        index: 1,
        count: totalSubtunesCount,
      });
    } else {
      subtuneControls.style.display = 'none';
    }
  });

  player.watchVisuals((visuals) => {
    // Store visuals for the draw loop
    lastVisuals.envelopes = visuals.envelopes;
    lastVisuals.frequencies = visuals.frequencies;
    lastVisuals.gates = visuals.gates;
    lastVisuals.waveforms = visuals.waveforms;
    lastVisuals.pulsewidths = visuals.pulsewidths;
    lastVisuals.playtime = visuals.playtime;
    lastVisuals.chips = visuals.chips || null;
    lastVisuals.clock = visuals.clock || 'pal';
    analysisUI.renderWebAnalysisValues();
    historyView.observeWebHistory();
    const bucket = Math.floor((visuals.playtime || 0) / 5);
    if (bucket !== lastWebSessionBucket) {
      lastWebSessionBucket = bucket;
      libraryView.persistWebListening();
    }
    checkWebAutoNext(visuals.playtime);
  });
}
bindWebPlayerCallbacks();

async function checkWebAutoNext(playtime) {
  if (
    analysisUI.webPlaybackLoop.enabled ||
    webAdvanceInProgress ||
    !playingState ||
    !autoNextCheck.checked ||
    playtime < currentWebDuration()
  )
    return;
  webAdvanceInProgress = true;
  try {
    if (listeningQueue?.current?.subtune == null && currentSubtune + 1 < totalSubtunesCount) {
      await loadTrack(currentIdx, true, currentSubtune + 1, false);
    } else await libraryView.advanceWebQueue(true, true);
  } finally {
    webAdvanceInProgress = false;
  }
}

// ─── Visualizer Loop ────────────────────────────────────────────────────────
const ctx = canvas.getContext('2d');

function resizeCanvas() {
  const container = $('scope-canvas');
  canvas.width = container.clientWidth;
  canvas.height = container.clientHeight;
}
window.addEventListener('resize', resizeCanvas);
resizeCanvas();

let lastScopeFrameAt = -Infinity;
function draw(timestamp) {
  requestAnimationFrame(draw);
  const frameInterval = playingState ? 1000 / 30 : 100;
  if (document.hidden || timestamp - lastScopeFrameAt < frameInterval - 0.5) return;
  const phaseStep = Number.isFinite(lastScopeFrameAt)
    ? Math.min(0.1, (timestamp - lastScopeFrameAt) / 1000) * 60
    : 1;
  lastScopeFrameAt = timestamp;

  // Zeit und Scrubber gehoeren auch zur Piano-/Registeransicht.
  const playtime = lastVisuals.playtime || 0;
  if (!isSeeking && positionScrubber) {
    positionScrubber.value = String(Math.min(playtime, currentWebDuration()));
    timeCurrent.textContent = fmtTime(playtime);
    accessibility.refreshWebMediaAccessibility();
  }
  if ($('analysis-view').value !== 'scope') return;

  const W = canvas.width;
  const H = canvas.height;
  if (W === 0 || H === 0) return;

  // Clear background — read from CSS custom property to follow theme
  const themeStyle = getComputedStyle(playerEl);
  const computedBg = themeStyle.getPropertyValue('--bg-panel').trim() || '#07080c';
  traceColors = [1, 2, 3].map((voice) =>
    themeStyle.getPropertyValue(`--scope-voice-${voice}`).trim()
  );
  ctx.fillStyle = computedBg;
  ctx.fillRect(0, 0, W, H);

  // Draw Grid Lines
  ctx.strokeStyle = 'rgba(74, 85, 104, 0.15)';
  ctx.lineWidth = 1;
  const gridSpacingX = W / 10;
  for (let x = 0; x < W; x += gridSpacingX) {
    ctx.beginPath();
    ctx.moveTo(x, 0);
    ctx.lineTo(x, H);
    ctx.stroke();
  }
  const gridSpacingY = H / 8;
  for (let y = 0; y < H; y += gridSpacingY) {
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.lineTo(W, y);
    ctx.stroke();
  }

  const live = playingState;
  const chipVisuals = lastVisuals.chips?.[analysisUI.webAnalysisChip] || lastVisuals;
  const envelopes = chipVisuals.envelopes;
  const frequencies = chipVisuals.frequencies;
  const gates = chipVisuals.gates;
  const waveforms = chipVisuals.waveforms;
  const pulsewidths = chipVisuals.pulsewidths;
  const mutedChannels = analysisUI.webAnalysisMix.effectiveMuted(analysisUI.activeWebSIDChips());
  const channelH = H / 3;

  for (let c = 0; c < 3; c++) {
    const baselineY = channelH * c + channelH / 2;
    const rawFreq = live ? frequencies[c] : 0;
    const env = live ? envelopes[c] : 0;
    const gate = live ? gates[c] : 0;
    const wf = live ? waveforms[c] : 0;
    const duty = pulsewidths[c] || 0.5;

    const freqHz = (rawFreq * (effectiveClock() === 'ntsc' ? 1022727 : 985248)) / 16777216;

    // Advance phase
    if (live) {
      phases[c] = (phases[c] + (freqHz * 0.005 + 0.02) * phaseStep) % (Math.PI * 2);
    }

    // Draw baseline
    ctx.strokeStyle = 'rgba(74, 85, 104, 0.25)';
    ctx.beginPath();
    ctx.moveTo(0, baselineY);
    ctx.lineTo(W, baselineY);
    ctx.stroke();

    // Draw oscillating wave
    ctx.beginPath();
    ctx.lineWidth = gate ? 2.0 : 1.0;
    ctx.globalAlpha = mutedChannels[analysisUI.webAnalysisChip * 3 + c] ? 0.3 : 1;
    ctx.strokeStyle = traceColors[c];

    // Glowing trace shadow
    ctx.shadowColor = traceColors[c];
    ctx.shadowBlur = gate ? Math.max(3, env * 10) : 0;

    const amplitude = !live ? 0 : env > 0.01 ? env * (channelH * 0.38) : Math.random() * 1.5 - 0.75;
    const wavelength = freqHz > 10 ? Math.max(10, Math.min(300, 3000 / freqHz)) : 150;
    const phaseShift = phases[c] / (Math.PI * 2);

    for (let x = 0; x < W; x += 2) {
      const ph = x / wavelength - phaseShift;
      const frac = ph - Math.floor(ph);
      const waveVal = sidWaveSample(frac, wf, duty);
      const y = baselineY + waveVal * amplitude;
      if (x === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.stroke();
    ctx.shadowBlur = 0; // Reset shadow

    // Voice Overlay Text Labels
    ctx.font = '9px monospace';
    ctx.fillStyle = traceColors[c];
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';
    const gateStr = gate ? t('GATE:ON ') : t('GATE:OFF');
    const freqStr = freqHz > 20 ? `${Math.round(freqHz).toString().padStart(4, ' ')} Hz` : '0 Hz';
    const envStr = `${Math.round(env * 100)
      .toString()
      .padStart(3, ' ')}%`;
    const wfStr = wfName(wf);

    ctx.fillText(
      t('SID {chip} V{voice} · {wave} [{gate}] Freq:{frequency} Env:{envelope}', {
        chip: analysisUI.webAnalysisChip + 1,
        voice: c + 1,
        wave: wfStr,
        gate: gateStr,
        frequency: freqStr,
        envelope: envStr,
      }),
      10,
      channelH * c + 10
    );
  }

  ctx.globalAlpha = 1;
  // Draw HUD Chip Model indicator
  const model =
    currentMetadata?.chipModels?.[analysisUI.webAnalysisChip] || currentMetadata?.prefModel || 6581;
  ctx.fillStyle = themeStyle.getPropertyValue('--text-secondary').trim();
  ctx.font = '9px monospace';
  ctx.textAlign = 'right';
  ctx.fillText(
    t('SID {chip} · {model} // 3 TRACES', { chip: analysisUI.webAnalysisChip + 1, model }),
    W - 10,
    H - 10
  );
}

// ─── Theme Toggle ───────────────────────────────────────────────────────────
if (themeBtn) {
  themeBtn.addEventListener('click', () => {
    const wasDark =
      playerEl.classList.contains('theme-dark') ||
      (!playerEl.classList.contains('theme-light') &&
        window.matchMedia('(prefers-color-scheme: dark)').matches);
    playerEl.classList.remove('theme-dark', 'theme-light');
    if (wasDark) {
      playerEl.classList.add('theme-light');
      themeBtn.textContent = t('DARK');
      try {
        localStorage.setItem('vicious-theme', 'light');
      } catch (_) {}
    } else {
      playerEl.classList.add('theme-dark');
      themeBtn.textContent = t('LIGHT');
      try {
        localStorage.setItem('vicious-theme', 'dark');
      } catch (_) {}
    }
  });

  // Restore saved theme or use system preference
  let savedTheme;
  try {
    savedTheme = localStorage.getItem('vicious-theme');
  } catch (_) {}
  if (savedTheme === 'dark') {
    playerEl.classList.add('theme-dark');
    themeBtn.textContent = t('LIGHT');
  } else if (savedTheme === 'light') {
    playerEl.classList.add('theme-light');
    themeBtn.textContent = t('DARK');
  } else {
    // No saved preference — follow system
    const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
    themeBtn.textContent = prefersDark ? t('LIGHT') : t('DARK');
  }
}

// Start render loop
requestAnimationFrame(draw);

Object.assign(exports, {
  $,
  beginFileSelection,
  bindWebPlayerCallbacks,
  currentWebDuration,
  fmtTime,
  lastVisuals,
  loadTrack,
  metaTitle,
  playBtn,
  player,
  positionScrubber,
  refreshPlaylistUI,
  refreshWebDuration,
  resizeCanvas,
  setPlayingUI,
  setSubtune,
  showError,
  trackListContainer,
  trackSelect,
  volumeSlider,
  webListeningReady,
});

Object.defineProperties(exports, {
  currentIdx: {
    enumerable: true,
    get: () => currentIdx,
    set: (value) => {
      currentIdx = value;
    },
  },
  currentMetadata: {
    enumerable: true,
    get: () => currentMetadata,
    set: (value) => {
      currentMetadata = value;
    },
  },
  currentSubtune: { enumerable: true, get: () => currentSubtune },
  fileImportQueue: { enumerable: true, get: () => fileImportQueue },
  listeningQueue: {
    enumerable: true,
    get: () => listeningQueue,
    set: (value) => {
      listeningQueue = value;
    },
  },
  pendingWebRestore: {
    enumerable: true,
    get: () => pendingWebRestore,
    set: (value) => {
      pendingWebRestore = value;
    },
  },
  phases: { enumerable: true, get: () => phases },
  playbackGeneration: {
    enumerable: true,
    get: () => playbackGeneration,
    set: (value) => {
      playbackGeneration = value;
    },
  },
  playingState: { enumerable: true, get: () => playingState },
  trackList: {
    enumerable: true,
    get: () => trackList,
    set: (value) => {
      trackList = value;
    },
  },
  trackLoadGeneration: { enumerable: true, get: () => trackLoadGeneration },
  webListeningStore: {
    enumerable: true,
    get: () => webListeningStore,
    set: (value) => {
      webListeningStore = value;
    },
  },
});

accessibility.refreshWebMediaAccessibility();
