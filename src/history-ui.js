const { t, webLocale, webProblem, webStorageProblem } = require('./localization.js');
const accessibility = require('./accessibility.js');
const application = require('./app.js');
const audioAssets = require('./audio-assets');
const collectionView = require('./collection-ui.js');
const historyData = require('./history.js');
const libraryView = require('./listening-ui.js');
const listeningData = require('./listening.js');
const personalStorage = require('./personal-storage.js');

let webHistoryStore = null;
const webHistoryRecorder = new historyData.WebHistoryRecorder();
let lastHistoryObservation = -1,
  lastHistorySave = -1,
  historyEditor = null;
function currentWebHistoryReference() {
  const track = application.trackList[application.currentIdx],
    metadata = track && libraryView.webCatalogEntry(track.id);
  return metadata
    ? {
        trackID: track.id,
        fingerprint: metadata.fingerprint,
        ...(metadata.md5 ? { md5: metadata.md5, path: metadata.path } : {}),
        subtune: application.currentSubtune,
      }
    : null;
}
function initializeWebHistory(storage, store = null) {
  webHistoryStore = store || new historyData.WebHistoryStore(storage);
  if (!webHistoryStore.readOnly) historyData.pruneHistory(webHistoryStore.document);
  application.$('never-heard').addEventListener('input', () => {
    libraryView.listeningUI.offset = 0;
    libraryView.renderListeningUI();
  });
  application.$('history-section').addEventListener('change', () => {
    libraryView.listeningUI.offset = 0;
    libraryView.renderListeningUI();
  });
  application.$('add-bookmark').addEventListener('click', () => openWebHistoryEditor('bookmark'));
  application.$('add-note').addEventListener('click', () => openWebHistoryEditor('note'));
  application.$('clear-history').addEventListener('click', () => {
    if (
      webHistoryStore.readOnly ||
      !window.confirm(
        t(
          'Clear all listening history and heard status? Bookmarks, notes and music files are kept.'
        )
      )
    )
      return;
    webHistoryStore.document.events = [];
    webHistoryStore.document.heard = [];
    if (webHistoryStore.document.heardMD5s) webHistoryStore.document.heardMD5s = [];
    webHistoryRecorder.reset();
    lastHistoryObservation = -1;
    saveWebHistory();
    libraryView.renderListeningUI();
  });
  application
    .$('history-editor-cancel')
    .addEventListener('click', () => application.$('history-editor').close());
  application.$('history-note-scope').addEventListener('change', () => {
    if (historyEditor?.kind !== 'note') return;
    historyEditor.reference.subtune =
      application.$('history-note-scope').value === 'file' ? null : historyEditor.subtune;
    application.$('history-editor-text').value =
      webHistoryStore.document.notes.find(
        (n) =>
          historyData.historyContentKey(n.reference) ===
          historyData.historyContentKey(historyEditor.reference)
      )?.text || '';
  });
  application.$('history-editor-form').addEventListener('submit', (event) => {
    event.preventDefault();
    if (!historyEditor || webHistoryStore.readOnly) return;
    const text = application.$('history-editor-text').value,
      doc = JSON.parse(JSON.stringify(webHistoryStore.document));
    const reference = { ...historyEditor.reference },
      now = Date.now();
    if (historyEditor.kind === 'bookmark') {
      if (!text.trim()) return;
      doc.bookmarks.unshift({
        id: listeningData.listeningID(),
        reference,
        name: text,
        position: historyEditor.position,
        updatedAt: now,
      });
    } else {
      const previous = doc.notes.find(
        (n) =>
          historyData.historyContentKey(n.reference) === historyData.historyContentKey(reference)
      );
      doc.notes = doc.notes.filter(
        (n) =>
          historyData.historyContentKey(n.reference) !== historyData.historyContentKey(reference)
      );
      if (text.trim())
        doc.notes.push({
          id: previous?.id || listeningData.listeningID(),
          reference,
          text,
          updatedAt: now,
        });
    }
    try {
      (doc.version === 2 ? personalStorage.validateHistoryV2 : historyData.validateHistoryDocument)(
        doc
      );
    } catch (_) {
      application.showError(t('Personal data is too large or invalid. Existing data is kept.'));
      return;
    }
    webHistoryStore.document = doc;
    saveWebHistory();
    application.$('history-editor').close();
    libraryView.renderListeningUI();
  });
  window.addEventListener('pagehide', () => {
    observeWebHistory(false, true);
    saveWebHistory();
  });
}
function saveWebHistory() {
  if (!webHistoryStore || collectionView.webCollectionBusy) return Promise.resolve(false);
  const saved = webHistoryStore.save();
  application.$('history-status').textContent = webStorageProblem(webHistoryStore.error);
  return Promise.resolve(saved).then((result) => {
    application.$('history-status').textContent = webStorageProblem(webHistoryStore.error);
    return result;
  });
}
function observeWebHistory(
  playing = application.playingState && application.player.playing && !application.player.seeking,
  force = false
) {
  if (!webHistoryStore || webHistoryStore.readOnly || collectionView.webCollectionBusy) return;
  const uptime = performance.now() / 1000;
  if (!force && lastHistoryObservation >= 0 && uptime - lastHistoryObservation < 1) return;
  lastHistoryObservation = uptime;
  const reference = currentWebHistoryReference();
  const event = webHistoryRecorder.observe({
    reference,
    title:
      application.metaTitle.textContent ||
      application.trackList[application.currentIdx]?.name ||
      '',
    position: Math.max(0, application.lastVisuals.playtime || 0),
    playing,
    uptime,
  });
  if (event) {
    const doc = webHistoryStore.document,
      index = doc.events.findIndex((e) => e.id === event.id);
    if (index >= 0) doc.events[index] = event;
    else doc.events.push(event);
    if (event.reference.md5 && doc.heardMD5s) {
      if (!doc.heardMD5s.includes(event.reference.md5)) doc.heardMD5s.push(event.reference.md5);
    } else if (!doc.heard.includes(event.reference.fingerprint))
      doc.heard.push(event.reference.fingerprint);
    historyData.pruneHistory(doc);
    if (force || uptime - lastHistorySave >= 5) {
      saveWebHistory();
      lastHistorySave = uptime;
    }
    if (libraryView.listeningUI.page === 'history' || application.$('never-heard').checked)
      libraryView.renderListeningUI();
  }
}
function seekWebPlayback(seconds) {
  if (collectionView.webCollectionBusy) return;
  observeWebHistory(false, true);
  application.player.seek(seconds);
}
function openWebHistoryEditor(kind, note = null) {
  const reference = note?.reference || currentWebHistoryReference();
  if (!reference || webHistoryStore.readOnly) return;
  historyEditor = {
    kind,
    reference: { ...reference },
    subtune: reference.subtune ?? application.currentSubtune,
    position: application.lastVisuals.playtime || 0,
  };
  application.$('history-editor-title').textContent =
    kind === 'bookmark' ? t('Bookmark') : t('Personal note');
  application.$('history-editor-reference').textContent =
    libraryView.webCatalogEntry(reference.trackID)?.path || reference.path || reference.trackID;
  application.$('history-note-scope-label').hidden = kind !== 'note' || !!note;
  application.$('history-note-scope').value = reference.subtune == null ? 'file' : 'subtune';
  application.$('history-editor-text').removeAttribute('maxlength');
  application.$('history-editor-text').value =
    kind === 'bookmark'
      ? `${application.metaTitle.textContent} · ${application.fmtTime(historyEditor.position)}`.slice(
          0,
          200
        )
      : webHistoryStore.document.notes.find(
          (n) =>
            historyData.historyContentKey(n.reference) === historyData.historyContentKey(reference)
        )?.text || '';
  accessibility.showWebDialog(application.$('history-editor'), {
    initialFocus: application.$('history-editor-text'),
    fallbackID: 'history-section',
  });
}
async function playWebHistoryReference(reference, position) {
  if (!Number.isFinite(position) || position < 0 || position > 1200) {
    application.showError(
      t('Position jumps are supported up to 20:00 min. Your saved position is kept.')
    );
    return;
  }
  if (collectionView.webCollectionBusy) return;
  let matches = application.trackList.filter((t) =>
    reference.md5
      ? libraryView.webCatalogEntry(t.id)?.md5 === reference.md5
      : libraryView.webCatalogEntry(t.id)?.fingerprint === reference.fingerprint
  );
  const exact = matches.find((t) => t.id === reference.trackID);
  if (exact) matches = [exact];
  if (matches.length !== 1) {
    application.showError(
      matches.length
        ? t('Several files have this content. Select the intended file in Music.')
        : t('This file is unavailable. Select its file or folder again.')
    );
    return;
  }
  const generation = application.trackLoadGeneration + 1;
  if (
    !(await application.loadTrack(
      application.trackList.indexOf(matches[0]),
      false,
      reference.subtune ?? 0
    ))
  )
    return;
  seekWebPlayback(position);
  application.lastVisuals.playtime = position;
  const playGeneration = ++application.playbackGeneration;
  try {
    application.player.resumeContext();
    await application.player.play(audioAssets.workletURL);
    if (
      generation === application.trackLoadGeneration &&
      playGeneration === application.playbackGeneration
    )
      application.setPlayingUI(application.player.playing);
  } catch (error) {
    if (generation === application.trackLoadGeneration)
      application.showError(webProblem(error, 'Could not start playback.'));
  }
  libraryView.persistWebListening();
  libraryView.renderListeningUI();
}
function renderWebHistory() {
  const doc = webHistoryStore.document,
    readonly = webHistoryStore.readOnly,
    section = application.$('history-section').value || 'events';
  const items = doc[section];
  for (const id of ['add-bookmark', 'add-note'])
    application.$(id).disabled = readonly || application.currentIdx < 0;
  application.$('clear-history').disabled =
    readonly || !(doc.heard.length || doc.heardMD5s?.length);
  application.$('history-status').textContent = webStorageProblem(webHistoryStore.error);
  libraryView.listeningUI.offset = Math.min(
    libraryView.listeningUI.offset,
    Math.max(
      0,
      Math.floor((items.length - 1) / libraryView.listeningUI.pageSize) *
        libraryView.listeningUI.pageSize
    )
  );
  application.trackListContainer.innerHTML = '';
  for (const item of items.slice(
    libraryView.listeningUI.offset,
    libraryView.listeningUI.offset + libraryView.listeningUI.pageSize
  )) {
    const row = document.createElement('div');
    row.className = 'history-entry';
    const title = document.createElement('strong');
    title.textContent =
      item.title || item.name || t(section === 'events' ? 'Untitled' : 'Personal note');
    row.appendChild(title);
    const detail = document.createElement('small');
    detail.textContent =
      (libraryView.webCatalogEntry(item.reference.trackID)?.path ||
        item.reference.path ||
        item.reference.trackID) +
      (item.reference.subtune == null
        ? t(' · whole file')
        : t(' · Subtune {index}', { index: item.reference.subtune + 1 }));
    row.appendChild(detail);
    if (section === 'events') {
      const time = document.createElement('small');
      time.textContent = t('{date} · {time} heard', {
        date: new Date(item.lastHeardAt).toLocaleString(webLocale),
        time: application.fmtTime(item.heardSeconds),
      });
      row.appendChild(time);
    }
    if (section === 'notes') {
      const note = document.createElement('p');
      note.textContent = item.text;
      row.appendChild(note);
      row.appendChild(
        libraryView.webButton(t('Edit note'), () => openWebHistoryEditor('note', item), readonly)
      );
    }
    const actions = document.createElement('div');
    actions.className = 'tool-row';
    actions.appendChild(
      libraryView.webButton(t('From start'), () => playWebHistoryReference(item.reference, 0))
    );
    const position = item.lastPosition ?? item.position;
    if (position != null)
      actions.appendChild(
        libraryView.webButton(
          t('At {time}', { time: application.fmtTime(position) }),
          () => playWebHistoryReference(item.reference, position),
          position > 1200
        )
      );
    row.appendChild(actions);
    if (position > 1200) {
      const limit = document.createElement('small');
      limit.textContent = t('Position jumps are supported up to 20:00 min.');
      row.appendChild(limit);
    }
    if (section === 'bookmarks')
      row.appendChild(
        libraryView.webButton(
          t('Delete bookmark'),
          () => {
            doc.bookmarks = doc.bookmarks.filter((b) => b.id !== item.id);
            saveWebHistory();
            libraryView.renderListeningUI();
          },
          readonly
        )
      );
    application.trackListContainer.appendChild(row);
  }
  if (!items.length) {
    const empty = document.createElement('p');
    empty.className = 'history-entry';
    empty.textContent =
      section === 'events'
        ? t('Nothing heard yet. Playback is recorded after ten seconds.')
        : t('No saved entries yet. Add one from the current track.');
    application.trackListContainer.appendChild(empty);
  }
  application.$('entries-page').textContent = items.length
    ? `${libraryView.listeningUI.offset + 1}–${Math.min(items.length, libraryView.listeningUI.offset + libraryView.listeningUI.pageSize)} / ${items.length}`
    : t('0 entries');
  application.$('entries-previous').disabled = libraryView.listeningUI.offset === 0;
  application.$('entries-next').disabled =
    libraryView.listeningUI.offset + libraryView.listeningUI.pageSize >= items.length;
}

Object.assign(exports, {
  initializeWebHistory,
  observeWebHistory,
  renderWebHistory,
  saveWebHistory,
  seekWebPlayback,
  webHistoryRecorder,
});

Object.defineProperties(exports, {
  lastHistoryObservation: {
    enumerable: true,
    get: () => lastHistoryObservation,
    set: (value) => {
      lastHistoryObservation = value;
    },
  },
  webHistoryStore: { enumerable: true, get: () => webHistoryStore },
});
