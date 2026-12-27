const { isFavoriteListName, listDisplayName, t, webStorageProblem } = require('./localization.js');
const accessibility = require('./accessibility.js');
const analysisUI = require('./analysis-ui.js');
const application = require('./app.js');
const auditView = require('./collection-audit-ui.js');
const collectionView = require('./collection-ui.js');
const historyView = require('./history-ui.js');
const listeningData = require('./listening.js');
const personalStorage = require('./personal-storage.js');
const sid = require('./sid');

const listeningUI = {
  page: 'library',
  offset: 0,
  pageSize: 100,
  selectedListID: null,
  nameAction: null,
  editingEntryID: null,
};
let webQueueGeneration = 0;
async function initializeListeningUI() {
  let storage;
  try {
    storage = localStorage;
  } catch (_) {}
  collectionView.webPersonalStorage = await new personalStorage.WebPersonalStorage(
    storage,
    navigator.locks
  ).open();
  application.webListeningStore = collectionView.webPersonalStorage.stores[0];
  historyView.initializeWebHistory(storage, collectionView.webPersonalStorage.stores[1]);
  collectionView.initializeCollectionUI();
  auditView.initializeAuditUI();
  analysisUI.initializeWebAnalysisUI();
  application.listeningQueue = application.webListeningStore.document.queue
    ? listeningData.ListeningSequence.fromJSON(application.webListeningStore.document.queue)
    : null;
  application.pendingWebRestore = !!(
    application.listeningQueue || application.webListeningStore.document.session
  );
  if (application.listeningQueue && application.webListeningStore.document.shuffle)
    application.listeningQueue.restart(true, true);
  application.$('listening-shuffle').checked = application.webListeningStore.document.shuffle;
  const pages = ['library', 'lists', 'queue', 'history'];
  for (const [index, page] of pages.entries()) {
    const tab = application.$('tab-' + page);
    tab.addEventListener('click', () => switchListeningPage(page));
    tab.addEventListener('keydown', (event) => {
      if (event.ctrlKey || event.altKey || event.metaKey || event.isComposing) return;
      const target =
        event.key === 'Home'
          ? 0
          : event.key === 'End'
            ? pages.length - 1
            : event.key === 'ArrowLeft'
              ? (index + pages.length - 1) % pages.length
              : event.key === 'ArrowRight'
                ? (index + 1) % pages.length
                : null;
      if (target === null) return;
      event.preventDefault();
      event.stopPropagation();
      switchListeningPage(pages[target]);
      application.$('tab-' + pages[target]).focus();
    });
  }
  for (const id of ['library-search', 'favorites-only'])
    application.$(id).addEventListener('input', () => {
      listeningUI.offset = 0;
      application.refreshPlaylistUI();
    });
  application.$('play-library').addEventListener('click', () => startWebScope('library'));
  application.$('play-selection').addEventListener('click', () => startWebScope('visible'));
  application.$('play-favorites').addEventListener('click', () => startWebScope('favorites'));
  application.$('play-folder').addEventListener('click', () => startWebScope('folder'));
  application
    .$('save-selection')
    .addEventListener('click', () =>
      promptListeningName(t('Save results'), '', (name) =>
        createWebList(name, webScopeEntries('visible'))
      )
    );
  application
    .$('new-list')
    .addEventListener('click', () =>
      promptListeningName(t('New listening list'), '', (name) => createWebList(name, []))
    );
  application.$('rename-list').addEventListener('click', () => {
    const list = selectedWebList();
    if (!list || list.kind !== 'regular') return;
    promptListeningName(t('Rename list'), list.name, (name) => {
      list.name = name;
      persistWebListening();
      renderListeningUI();
    });
  });
  application.$('delete-list').addEventListener('click', () => {
    const list = selectedWebList();
    if (!list || application.webListeningStore.readOnly) return;
    if (!window.confirm(t('Delete this saved list? Music files are kept.'))) return;
    application.webListeningStore.document.lists =
      application.webListeningStore.document.lists.filter((l) => l.id !== list.id);
    listeningUI.selectedListID = null;
    persistWebListening();
    renderListeningUI();
  });
  application.$('list-picker').addEventListener('change', () => {
    listeningUI.selectedListID = application.$('list-picker').value;
    listeningUI.offset = 0;
    renderListeningUI();
  });
  application.$('play-list').addEventListener('click', () => {
    const list = selectedWebList();
    if (list) startWebList(list);
  });
  application.$('append-subtune').addEventListener('click', () => {
    const list = selectedWebList(),
      track = application.trackList[application.currentIdx];
    if (list && track)
      appendWebListEntry(list, listeningData.listeningEntry(track.id, application.currentSubtune));
  });
  application.$('save-queue').addEventListener('click', () => {
    if (application.listeningQueue)
      promptListeningName(t('Save queue'), webQueueName(application.listeningQueue), (name) =>
        createWebList(name, application.listeningQueue.items)
      );
  });
  application.$('end-queue').addEventListener('click', () => {
    stopWebSequence();
    application.listeningQueue = null;
    persistWebListening();
    renderListeningUI();
  });
  application.$('clear-library').addEventListener('click', () => {
    if (!window.confirm(t('Clear the library and queue? Saved lists and music files are kept.')))
      return;
    application.beginFileSelection();
    ++webQueueGeneration;
    historyView.observeWebHistory(false, true);
    application.player.unload();
    application.bindWebPlayerCallbacks();
    application.currentIdx = -1;
    application.trackList = [];
    application.listeningQueue = null;
    application.pendingWebRestore = false;
    application.currentMetadata = null;
    application.refreshWebDuration();
    analysisUI.applyWebAnalysisMix();
    application.webListeningStore.document.libraryIDs = [];
    application.webListeningStore.document.session = null;
    application.playBtn.disabled = true;
    application.positionScrubber.disabled = true;
    application.setPlayingUI(false);
    persistWebListening();
    renderListeningUI();
  });
  application
    .$('previous-track')
    .addEventListener('click', () => advanceWebQueue(false, application.playingState));
  application
    .$('next-track')
    .addEventListener('click', () => advanceWebQueue(true, application.playingState));
  application.$('listening-shuffle').addEventListener('change', () => {
    application.listeningQueue?.setShuffle(application.$('listening-shuffle').checked);
    persistWebListening();
    renderListeningUI();
  });
  application.$('favorite-subtune').addEventListener('click', toggleWebSubtuneFavorite);
  application.$('entries-previous').addEventListener('click', () => {
    listeningUI.offset = Math.max(0, listeningUI.offset - listeningUI.pageSize);
    renderListeningUI();
  });
  application.$('entries-next').addEventListener('click', () => {
    listeningUI.offset += listeningUI.pageSize;
    renderListeningUI();
  });
  application
    .$('cancel-list-name')
    .addEventListener('click', () => application.$('list-name-dialog').close());
  application.$('list-name-form').addEventListener('submit', (event) => {
    event.preventDefault();
    const name = application.$('list-name').value.trim();
    if (!name || application.webListeningStore.readOnly) return;
    listeningUI.nameAction?.(name);
    application.$('list-name-dialog').close();
  });
  application
    .$('cancel-entry-subtune')
    .addEventListener('click', () => application.$('entry-subtune-dialog').close());
  application.$('entry-subtune-form').addEventListener('submit', (event) => {
    event.preventDefault();
    const list = selectedWebList(),
      entry = list?.entries.find((e) => e.id === listeningUI.editingEntryID);
    const sub = Number(application.$('entry-subtune').value) - 1,
      meta = entry && webCatalogEntry(entry.trackID);
    if (
      !entry ||
      application.webListeningStore.readOnly ||
      !Number.isInteger(sub) ||
      sub < 0 ||
      sub >= (meta?.subtunesCount || 1)
    )
      return;
    entry.subtune = sub;
    persistWebListening();
    renderListeningUI();
    application.$('entry-subtune-dialog').close();
  });
  window.addEventListener('pagehide', () => persistWebListening());
}
function webCatalogEntry(id) {
  return application.webListeningStore.document.catalog.find((t) => t.id === id);
}
function selectedWebList() {
  return application.webListeningStore.document.lists.find(
    (l) => l.id === listeningUI.selectedListID
  );
}
function switchListeningPage(page) {
  listeningUI.page = page;
  listeningUI.offset = 0;
  renderListeningUI();
}
function promptListeningName(heading, name, action) {
  if (application.webListeningStore.readOnly) return;
  listeningUI.nameAction = action;
  application.$('list-name-heading').textContent = heading;
  application.$('list-name').value = name;
  accessibility.showWebDialog(application.$('list-name-dialog'), {
    initialFocus: application.$('list-name'),
    fallbackID: 'list-picker',
  });
}
function createWebList(name, entries) {
  if (application.webListeningStore.readOnly) return;
  const list = {
    id: listeningData.listeningID(),
    name,
    kind: 'regular',
    entries: entries.map((e) => listeningData.listeningEntry(e.trackID, e.subtune)),
  };
  application.webListeningStore.document.lists.push(list);
  listeningUI.selectedListID = list.id;
  persistWebListening();
  switchListeningPage('lists');
}
function appendWebListEntry(list, entry) {
  if (application.webListeningStore.readOnly) return;
  if (
    list.kind === 'subtuneFavorites' &&
    (entry.subtune == null ||
      list.entries.some((e) => e.trackID === entry.trackID && e.subtune === entry.subtune))
  )
    return;
  list.entries.push(listeningData.listeningEntry(entry.trackID, entry.subtune));
  persistWebListening();
  renderListeningUI();
}
function toggleWebSubtuneFavorite() {
  if (application.webListeningStore.readOnly || !application.trackList[application.currentIdx])
    return;
  let list = application.webListeningStore.document.lists.find(
    (l) => l.kind === 'subtuneFavorites'
  );
  if (!list) {
    list = {
      id: listeningData.listeningID(),
      name: 'Favorite subtunes',
      kind: 'subtuneFavorites',
      entries: [],
    };
    application.webListeningStore.document.lists.push(list);
  }
  const trackID = application.trackList[application.currentIdx].id,
    existing = list.entries.findIndex(
      (e) => e.trackID === trackID && e.subtune === application.currentSubtune
    );
  if (existing < 0)
    list.entries.push(listeningData.listeningEntry(trackID, application.currentSubtune));
  else list.entries.splice(existing, 1);
  persistWebListening();
  renderListeningUI();
}
function visibleWebLibraryIDs() {
  const needle = application.$('library-search').value.trim().toLocaleLowerCase(),
    favorites = new Set(application.webListeningStore.document.favorites);
  const catalog = new Map(application.webListeningStore.document.catalog.map((t) => [t.id, t]));
  return application.webListeningStore.document.libraryIDs.filter((id) => {
    const track = catalog.get(id);
    return (
      track &&
      (!application.$('never-heard').checked ||
        (!historyView.webHistoryStore.readOnly &&
          !!historyView.webHistoryStore.storage &&
          !historyView.webHistoryStore.document.heard.includes(track.fingerprint) &&
          !historyView.webHistoryStore.document.heardMD5s?.includes(track.md5))) &&
      (!application.$('favorites-only').checked || favorites.has(id)) &&
      (!needle || (track.name + ' ' + track.path).toLocaleLowerCase().includes(needle))
    );
  });
}
function webScopeEntries(scope) {
  let ids = application.webListeningStore.document.libraryIDs;
  if (scope === 'visible') ids = visibleWebLibraryIDs();
  if (scope === 'favorites') {
    const favorites = new Set(application.webListeningStore.document.favorites);
    ids = ids.filter((id) => favorites.has(id));
  }
  if (scope === 'folder') {
    const folder = application
      .$('folder-path')
      .value.trim()
      .replace(/^\/+|\/+$/g, '');
    ids = ids.filter((id) => {
      const path = webCatalogEntry(id)?.path || '';
      const parent = path.split('/').slice(0, -1).join('/');
      return !folder || parent === folder || parent.startsWith(folder + '/');
    });
  }
  return ids.map((id) => listeningData.listeningEntry(id));
}
async function startWebScope(scope) {
  const names = {
    library: 'Library',
    visible: 'Search results',
    favorites: 'Favorites',
    folder: 'Library folder',
  };
  const folder = scope === 'folder' ? application.$('folder-path').value : '';
  const entries = webScopeEntries(scope),
    shuffled = application.$('listening-shuffle').checked;
  const start = shuffled && entries.length ? Math.floor(Math.random() * entries.length) : 0;
  await startWebSequence(
    new listeningData.ListeningSequence({
      name: folder || names[scope],
      localizeName: !folder,
      kind: scope === 'library' ? 'library' : 'selection',
      entries,
      startingAt: start,
      shuffled,
      wraps: scope === 'library' && entries.length > 1,
    })
  );
}
async function startWebList(list, entryID = null) {
  const chosen = list.entries.findIndex((e) => e.id === entryID),
    shuffled = application.$('listening-shuffle').checked;
  const start =
    chosen >= 0
      ? chosen
      : shuffled && list.entries.length
        ? Math.floor(Math.random() * list.entries.length)
        : 0;
  await startWebSequence(
    new listeningData.ListeningSequence({
      name: isFavoriteListName(list) ? 'Favorite subtunes' : list.name,
      localizeName: isFavoriteListName(list),
      kind: 'savedList',
      entries: list.entries,
      startingAt: start,
      shuffled,
    })
  );
}
async function startWebSequence(queue) {
  const generation = ++webQueueGeneration;
  if (!queue.items.length) {
    application.showError(t('This selection is empty.'));
    return;
  }
  let skipped = 0;
  for (let i = 0; i < queue.items.length; i++) {
    const played = await playWebEntry(queue.current, true);
    if (generation !== webQueueGeneration) return;
    if (played) {
      application.listeningQueue = queue;
      application.pendingWebRestore = false;
      persistWebListening();
      switchListeningPage('queue');
      if (skipped)
        application.showError(
          t('{count} unavailable entries skipped. Select their files again to restore access.', {
            count: skipped,
          })
        );
      return;
    }
    skipped++;
    if (!queue.next()) break;
  }
  application.showError(
    t('No entries in this sequence are available. Select the same files or folder again.')
  );
}
async function playWebEntry(entry, autoplay) {
  if (!entry) return false;
  const index = application.trackList.findIndex((t) => t.id === entry.trackID);
  if (index < 0) return false;
  const meta = sid.parseSidHeader(application.trackList[index].buffer),
    sub = entry.subtune ?? 0;
  if (!meta || sub >= meta.subtunesCount) return false;
  return await application.loadTrack(index, autoplay, sub, false);
}
async function advanceWebQueue(forward, autoplay) {
  if (!application.listeningQueue) return;
  const generation = ++webQueueGeneration,
    original = application.listeningQueue;
  const queue = listeningData.ListeningSequence.fromJSON(application.listeningQueue);
  let skipped = 0;
  for (let i = 0; i < Math.max(1, queue.items.length); i++) {
    const entry = forward ? queue.next() : queue.previous();
    if (!entry) {
      if (forward) stopWebSequence();
      else historyView.seekWebPlayback(0);
      return;
    }
    const played = await playWebEntry(entry, autoplay);
    if (generation !== webQueueGeneration || application.listeningQueue !== original) return;
    if (played) {
      application.listeningQueue = queue;
      listeningUI.offset =
        Math.floor(queue.currentIndex / listeningUI.pageSize) * listeningUI.pageSize;
      persistWebListening();
      renderListeningUI();
      if (skipped)
        application.showError(t('{count} unavailable entries skipped.', { count: skipped }));
      return;
    }
    skipped++;
  }
  stopWebSequence();
  application.showError(t('No further entries are available. Select their files again.'));
}
async function enqueueWebEntry(entry) {
  if (!application.listeningQueue && application.currentIdx >= 0)
    makeDefaultWebQueue(application.currentIdx);
  if (application.listeningQueue) application.listeningQueue.enqueueNext(entry);
  else {
    application.listeningQueue = new listeningData.ListeningSequence({
      name: 'Next up',
      localizeName: true,
      entries: [listeningData.listeningEntry(entry.trackID, entry.subtune)],
    });
    await playWebEntry(application.listeningQueue.current, false);
  }
  persistWebListening();
  renderListeningUI();
}
function stopWebSequence() {
  ++webQueueGeneration;
  historyView.observeWebHistory(false, true);
  application.player.stop();
  historyView.seekWebPlayback(0);
  application.lastVisuals.playtime = 0;
  application.setPlayingUI(false);
  persistWebListening();
}
function makeDefaultWebQueue(index) {
  ++webQueueGeneration;
  const entries = webScopeEntries('library');
  const start = entries.findIndex((e) => e.trackID === application.trackList[index]?.id);
  application.listeningQueue = new listeningData.ListeningSequence({
    name: 'Library',
    kind: 'library',
    entries,
    startingAt: Math.max(0, start),
    shuffled: application.$('listening-shuffle').checked,
    wraps: entries.length > 1,
  });
}
async function restoreWebListeningAfterImport() {
  if (!application.pendingWebRestore) return false;
  const saved = application.webListeningStore.document.session && {
    ...application.webListeningStore.document.session,
  };
  const entry =
    application.listeningQueue?.current ||
    (saved && listeningData.listeningEntry(saved.trackID, saved.subtune));
  if (!entry || !(await playWebEntry(entry, false))) return false;
  if (!application.$('listening-shuffle').checked && saved?.trackID === entry.trackID) {
    if (entry.subtune == null) application.setSubtune(saved.subtune);
    application.player.seek(saved.position);
    application.lastVisuals.playtime = saved.position;
  }
  application.pendingWebRestore = false;
  persistWebListening();
  renderListeningUI();
  return true;
}
function persistWebListening() {
  if (!application.webListeningStore || collectionView.webCollectionBusy)
    return Promise.resolve(false);
  const doc = application.webListeningStore.document;
  doc.queue = application.listeningQueue;
  doc.shuffle = application.$('listening-shuffle').checked;
  if (application.trackList[application.currentIdx]?.id)
    doc.session = {
      trackID: application.trackList[application.currentIdx].id,
      subtune: application.currentSubtune,
      position: Math.max(0, application.lastVisuals.playtime || 0),
    };
  const saved = application.webListeningStore.save();
  renderWebStorageStatus();
  return Promise.resolve(saved).then((result) => {
    renderWebStorageStatus();
    return result;
  });
}
function missingWebFileCount() {
  const doc = application.webListeningStore.document,
    loaded = new Set(application.trackList.map((t) => t.id));
  const refs = [
    ...doc.libraryIDs,
    ...doc.lists.flatMap((l) => l.entries.map((e) => e.trackID)),
    ...(application.listeningQueue?.items.map((e) => e.trackID) || []),
  ];
  return new Set(refs.filter((id) => !loaded.has(id))).size;
}
function renderWebStorageStatus() {
  const missing = missingWebFileCount();
  application.$('listening-status').textContent = [
    webStorageProblem(application.webListeningStore.error),
    application.$('never-heard').checked
      ? webStorageProblem(historyView.webHistoryStore?.error)
      : '',
    missing
      ? t(
          'Unavailable files: {count}. Reopen the same files or folder; saved lists do not grant file access.',
          {
            count: missing,
          }
        )
      : '',
  ]
    .filter(Boolean)
    .join('\n');
}
const webSymbolButtonNames = new Map([
  ['↑', t('Move entry up')],
  ['↓', t('Move entry down')],
  ['↗', t('Play next')],
  ['#', t('Choose subtune')],
  ['All', t('Play all subtunes')],
  ['×', t('Remove entry')],
  ['★', t('Remove favorite')],
  ['☆', t('Mark favorite')],
]);
function webButton(label, action, disabled = false, className = '') {
  const button = document.createElement('button');
  button.type = 'button';
  button.textContent = label === 'All' ? t('All') : label;
  button.disabled = disabled;
  button.className = className;
  const name = webSymbolButtonNames.get(label);
  if (name) {
    button.setAttribute('aria-label', name);
    button.title = name;
  }
  button.addEventListener('click', action);
  return button;
}
function webQueueName(queue) {
  if (queue.kind === 'library' && ['Library', 'Bibliothek'].includes(queue.name))
    return t('Library');
  return queue.localizeName ? t(queue.name) : queue.name;
}
function renderListeningUI() {
  if (!application.webListeningStore) return;
  const doc = application.webListeningStore.document,
    readonly = application.webListeningStore.readOnly,
    loaded = new Set(application.trackList.map((t) => t.id));
  if (!selectedWebList()) listeningUI.selectedListID = doc.lists[0]?.id || null;
  for (const page of ['library', 'lists', 'queue', 'history']) {
    const selected = listeningUI.page === page;
    application.$('tab-' + page).setAttribute('aria-selected', String(selected));
    application.$('tab-' + page).tabIndex = selected ? 0 : -1;
    application.$(page + '-panel').hidden = !selected;
    application.$(page + '-tools').hidden = !selected;
  }
  const panel = application.$(listeningUI.page + '-panel');
  if (application.$('collection-actions').parentElement !== panel) {
    panel.prepend(application.$('collection-actions'));
    panel.append(application.trackListContainer, application.$('entries-pagination'));
  }
  for (const id of ['list-picker', 'append-list']) {
    const picker = application.$(id),
      previous = picker.value;
    picker.innerHTML = '';
    const placeholder = document.createElement('option');
    placeholder.value = '';
    placeholder.textContent =
      id === 'append-list' ? t('Add tracks to a list…') : t('Select a list');
    picker.appendChild(placeholder);
    for (const list of doc.lists.filter((l) => id !== 'append-list' || l.kind === 'regular')) {
      const option = document.createElement('option');
      option.value = list.id;
      option.textContent = listDisplayName(list);
      picker.appendChild(option);
    }
    picker.value = id === 'list-picker' ? listeningUI.selectedListID || '' : previous;
  }
  const list = selectedWebList();
  application.$('rename-list').disabled = readonly || !list || list.kind !== 'regular';
  application.$('delete-list').disabled = readonly || !list;
  application.$('play-list').disabled = !list?.entries.length;
  application.$('append-subtune').disabled = readonly || !list || application.currentIdx < 0;
  for (const id of ['save-selection', 'new-list', 'save-queue'])
    application.$(id).disabled = readonly || (id === 'save-queue' && !application.listeningQueue);
  application.$('queue-title').textContent = application.listeningQueue
    ? webQueueName(application.listeningQueue)
    : t('No active queue');
  application.$('queue-position').textContent = application.listeningQueue
    ? `${application.listeningQueue.currentIndex + 1} / ${application.listeningQueue.items.length} · ${application.listeningQueue.shuffled ? t('Shuffle') : t('In order')}`
    : t('Start a selection or a saved list.');
  const navigable = (application.listeningQueue?.items.length || 0) > 1;
  application.$('previous-track').disabled = !navigable;
  application.$('next-track').disabled = !navigable;
  const favorite =
    application.currentIdx >= 0 &&
    doc.lists.some(
      (l) =>
        l.kind === 'subtuneFavorites' &&
        l.entries.some(
          (e) =>
            e.trackID === application.trackList[application.currentIdx].id &&
            e.subtune === application.currentSubtune
        )
    );
  application.$('favorite-subtune').textContent = favorite
    ? t('★ Favorite subtune')
    : t('☆ Favorite subtune');
  application.$('favorite-subtune').disabled = readonly || application.currentIdx < 0;
  application.trackSelect.innerHTML = '';
  const placeholder = document.createElement('option');
  placeholder.value = '';
  const trackCount = application.trackList.length;
  placeholder.textContent =
    trackCount === 1
      ? t('— 1 available tune —')
      : t('— {count} available tunes —', { count: trackCount });
  application.trackSelect.appendChild(placeholder);
  const menuStart = Math.max(
    0,
    Math.min(Math.max(0, application.currentIdx - 100), application.trackList.length - 200)
  );
  for (let i = menuStart; i < Math.min(application.trackList.length, menuStart + 200); i++) {
    const option = document.createElement('option');
    option.value = String(i);
    option.textContent = application.trackList[i].name;
    application.trackSelect.appendChild(option);
  }
  application.trackSelect.value = application.currentIdx >= 0 ? String(application.currentIdx) : '';
  if (listeningUI.page === 'history') {
    historyView.renderWebHistory();
    renderWebStorageStatus();
    return;
  }
  const rows =
    listeningUI.page === 'library'
      ? visibleWebLibraryIDs().map((id) => ({ id, trackID: id, subtune: null }))
      : listeningUI.page === 'lists'
        ? list?.entries || []
        : application.listeningQueue?.items || [];
  listeningUI.offset = Math.min(
    listeningUI.offset,
    Math.max(0, Math.floor((rows.length - 1) / listeningUI.pageSize) * listeningUI.pageSize)
  );
  application.trackListContainer.innerHTML = '';
  for (const [localIndex, entry] of rows
    .slice(listeningUI.offset, listeningUI.offset + listeningUI.pageSize)
    .entries()) {
    const absoluteIndex = listeningUI.offset + localIndex;
    const metadata = webCatalogEntry(entry.trackID),
      row = document.createElement('div');
    row.className = 'listening-entry';
    if (
      listeningUI.page === 'queue'
        ? application.listeningQueue?.currentID === entry.id
        : application.trackList[application.currentIdx]?.id === entry.trackID &&
          (entry.subtune == null || entry.subtune === application.currentSubtune)
    )
      row.classList.add('active');
    const main = webButton(
      '',
      async () => {
        if (listeningUI.page === 'library') {
          const index = application.trackList.findIndex((t) => t.id === entry.trackID);
          if (index >= 0) await application.loadTrack(index, true);
          else application.showError(t('Select this file again to restore access.'));
        } else if (listeningUI.page === 'lists') await startWebList(list, entry.id);
        else if (await playWebEntry(entry, true)) {
          application.listeningQueue.select(entry.id);
          persistWebListening();
          renderListeningUI();
        }
      },
      false,
      'entry-main'
    );
    const title = document.createElement('span');
    title.className = 'entry-title';
    title.textContent = (metadata?.name || entry.trackID).split('/').pop();
    main.title = metadata?.path || entry.trackID;
    const detail = document.createElement('span');
    detail.className = 'entry-detail';
    detail.textContent =
      (listeningUI.page === 'library' && metadata?.path.includes('/')
        ? metadata.path.split('/').slice(0, -1).join('/')
        : entry.subtune == null
          ? t('All subtunes')
          : t('Subtune {index}', { index: entry.subtune + 1 })) +
      (loaded.has(entry.trackID) ? '' : t(' · Select file again'));
    main.appendChild(title);
    main.appendChild(detail);
    row.appendChild(main);
    if (listeningUI.page === 'library') {
      const favorite = doc.favorites.includes(entry.trackID);
      row.appendChild(
        webButton(
          favorite ? '★' : '☆',
          () => {
            if (readonly) return;
            doc.favorites = favorite
              ? doc.favorites.filter((id) => id !== entry.trackID)
              : [...doc.favorites, entry.trackID];
            persistWebListening();
            renderListeningUI();
          },
          readonly,
          'entry-action'
        )
      );
      row.appendChild(
        webButton(
          '↗',
          () => {
            enqueueWebEntry(entry);
          },
          false,
          'entry-action'
        )
      );
      const add = webButton(
        '+',
        () => {
          const target = doc.lists.find((l) => l.id === application.$('append-list').value);
          if (target) appendWebListEntry(target, entry);
        },
        readonly,
        'entry-action'
      );
      add.setAttribute('aria-label', t('Add track to selected list'));
      row.appendChild(add);
    } else {
      for (const [label, delta] of [
        ['↑', -1],
        ['↓', 1],
      ])
        row.appendChild(
          webButton(
            label,
            () => {
              if (listeningUI.page === 'queue') application.listeningQueue.move(entry.id, delta);
              else {
                const index = list.entries.findIndex((e) => e.id === entry.id),
                  target = Math.max(0, Math.min(list.entries.length - 1, index + delta));
                list.entries.splice(target, 0, list.entries.splice(index, 1)[0]);
              }
              persistWebListening();
              renderListeningUI();
            },
            (listeningUI.page === 'lists' && readonly) ||
              (delta < 0 && absoluteIndex === 0) ||
              (delta > 0 && absoluteIndex === rows.length - 1),
            'entry-action'
          )
        );
      if (listeningUI.page === 'lists') {
        row.appendChild(webButton('↗', () => enqueueWebEntry(entry), false, 'entry-action'));
        if (list.kind === 'regular') {
          row.appendChild(
            webButton(
              '#',
              () => {
                listeningUI.editingEntryID = entry.id;
                application.$('entry-subtune').max = metadata?.subtunesCount || 1;
                application.$('entry-subtune').value = (entry.subtune ?? 0) + 1;
                accessibility.showWebDialog(application.$('entry-subtune-dialog'), {
                  initialFocus: application.$('entry-subtune'),
                  fallbackID: 'list-picker',
                });
              },
              readonly,
              'entry-action'
            )
          );
          row.appendChild(
            webButton(
              'All',
              () => {
                entry.subtune = null;
                persistWebListening();
                renderListeningUI();
              },
              readonly,
              'entry-action'
            )
          );
        }
      }
      row.appendChild(
        webButton(
          '×',
          () => {
            if (listeningUI.page === 'queue') application.listeningQueue.remove(entry.id);
            else list.entries = list.entries.filter((e) => e.id !== entry.id);
            persistWebListening();
            renderListeningUI();
          },
          listeningUI.page === 'queue'
            ? application.listeningQueue.currentID === entry.id
            : readonly,
          'entry-action'
        )
      );
    }
    application.trackListContainer.appendChild(row);
  }
  if (!rows.length) {
    const empty = document.createElement('p');
    empty.className = 'track-row empty';
    empty.textContent =
      listeningUI.page === 'library'
        ? t('Load SID files or a folder to begin.')
        : t('No entries yet.');
    application.trackListContainer.appendChild(empty);
  }
  application.$('entries-page').textContent = rows.length
    ? `${listeningUI.offset + 1}–${Math.min(rows.length, listeningUI.offset + listeningUI.pageSize)} / ${rows.length}`
    : t('0 entries');
  application.$('entries-previous').disabled = listeningUI.offset === 0;
  application.$('entries-next').disabled = listeningUI.offset + listeningUI.pageSize >= rows.length;
  renderWebStorageStatus();
}

Object.assign(exports, {
  advanceWebQueue,
  initializeListeningUI,
  listeningUI,
  makeDefaultWebQueue,
  missingWebFileCount,
  persistWebListening,
  renderListeningUI,
  restoreWebListeningAfterImport,
  webButton,
  webCatalogEntry,
});
