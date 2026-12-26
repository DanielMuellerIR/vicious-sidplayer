const { t, webProblem, webStorageProblem } = require('./localization.js');
const accessibility = require('./accessibility.js');
const application = require('./app.js');
const audioAssets = require('./audio-assets');
const collectionData = require('./collection.js');
const historyView = require('./history-ui.js');
const libraryView = require('./listening-ui.js');

let webPersonalStorage = null,
  webCollectionBusy = false;
const collectionUI = {
  generation: 0,
  document: null,
  raw: null,
  mode: 'import',
  offset: 0,
  areas: new Set(collectionData.collectionAreas.filter((a) => a !== 'history')),
  choices: new Map(),
  acceptedPaths: new Set(),
  preview: null,
  applying: false,
};
const collectionAreaLabels = {
  favorites: t('File favorites'),
  lists: t('Lists and favorite subtunes'),
  bookmarks: t('Bookmarks'),
  notes: t('File and subtune notes'),
  history: t('Listening history and heard status'),
};
function webCollectionTracks(verify = false) {
  const loaded = new Map(application.trackList.map((t) => [t.id, t]));
  return application.webListeningStore.document.catalog
    .filter((t) => collectionData.collectionPathValid(t.path) && loaded.has(t.id))
    .map((t) => {
      const track = loaded.get(t.id);
      return {
        ...t,
        md5: track ? (verify ? collectionData.collectionMD5(track.buffer) : t.md5) : null,
        unavailable: !track,
      };
    });
}
function initializeCollectionUI() {
  application.$('collection-open').addEventListener('click', () => {
    collectionUI.generation++;
    collectionUI.document = null;
    collectionUI.raw = null;
    collectionUI.preview = null;
    collectionUI.mode = 'import';
    collectionUI.offset = 0;
    collectionUI.areas = new Set(collectionData.collectionAreas.filter((a) => a !== 'history'));
    collectionUI.choices.clear();
    collectionUI.acceptedPaths.clear();
    application.$('collection-file').value = '';
    application.$('collection-skip').checked = false;
    application.$('collection-export-ack').checked = false;
    application.$('collection-error').textContent = '';
    renderCollectionUI();
    accessibility.showWebDialog(application.$('collection-dialog'), {
      fallbackID: 'collection-open',
    });
  });
  application
    .$('collection-close')
    .addEventListener('click', () => application.$('collection-dialog').close());
  application.$('collection-dialog').addEventListener('cancel', (event) => {
    if (webCollectionBusy || collectionUI.applying) event.preventDefault();
  });
  application.$('collection-dialog').addEventListener('close', () => {
    if (application.$('collection-dialog').open) return;
    collectionUI.generation++;
    collectionUI.document = null;
    collectionUI.raw = null;
    collectionUI.preview = null;
  });
  application.$('collection-mode').addEventListener('change', () => {
    collectionUI.mode = application.$('collection-mode').value;
    collectionUI.offset = 0;
    collectionUI.preview = null;
    application.$('collection-error').textContent = '';
    renderCollectionUI();
  });
  application.$('collection-file').addEventListener('change', async (event) => {
    const file = event.target.files?.[0],
      generation = ++collectionUI.generation;
    collectionUI.document = null;
    collectionUI.raw = null;
    collectionUI.preview = null;
    collectionUI.choices.clear();
    collectionUI.acceptedPaths.clear();
    application.$('collection-skip').checked = false;
    application.$('collection-error').textContent = '';
    renderCollectionUI();
    if (!file) return;
    try {
      if (file.size > collectionData.collectionMaximumBytes)
        throw new Error('Collection files are limited to 32 MiB.');
      const raw = collectionData.collectionUTF8(new Uint8Array(await file.arrayBuffer())),
        document = collectionData.decodeCollectionDocument(raw);
      if (generation !== collectionUI.generation || !application.$('collection-dialog').open)
        return;
      collectionUI.document = document;
      collectionUI.raw = raw;
      collectionUI.offset = 0;
      refreshCollectionPreview();
    } catch (error) {
      if (generation === collectionUI.generation)
        application.$('collection-error').textContent = webProblem(
          error,
          'The collection operation failed.'
        );
    }
    renderCollectionUI();
  });
  application.$('collection-refresh').addEventListener('click', () => {
    collectionUI.choices.clear();
    collectionUI.acceptedPaths.clear();
    application.$('collection-skip').checked = false;
    refreshCollectionPreview();
    renderCollectionUI();
  });
  application.$('collection-previous').addEventListener('click', () => {
    collectionUI.offset = Math.max(0, collectionUI.offset - 20);
    renderCollectionRows();
  });
  application.$('collection-next').addEventListener('click', () => {
    collectionUI.offset += 20;
    renderCollectionRows();
  });
  application.$('collection-skip').addEventListener('change', updateCollectionApplyButton);
  application.$('collection-export-ack').addEventListener('change', updateCollectionApplyButton);
  application.$('collection-apply').addEventListener('click', applyCollectionImport);
  application.$('collection-export').addEventListener('click', () => {
    try {
      const exported = makeCollectionExport();
      if (
        (exported.omittedLegacy || exported.unverified) &&
        !application.$('collection-export-ack').checked
      )
        return;
      downloadCollection(
        collectionData.encodeCollectionDocument(exported.document),
        t('Personal-collection.vicious-collection.json')
      );
      application.$('collection-error').textContent = t(
        'Export download prepared. Your browser controls where it is saved.'
      );
    } catch (error) {
      application.$('collection-error').textContent = webProblem(
        error,
        'The collection operation failed.'
      );
    }
  });
  application.$('collection-original').addEventListener('click', () => {
    if (collectionUI.raw != null)
      downloadCollection(collectionUI.raw, t('Original.vicious-collection.json'));
  });
}
function downloadCollection(raw, name) {
  const url = URL.createObjectURL(new Blob([raw], { type: 'application/json' })),
    anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = name;
  anchor.click();
  setTimeout(() => URL.revokeObjectURL(url), 30000);
}
function refreshCollectionPreview() {
  collectionUI.preview = null;
  if (!collectionUI.document || webPersonalStorage.readOnly) return;
  try {
    const source = [application.webListeningStore, historyView.webHistoryStore].map((store) =>
        collectionData.collectionClone(store.document)
      ),
      tracks = webCollectionTracks();
    const result = collectionData.mergeWebCollection(
      collectionUI.document,
      source,
      tracks,
      collectionUI
    );
    collectionUI.preview = { source, result, tracks: collectionData.collectionClone(tracks) };
  } catch (error) {
    application.$('collection-error').textContent = webProblem(
      error,
      'The collection operation failed.'
    );
  }
}
function makeCollectionExport() {
  const listening = collectionData.collectionClone(application.webListeningStore.document),
    history = collectionData.collectionClone(historyView.webHistoryStore.document);
  for (const area of ['favorites', 'lists'])
    if (!collectionUI.areas.has(area)) listening[area] = [];
  for (const area of ['bookmarks', 'notes']) if (!collectionUI.areas.has(area)) history[area] = [];
  const exported = collectionData.exportWebCollection(
    listening,
    history,
    webCollectionTracks(),
    collectionUI.areas.has('history')
  );
  for (const area of collectionData.collectionAreas)
    if (!collectionUI.areas.has(area)) {
      if (area === 'history') delete exported.document.history;
      else exported.document[area] = [];
    }
  return exported;
}
function updateCollectionApplyButton() {
  const preview = collectionUI.preview?.result;
  application.$('collection-apply').disabled =
    webCollectionBusy ||
    collectionUI.applying ||
    webPersonalStorage.readOnly ||
    !collectionData.collectionSegmenter ||
    !preview?.hasChanges ||
    (preview.skippedPathEntries > 0 && !application.$('collection-skip').checked);
  application.$('collection-export').disabled =
    webCollectionBusy ||
    webPersonalStorage.readOnly ||
    !collectionData.collectionSegmenter ||
    (!application.$('collection-export-ack-row').hidden &&
      !application.$('collection-export-ack').checked);
}
function renderCollectionUI() {
  const importing = collectionUI.mode === 'import',
    document = collectionUI.document;
  application.$('collection-mode').value = collectionUI.mode;
  application.$('collection-import-controls').hidden = !importing;
  application.$('collection-export-controls').hidden = importing;
  application.$('collection-preview').hidden = !importing || !document;
  application.$('collection-protection').textContent =
    webStorageProblem(webPersonalStorage.error) ||
    (!collectionData.collectionSegmenter
      ? t('This browser cannot validate portable Unicode text. Collection exchange is unavailable.')
      : '');
  const container = application.$('collection-areas');
  container.replaceChildren();
  const legend = window.document.createElement('legend');
  legend.textContent = t('Included data');
  container.append(legend);
  for (const area of collectionData.collectionAreas) {
    const label = window.document.createElement('label'),
      input = window.document.createElement('input');
    input.type = 'checkbox';
    input.checked = collectionUI.areas.has(area);
    input.dataset.area = area;
    input.disabled =
      webCollectionBusy ||
      collectionUI.applying ||
      webPersonalStorage.readOnly ||
      (importing && area === 'history' && !document?.history);
    input.addEventListener('change', () => {
      if (input.checked) collectionUI.areas.add(area);
      else collectionUI.areas.delete(area);
      application.$('collection-skip').checked = false;
      application.$('collection-export-ack').checked = false;
      refreshCollectionPreview();
      renderCollectionUI();
    });
    const count = !document
      ? ''
      : ` (${area === 'history' ? (document.history?.events.length || 0) + (document.history?.heardMD5s.length || 0) : document[area].length})`;
    label.append(
      input,
      window.document.createTextNode(collectionAreaLabels[area] + (importing ? count : ''))
    );
    container.append(label);
  }
  application.$('collection-file').disabled = webCollectionBusy || collectionUI.applying;
  application.$('collection-close').disabled = webCollectionBusy || collectionUI.applying;
  application.$('collection-mode').disabled = webCollectionBusy || collectionUI.applying;
  application.$('collection-refresh').disabled =
    webCollectionBusy || collectionUI.applying || webPersonalStorage.readOnly;
  application.$('collection-original').hidden = !document;
  application.$('collection-original').disabled = webCollectionBusy;
  application.$('collection-unsupported').textContent =
    t(
      'Personal end times are not supported by the web player and are excluded. The original collection file is unchanged.'
    ) +
    (document ? t(' End times in this file: {count}.', { count: document.endTimes.length }) : '');
  const result = collectionUI.preview?.result;
  application.$('collection-summary').textContent = result
    ? t(
        '{additions} added · {updates} updated · {duplicates} unchanged · {heard} marked as heard',
        {
          additions: result.additions,
          updates: result.updates,
          duplicates: result.duplicates,
          heard: result.heardAddedCount,
        }
      )
    : '';
  application.$('collection-skip-row').hidden = !result?.skippedPathEntries;
  application.$('collection-skip-label').textContent = t(
    'Import while skipping {count} unresolved favorite/list entries. Missing bookmarks and notes are kept.',
    { count: result?.skippedPathEntries || 0 }
  );
  application.$('collection-export-ack-row').hidden = true;
  if (!importing && !webPersonalStorage.readOnly) {
    try {
      const exported = makeCollectionExport();
      application.$('collection-export-report').textContent = t(
        '{omitted} legacy references or heard marks cannot be exported without verified music. {unverified} favorites/list entries have no verified MD5. Unresolved legacy data stays in this browser. Select its music files again to verify the content.',
        { omitted: exported.omittedLegacy, unverified: exported.unverified }
      );
      application.$('collection-export-ack-row').hidden =
        !exported.omittedLegacy && !exported.unverified;
    } catch (error) {
      application.$('collection-error').textContent = webProblem(
        error,
        'The collection operation failed.'
      );
      application.$('collection-export-ack-row').hidden = false;
    }
  }
  renderCollectionRows();
  updateCollectionApplyButton();
}
function renderCollectionRows() {
  const result = collectionUI.preview?.result,
    container = application.$('collection-rows');
  container.replaceChildren();
  const rows = [
    ...(result?.conflicts || []).map((value) => ({ kind: 'conflict', value })),
    ...(result?.unresolved || []).map((value) => ({ kind: 'unresolved', value })),
  ];
  collectionUI.offset = Math.min(
    collectionUI.offset,
    Math.max(0, Math.floor((rows.length - 1) / 20) * 20)
  );
  for (const row of rows.slice(collectionUI.offset, collectionUI.offset + 20)) {
    const section = document.createElement('section');
    section.className = 'collection-row';
    const title = document.createElement('strong');
    section.append(title);
    if (row.kind === 'conflict') {
      const conflict = row.value;
      title.textContent = conflict.label;
      const details = document.createElement('details'),
        summary = document.createElement('summary');
      summary.textContent = t('Read existing and imported values');
      details.append(summary);
      for (const [label, value] of [
        [t('Existing'), conflict.existingValue],
        [t('Imported'), conflict.importedValue],
      ]) {
        const heading = document.createElement('h4'),
          text = document.createElement('pre');
        heading.textContent = label;
        text.textContent = value;
        details.append(heading, text);
      }
      section.append(details);
      const select = document.createElement('select');
      select.setAttribute('aria-label', t('Conflict choice: {label}', { label: conflict.label }));
      for (const [value, label] of [
        ['keepExisting', t('Keep existing')],
        ['useImported', t('Use imported')],
      ]) {
        const option = document.createElement('option');
        option.value = value;
        option.textContent = label;
        option.disabled = value === 'useImported' && !conflict.allowed;
        select.append(option);
      }
      select.value = collectionUI.choices.get(conflict.id) || 'keepExisting';
      select.addEventListener('change', () => {
        collectionUI.choices.set(conflict.id, select.value);
        refreshCollectionPreview();
        renderCollectionUI();
      });
      section.append(select);
      if (!conflict.allowed) {
        const reason = document.createElement('p');
        reason.textContent = t(
          'This ID belongs to a different list kind. The existing list is kept.'
        );
        section.append(reason);
      }
    } else {
      const { reference, resolution } = row.value;
      title.textContent = `${reference.path}${reference.subtune == null ? '' : t(' · Subtune {index}', { index: reference.subtune + 1 })}`;
      const explanation = document.createElement('p');
      explanation.textContent = {
        missing: t('File not selected. Personal MD5 data stays available.'),
        changed: t('The selected file has different content.'),
        ambiguous: t('Several selected files have this content.'),
        unavailable: t('Select this file again before using it.'),
        unavailableSubtune: t('This subtune does not exist in the selected file.'),
        unverified: t(
          'The archive has no matching content proof. Accept this path only if it is the intended file.'
        ),
      }[resolution.kind];
      section.append(explanation);
      if (resolution.kind === 'unverified') {
        const label = document.createElement('label'),
          input = document.createElement('input'),
          key = collectionData.collectionReferenceKey(reference);
        input.type = 'checkbox';
        input.checked = collectionUI.acceptedPaths.has(key);
        input.addEventListener('change', () => {
          if (input.checked) collectionUI.acceptedPaths.add(key);
          else collectionUI.acceptedPaths.delete(key);
          application.$('collection-skip').checked = false;
          refreshCollectionPreview();
          renderCollectionUI();
        });
        label.append(input, document.createTextNode(t('Accept this unverified path')));
        section.append(label);
      }
    }
    container.append(section);
  }
  application.$('collection-page').textContent = rows.length
    ? t('{first}–{last} of {total}', {
        first: collectionUI.offset + 1,
        last: Math.min(collectionUI.offset + 20, rows.length),
        total: rows.length,
      })
    : t('No conflicts or unresolved references');
  application.$('collection-previous').disabled = !collectionUI.offset || webCollectionBusy;
  application.$('collection-next').disabled =
    collectionUI.offset + 20 >= rows.length || webCollectionBusy;
}
async function applyCollectionImport() {
  if (application.$('collection-apply').disabled || !collectionUI.preview) return;
  const generation = collectionUI.generation,
    shown = collectionUI.preview;
  let paused = false,
    wasPlaying = false;
  collectionUI.applying = true;
  renderCollectionUI();
  try {
    await application.fileImportQueue;
    if (generation !== collectionUI.generation || !application.$('collection-dialog').open) return;
    historyView.observeWebHistory(false, true);
    await libraryView.persistWebListening();
    await historyView.saveWebHistory();
    if (generation !== collectionUI.generation || !application.$('collection-dialog').open) return;
    webCollectionBusy = true;
    application.$('player').inert = true;
    renderCollectionUI();
    const tracks = webCollectionTracks(true);
    if (!collectionData.collectionEqual(tracks, shown.tracks))
      throw new Error('The selected music changed. Refresh the preview before importing.');
    const before = [application.webListeningStore, historyView.webHistoryStore].map((store) =>
      collectionData.collectionClone(store.document)
    );
    const result = collectionData.mergeWebCollection(
      collectionUI.document,
      before,
      tracks,
      collectionUI
    );
    if (
      !collectionData.collectionEqual(result.conflicts, shown.result.conflicts) ||
      !collectionData.collectionEqual(result.unresolved, shown.result.unresolved) ||
      result.skippedPathEntries !== shown.result.skippedPathEntries
    )
      throw new Error('Personal data changed. Refresh the preview and check the conflicts again.');
    // Auch ein noch laufender Audioaufbau darf nach der Übernahme nicht mit
    // einem alten Play-Auftrag gewinnen. Vorbereitete Titel bleiben vorbereitet.
    wasPlaying = application.playingState;
    ++application.playbackGeneration;
    application.player.stop();
    application.setPlayingUI(false);
    paused = true;
    await webPersonalStorage.apply(result.documents, [...webPersonalStorage.saved], before);
    historyView.webHistoryRecorder.reset();
    historyView.lastHistoryObservation = -1;
    collectionUI.preview = null;
    application.$('collection-error').textContent = t(
      'Import complete: {additions} added, {updates} updated. The active queue and playback position are preserved.',
      { additions: result.additions, updates: result.updates }
    );
  } catch (error) {
    application.$('collection-error').textContent = webPersonalStorage.readOnly
      ? webStorageProblem(webPersonalStorage.error)
      : error.name === 'QuotaExceededError'
        ? t('The browser has insufficient storage for a safe import. Existing data is preserved.')
        : webProblem(error, 'The collection operation failed.');
  } finally {
    if (paused && wasPlaying) {
      try {
        await application.player.play(audioAssets.workletURL);
        application.setPlayingUI(application.player.playing);
      } catch (error) {
        application.setPlayingUI(false);
        application.$('collection-error').textContent +=
          ' ' + webProblem(error, 'Playback could not resume.');
      }
    }
    webCollectionBusy = false;
    collectionUI.applying = false;
    application.$('player').inert = false;
    libraryView.renderListeningUI();
    renderCollectionUI();
  }
}

Object.assign(exports, { downloadCollection, initializeCollectionUI, webCollectionTracks });

Object.defineProperties(exports, {
  webCollectionBusy: {
    enumerable: true,
    get: () => webCollectionBusy,
    set: (value) => {
      webCollectionBusy = value;
    },
  },
  webPersonalStorage: {
    enumerable: true,
    get: () => webPersonalStorage,
    set: (value) => {
      webPersonalStorage = value;
    },
  },
});
