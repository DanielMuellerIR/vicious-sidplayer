const { t, webDecimal } = require('./localization.js');
const accessibility = require('./accessibility.js');
const analysisData = require('./analysis.js');
const application = require('./app.js');
const audioAssets = require('./audio-assets');
const collectionView = require('./collection-ui.js');
const libraryView = require('./listening-ui.js');

const webAnalysisMix = new analysisData.WebAnalysisMix();
let webAnalysisChip = 0;
function activeWebSIDChips() {
  return application.currentMetadata?.activeSIDChips || [0];
}
function initializeWebAnalysisUI() {
  application.$('analysis-open').addEventListener('click', () => {
    renderWebAnalysisUI();
    accessibility.showWebDialog(application.$('analysis-dialog'), { fallbackID: 'analysis-open' });
  });
  application
    .$('analysis-close')
    .addEventListener('click', () => application.$('analysis-dialog').close());
  application.$('scope-chip').addEventListener('change', () => {
    webAnalysisChip = Number(application.$('scope-chip').value);
    application.phases.fill(0);
    renderWebAnalysisUI();
    renderWebAnalysisValues(true);
  });
  application.$('analysis-clear-solo').addEventListener('click', () => {
    webAnalysisMix.clearSolos();
    applyWebAnalysisMix();
  });
  application.$('analysis-view').addEventListener('change', () => {
    renderWebAnalysisValues(true);
    application.resizeCanvas();
  });
  application.$('loop-a').addEventListener('click', () => {
    webPlaybackLoop.setStart(
      application.lastVisuals.playtime,
      Math.min(1200, application.currentWebDuration())
    );
    applyWebLoop();
  });
  application.$('loop-b').addEventListener('click', () => {
    webPlaybackLoop.setEnd(application.lastVisuals.playtime, application.currentWebDuration());
    applyWebLoop();
  });
  application.$('loop-enabled').addEventListener('change', () => {
    webPlaybackLoop.setEnabled(application.$('loop-enabled').checked);
    applyWebLoop();
  });
  application.$('loop-clear').addEventListener('click', clearWebLoopMarkers);
  application.player.loopStateCallback = (status) => {
    webLoopStatus = status;
    if ((status === 'off' || status === 'error') && !application.player.loopRange)
      webPlaybackLoop.setEnabled(false);
    renderWebLoop();
  };
  renderWebLoop();
  applyWebAnalysisMix();
}
function applyWebAnalysisMix() {
  application.player.setMutedChannels(webAnalysisMix.effectiveMuted(activeWebSIDChips()));
  renderWebAnalysisUI();
}
function renderWebAnalysisUI() {
  const chips = activeWebSIDChips();
  if (!chips.includes(webAnalysisChip)) webAnalysisChip = chips[0];
  const picker = application.$('scope-chip');
  picker.replaceChildren();
  for (const chip of chips) {
    const option = document.createElement('option');
    option.value = String(chip);
    option.textContent = `SID ${chip + 1}`;
    picker.append(option);
  }
  picker.value = String(webAnalysisChip);
  application.$('scope-chip-label').hidden = chips.length === 1;
  const model = application.currentMetadata?.chipModels?.[webAnalysisChip];
  application.$('scope-model').textContent =
    `SID ${webAnalysisChip + 1}${model ? ' · ' + model : ''}`;
  const container = application.$('analysis-groups');
  container.replaceChildren();
  for (const chip of chips) {
    const section = document.createElement('section');
    section.className = 'analysis-chip';
    const header = document.createElement('div');
    header.className = 'analysis-chip-header';
    const title = document.createElement('strong');
    title.textContent = `SID ${chip + 1}${application.currentMetadata?.chipModels?.[chip] ? ' · ' + application.currentMetadata.chipModels[chip] : ''}`;
    const chipMute = libraryView.webButton(
      t('Mute chip'),
      () => {
        webAnalysisMix.toggleChipMuted(chip);
        applyWebAnalysisMix();
      },
      collectionView.webCollectionBusy
    );
    chipMute.setAttribute('aria-label', t('Mute SID {chip}', { chip: chip + 1 }));
    chipMute.setAttribute('aria-pressed', String(webAnalysisMix.chipMuted[chip]));
    header.append(title, chipMute);
    section.append(header);
    const voices = document.createElement('div');
    voices.className = 'analysis-voices';
    for (let voice = 0; voice < 3; voice++) {
      const channel = chip * 3 + voice,
        column = document.createElement('div');
      column.className = 'analysis-voice';
      const label = document.createElement('strong');
      label.textContent = `V${voice + 1}`;
      const mute = libraryView.webButton(
        t('Mute'),
        () => {
          webAnalysisMix.toggleChannelMuted(channel);
          applyWebAnalysisMix();
        },
        collectionView.webCollectionBusy
      );
      const solo = libraryView.webButton(
        'Solo',
        () => {
          webAnalysisMix.toggleSolo(channel);
          applyWebAnalysisMix();
        },
        collectionView.webCollectionBusy
      );
      mute.setAttribute(
        'aria-label',
        t('Mute SID {chip}, voice {voice}', { chip: chip + 1, voice: voice + 1 })
      );
      mute.setAttribute('aria-pressed', String(webAnalysisMix.channelMuted[channel]));
      solo.setAttribute(
        'aria-label',
        t('Solo SID {chip}, voice {voice}', { chip: chip + 1, voice: voice + 1 })
      );
      solo.setAttribute('aria-pressed', String(webAnalysisMix.soloChannels.has(channel)));
      const actions = document.createElement('div');
      actions.className = 'analysis-voice-actions';
      actions.append(mute, solo);
      column.append(label, actions);
      voices.append(column);
    }
    section.append(voices);
    container.append(section);
  }
  application.$('analysis-clear-solo').disabled = webAnalysisMix.soloChannels.size === 0;
  application.$('analysis-open').textContent = webAnalysisMix.soloChannels.size
    ? t('Mix / Solo •')
    : t('Mix / Solo');
  application.resizeCanvas();
}

const webPlaybackLoop = new analysisData.WebPlaybackLoop();
let webLoopStatus = 'off';
function applyWebLoop() {
  application.player.setLoopRange(
    webPlaybackLoop.enabled ? webPlaybackLoop.range : null,
    audioAssets.loopWorkerSource
  );
  renderWebLoop();
}
function renderWebLoop() {
  const time = (value) => (value == null ? '—' : webDecimal(value, 2) + ' s');
  application.$('loop-markers').textContent =
    `A ${time(webPlaybackLoop.start)} · B ${time(webPlaybackLoop.end)}`;
  application.$('loop-b').disabled =
    webPlaybackLoop.start == null || collectionView.webCollectionBusy;
  application.$('loop-a').disabled = !application.player.loaded || collectionView.webCollectionBusy;
  application.$('loop-enabled').disabled =
    !webPlaybackLoop.range || collectionView.webCollectionBusy;
  application.$('loop-enabled').checked = webPlaybackLoop.enabled;
  application.$('loop-status').textContent =
    {
      preparing: t('Preparing loop…'),
      waiting: t('Loop starts with playback.'),
      ready: t('A/B loop active'),
      error: t('Could not prepare loop.'),
    }[webLoopStatus] || t('Minimum interval: 0.25 s. A seek outside A/B turns the loop off.');
}
function clearWebLoopMarkers() {
  webPlaybackLoop.clear();
  applyWebLoop();
}
let webAnalysisLastPaint = -Infinity;
function renderWebAnalysisValues(force = false) {
  if (!force && document.hidden) return;
  const now = performance.now();
  if (!force && now - webAnalysisLastPaint < 100) return;
  webAnalysisLastPaint = now;
  const mode = application.$('analysis-view').value;
  application.$('scope-canvas').hidden = mode !== 'scope';
  application.$('analysis-values').hidden = mode === 'scope';
  if (mode === 'scope') return;
  const target = application.$('analysis-values');
  target.replaceChildren();
  const visuals = application.lastVisuals.chips?.[webAnalysisChip] || application.lastVisuals;
  const base = visuals.baseAddress || 0xd400;
  const heading = document.createElement('div');
  heading.className = 'analysis-value-heading';
  heading.textContent = `SID ${webAnalysisChip + 1} · $${base.toString(16).toUpperCase()} · ${application.currentMetadata?.chipModels?.[webAnalysisChip] || '—'} · ${(application.lastVisuals.clock || 'pal').toUpperCase()}`;
  target.append(heading);
  if (mode === 'piano') {
    for (let voice = 0; voice < 3; voice++) {
      const pitch = analysisData.sidPitch(
        visuals.frequencies?.[voice],
        application.lastVisuals.clock,
        visuals.waveforms?.[voice],
        visuals.envelopes?.[voice]
      );
      const row = document.createElement('div');
      row.className = 'pitch-row';
      const muted = webAnalysisMix.effectiveMuted(activeWebSIDChips())[webAnalysisChip * 3 + voice];
      if (muted) row.classList.add('muted');
      const label = document.createElement('div');
      label.textContent = `V${voice + 1} · ${pitch ? pitch.name + ' · ' + webDecimal(pitch.hertz, 1) + ' Hz · ' + webDecimal(pitch.cents, 0) + ' ct' : '— · ' + webDecimal(((visuals.frequencies?.[voice] || 0) * (application.lastVisuals.clock === 'ntsc' ? 1022727 : 985248)) / 16777216, 1) + ' Hz'} · G${visuals.gates?.[voice] || 0} · ${Math.round((visuals.envelopes?.[voice] || 0) * 100)}%`;
      const keys = document.createElement('div');
      keys.className = 'piano-keys';
      keys.setAttribute('aria-hidden', 'true');
      for (let key = 0; key < 12; key++) {
        const element = document.createElement('span');
        if ([1, 3, 6, 8, 10].includes(key)) element.classList.add('black-key');
        if (pitch?.midiNote % 12 === key) element.classList.add('active-key');
        keys.append(element);
      }
      row.append(label, keys);
      target.append(row);
    }
  } else {
    const table = document.createElement('table');
    table.className = 'register-values';
    for (const offset of [...Array(25).keys(), 27, 28]) {
      const row = document.createElement('tr');
      for (const value of [
        '$' + (base + offset).toString(16).toUpperCase().padStart(4, '0'),
        analysisData.sidRegisterLabel(offset),
        (visuals.registers?.[offset] || 0).toString(16).toUpperCase().padStart(2, '0'),
      ]) {
        const cell = document.createElement('td');
        cell.textContent = value;
        row.append(cell);
      }
      table.append(row);
    }
    target.append(table);
  }
  const hint = document.createElement('p');
  hint.className = 'analysis-hint';
  hint.textContent =
    mode === 'piano'
      ? t(
          'Approximate register pitch, A4 = 440 Hz. Noise, combined waveforms and digi samples cannot be identified reliably.'
        )
      : t('Written registers and emulated OSC3/ENV3 values. Read only.');
  target.append(hint);
}

Object.assign(exports, {
  activeWebSIDChips,
  applyWebAnalysisMix,
  clearWebLoopMarkers,
  initializeWebAnalysisUI,
  renderWebAnalysisValues,
  webAnalysisMix,
  webPlaybackLoop,
});

Object.defineProperties(exports, {
  webAnalysisChip: { enumerable: true, get: () => webAnalysisChip },
});
