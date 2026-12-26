const { t, webProblem, webStorageProblem } = require('./localization.js');
const accessibility = require('./accessibility.js');
const application = require('./app.js');
const audioAssets = require('./audio-assets');
const audit = require('./collection-audit.js');
const collectionView = require('./collection-ui.js');
const collectionData = require('./collection.js');
const historyView = require('./history-ui.js');
const libraryView = require('./listening-ui.js');

let webAuditImportIssues = [];
const auditUI = { controller: null, report: null, selected: new Set(), page: 0, applying: false };
const auditLabels = {
  damaged: t('Damaged or unreadable'),
  unsupported: t('Unsupported'),
  duplicate: t('Identical contents'),
  missingSTIL: t('No STIL association'),
  missingLength: t('Unknown duration'),
  missing: t('Unavailable reference'),
  moved: t('Found again'),
  ambiguous: t('Ambiguous association'),
  changed: t('Changed contents'),
  unverified: t('Unknown identity'),
};
function initializeAuditUI() {
  application.$('audit-open').addEventListener('click', () => {
    accessibility.showWebDialog(application.$('audit-dialog'), { fallbackID: 'audit-open' });
    renderAuditUI();
  });
  application
    .$('audit-close')
    .addEventListener('click', () => application.$('audit-dialog').close());
  application.$('audit-dialog').addEventListener('cancel', (event) => {
    if (auditUI.applying) event.preventDefault();
  });
  application.$('audit-dialog').addEventListener('close', () => {
    auditUI.controller?.abort();
    auditUI.controller = null;
  });
  application.$('audit-cancel').addEventListener('click', () => auditUI.controller?.abort());
  application.$('audit-start').addEventListener('click', startWebAudit);
  application.$('audit-filter').addEventListener('change', () => {
    auditUI.page = 0;
    renderAuditUI();
  });
  application.$('audit-previous').addEventListener('click', () => {
    auditUI.page = Math.max(0, auditUI.page - 1);
    renderAuditUI();
  });
  application.$('audit-next').addEventListener('click', () => {
    auditUI.page++;
    renderAuditUI();
  });
  application.$('audit-apply').addEventListener('click', applyWebAudit);
  application.$('audit-export').addEventListener('click', () => {
    if (!auditUI.report) return;
    const { tracks, baseline, ...report } = auditUI.report;
    collectionView.downloadCollection(
      JSON.stringify(report, null, 2),
      t('Collection-check.vicious-audit.json')
    );
  });
}
async function startWebAudit() {
  if (auditUI.controller || auditUI.applying || collectionView.webCollectionBusy) return;
  const controller = new AbortController();
  auditUI.controller = controller;
  auditUI.report = null;
  auditUI.selected.clear();
  auditUI.page = 0;
  application.$('audit-status').textContent = t('Checking selected files…');
  renderAuditUI();
  try {
    const documents = [application.webListeningStore, historyView.webHistoryStore].map((store) =>
      collectionData.collectionClone(store.document)
    );
    const report = await audit.auditWebCollection(documents, [...application.trackList], {
      signal: controller.signal,
      importIssues: webAuditImportIssues,
      progress: (count, total) => {
        application.$('audit-progress').max = Math.max(1, total);
        application.$('audit-progress').value = count;
        application.$('audit-status').textContent = t('Checked {count} of {total} selected files', {
          count,
          total,
        });
      },
    });
    if (
      auditUI.controller !== controller ||
      controller.signal.aborted ||
      !application.$('audit-dialog').open
    )
      return;
    auditUI.report = report;
    application.$('audit-status').textContent = t(
      'Files checked: {total} · Readable SID files: {valid} · Findings: {count}',
      { total: report.fileCount, valid: report.validCount, count: report.issues.length }
    );
  } catch (error) {
    if (auditUI.controller === controller && application.$('audit-dialog').open)
      application.$('audit-status').textContent =
        error.name === 'AbortError'
          ? t('Check cancelled. Personal data and music files are unchanged.')
          : webProblem(error, 'The collection check failed.');
  } finally {
    if (auditUI.controller === controller) auditUI.controller = null;
    renderAuditUI();
  }
}
function renderAuditUI() {
  const running = !!auditUI.controller || auditUI.applying,
    report = auditUI.report;
  application.$('audit-start').disabled = running || collectionView.webCollectionBusy;
  application.$('audit-cancel').hidden = !auditUI.controller;
  application.$('audit-progress').hidden = !auditUI.controller;
  application.$('audit-close').disabled = auditUI.applying;
  application.$('audit-export').disabled = running || !report;
  application.$('audit-apply').disabled =
    running ||
    collectionView.webCollectionBusy ||
    collectionView.webPersonalStorage.readOnly ||
    !auditUI.selected.size;
  application.$('audit-selection').textContent = t(
    'Selected associations: {count}. Only personal references are updated; the active queue keeps its order and position.',
    { count: auditUI.selected.size }
  );
  const values = (report?.issues || []).filter(
    (issue) =>
      !application.$('audit-filter').value || issue.kind === application.$('audit-filter').value
  );
  auditUI.page = Math.min(auditUI.page, Math.floor(Math.max(0, values.length - 1) / 20));
  const offset = auditUI.page * 20,
    rows = application.$('audit-rows');
  rows.replaceChildren();
  for (const issue of values.slice(offset, offset + 20)) {
    const row = document.createElement('section');
    row.className = 'collection-row';
    const title = document.createElement('h4');
    title.textContent = auditLabels[issue.kind] || issue.kind;
    row.append(title);
    for (const path of issue.paths.slice(0, 3)) {
      const text = document.createElement('p');
      text.textContent = path;
      row.append(text);
    }
    const detail = document.createElement('small');
    detail.textContent =
      issue.detail +
      (issue.reference?.subtune != null
        ? t(' · Subtune {index}', { index: issue.reference.subtune + 1 })
        : '') +
      (issue.paths.length > 3
        ? t(' · Additional paths in the saved report: {count}', { count: issue.paths.length - 3 })
        : '');
    row.append(detail);
    if (issue.canRepair) {
      const label = document.createElement('label'),
        input = document.createElement('input');
      input.type = 'checkbox';
      input.checked = auditUI.selected.has(issue.id);
      input.disabled = running;
      input.addEventListener('change', () => {
        if (input.checked) auditUI.selected.add(issue.id);
        else auditUI.selected.delete(issue.id);
        renderAuditUI();
      });
      label.append(input, document.createTextNode(t('Use this association')));
      row.append(label);
    }
    rows.append(row);
  }
  if (report && !values.length) rows.textContent = t('No findings in this selection.');
  application.$('audit-page').textContent =
    `${values.length ? offset + 1 : 0}–${Math.min(offset + 20, values.length)} / ${values.length}`;
  application.$('audit-previous').disabled = running || !offset;
  application.$('audit-next').disabled = running || offset + 20 >= values.length;
}
async function applyWebAudit() {
  if (
    !auditUI.report ||
    !auditUI.selected.size ||
    auditUI.controller ||
    auditUI.applying ||
    collectionView.webCollectionBusy ||
    collectionView.webPersonalStorage.readOnly
  )
    return;
  const shown = auditUI.report,
    selected = new Set(auditUI.selected);
  auditUI.applying = true;
  // Auch ein noch ladender Titel darf seinen früheren Autoplay-Auftrag nach der Reparatur nicht fortsetzen.
  ++application.playbackGeneration;
  renderAuditUI();
  let wasPlaying = false,
    paused = false;
  try {
    await application.fileImportQueue;
    historyView.observeWebHistory(false, true);
    await libraryView.persistWebListening();
    await historyView.saveWebHistory();
    collectionView.webCollectionBusy = true;
    application.$('player').inert = true;
    const before = [application.webListeningStore, historyView.webHistoryStore].map((store) =>
      collectionData.collectionClone(store.document)
    );
    const verified = await audit.auditWebCollection(before, [...application.trackList]);
    if (!collectionData.collectionEqual(verified.tracks, shown.tracks))
      throw new Error('The selected music changed. Run the collection check again.');
    const result = audit.repairWebAudit(before, shown, selected);
    if (collectionData.collectionEqual(before, result))
      throw new Error('No unchanged personal references remain. Run the collection check again.');
    wasPlaying = application.playingState;
    application.player.stop();
    application.setPlayingUI(false);
    paused = true;
    await collectionView.webPersonalStorage.apply(
      result,
      [...collectionView.webPersonalStorage.saved],
      before
    );
    historyView.webHistoryRecorder.reset();
    historyView.lastHistoryObservation = -1;
    auditUI.report = null;
    auditUI.selected.clear();
    application.$('audit-status').textContent = t(
      'Selected personal references updated. Music files are unchanged.'
    );
  } catch (error) {
    application.$('audit-status').textContent = collectionView.webPersonalStorage.readOnly
      ? webStorageProblem(collectionView.webPersonalStorage.error)
      : webProblem(error, 'The collection check failed.');
  } finally {
    if (paused && wasPlaying) {
      try {
        await application.player.play(audioAssets.workletURL);
        application.setPlayingUI(application.player.playing);
      } catch (error) {
        application.setPlayingUI(false);
        application.$('audit-status').textContent +=
          ' ' + webProblem(error, 'Playback could not resume.');
      }
    }
    collectionView.webCollectionBusy = false;
    auditUI.applying = false;
    application.$('player').inert = false;
    libraryView.renderListeningUI();
    renderAuditUI();
  }
}

Object.assign(exports, { initializeAuditUI });

Object.defineProperties(exports, {
  webAuditImportIssues: {
    enumerable: true,
    get: () => webAuditImportIssues,
    set: (value) => {
      webAuditImportIssues = value;
    },
  },
});
