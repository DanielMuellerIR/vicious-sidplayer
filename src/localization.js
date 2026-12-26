// Englisch steht in der Oberfläche und dient als gemeinsamer Schlüssel.
// Die erste Browsersprache legt die Sprache beim Öffnen fest.
const preferredLanguage = globalThis.navigator?.languages?.[0] || globalThis.navigator?.language;
const webLocale = /^de(?:-|$)/i.test(preferredLanguage || '') ? 'de' : 'en';

const german = new Map([
  ['DROP .SID FILE', '.SID-DATEIEN HIER ABLEGEN'],
  ['TUNE:', 'TITEL:'],
  ['Selected SID file', 'Ausgewählte SID-Datei'],
  ['Load SID files', 'SID-Dateien laden'],
  ['LOAD .SID', '.SID LADEN'],
  ['Load a SID folder', 'SID-Ordner öffnen'],
  ['FOLDER', 'ORDNER'],
  ['AUTO NEXT', 'AUTOMATISCH WEITER'],
  ['CLOCK:', 'TAKT:'],
  ['C64 clock', 'C64-Takt'],
  ['Previous subtune', 'Vorheriger Subtune'],
  ['Next subtune', 'Nächster Subtune'],
  ['Previous listening entry', 'Vorheriger Eintrag'],
  ['Next listening entry', 'Nächster Eintrag'],
  ['Shuffle', 'Zufall'],
  ['▶ PLAY', '▶ START'],
  ['Playback position', 'Wiedergabeposition'],
  ['SID oscilloscope', 'SID-Oszilloskop'],
  ['■ STOP', '■ STOPP'],
  ['VOL:', 'LAUTST.:'],
  ['Volume', 'Lautstärke'],
  ['Collection view', 'Sammlungsansicht'],
  ['Music', 'Musik'],
  ['Lists', 'Listen'],
  ['Queue', 'Warteschlange'],
  ['History', 'Verlauf'],
  ['Import / export personal collection', 'Sammlungsdaten importieren / exportieren'],
  ['Check collection / find missing files', 'Sammlung prüfen / Dateien suchen'],
  ['Search titles or folders', 'Titel oder Ordner suchen'],
  ['Favorites only', 'Nur Favoriten'],
  ['Never heard', 'Nie gehört'],
  ['Play all', 'Alles abspielen'],
  ['Play results', 'Ergebnisse abspielen'],
  ['Favorites', 'Favoriten'],
  ['Folder path', 'Ordnerpfad'],
  ['Play folder', 'Ordner abspielen'],
  ['Save results', 'Ergebnisse speichern'],
  ['Clear', 'Leeren'],
  ['List for adding tracks', 'Liste zum Hinzufügen von Titeln'],
  ['Add tracks to a list…', 'Titel zu einer Liste hinzufügen …'],
  ['Previous page', 'Vorherige Seite'],
  ['Next page', 'Nächste Seite'],
  ['Saved listening list', 'Gespeicherte Hörliste'],
  ['New', 'Neu'],
  ['Rename', 'Umbenennen'],
  ['Delete', 'Löschen'],
  ['Play list', 'Liste abspielen'],
  ['Add current subtune', 'Aktuellen Subtune hinzufügen'],
  [
    'List changes apply the next time you start it.',
    'Änderungen gelten beim nächsten Start der Liste.',
  ],
  ['Save as list', 'Als Liste speichern'],
  ['End queue', 'Warteschlange beenden'],
  ['Personal data view', 'Ansicht der persönlichen Daten'],
  ['Listening history', 'Hörverlauf'],
  ['Bookmarks', 'Lesezeichen'],
  ['Personal notes', 'Persönliche Notizen'],
  ['Bookmark', 'Lesezeichen'],
  ['Note', 'Notiz'],
  ['Clear history', 'Verlauf löschen'],
  [
    'Up to 2,000 plays / 180 days. Heard status stays until you clear history.',
    'Bis zu 2.000 Wiedergaben / 180 Tage. Der Status „gehört“ bleibt bis zum Löschen des Verlaufs erhalten.',
  ],
  ['Current SID information', 'Informationen zur aktuellen SID-Datei'],
  ['TITLE:', 'TITEL:'],
  ['COMPOSER:', 'KOMPONIST:'],
  ['☆ Favorite subtune', '☆ Subtune als Favorit'],
  ['Scope', 'Oszilloskop'],
  ['Displayed SID chip', 'Angezeigter SID-Chip'],
  ['View', 'Ansicht'],
  ['Analysis view', 'Analyseansicht'],
  ['Piano / Hz', 'Klavier / Hz'],
  ['Registers', 'Register'],
  ['Mix / Solo', 'Mix / Solo'],
  ['Set A', 'A setzen'],
  ['Set B', 'B setzen'],
  ['Clear A/B markers', 'A/B-Marken löschen'],
  ['Save listening list', 'Hörliste speichern'],
  ['Cancel', 'Abbrechen'],
  ['Save', 'Speichern'],
  ['Choose subtune', 'Subtune wählen'],
  ['Apply', 'Übernehmen'],
  ['DARK', 'DUNKEL'],
  ['■ IDLE', '■ BEREIT'],
  ['Personal note', 'Persönliche Notiz'],
  ['Applies to', 'Gilt für'],
  ['This subtune', 'Diesen Subtune'],
  ['Whole file', 'Ganze Datei'],
  ['Name or note', 'Name oder Notiz'],
  ['SID mix', 'SID-Mix'],
  ['Close', 'Schließen'],
  ['Clear solos', 'Solos aufheben'],
  [
    'Multiple solos play together. Voice and chip mutes stay active and take priority. Solos on inactive chips do not silence the current tune.',
    'Mehrere Solos spielen gemeinsam. Stummgeschaltete Stimmen und Chips bleiben stumm. Solos auf inaktiven Chips schalten den aktuellen Titel nicht stumm.',
  ],
  ['Check collection', 'Sammlung prüfen'],
  [
    'Checks the files selected in this session. Reopen files or a folder to find saved references again. A browser cannot prove that an unselected file was deleted. Music files are never modified or deleted.',
    'Prüft die in dieser Sitzung ausgewählten Dateien. Öffne Dateien oder Ordner erneut, um gespeicherte Verweise wieder zuzuordnen. Der Browser kann nicht feststellen, ob eine nicht ausgewählte Datei gelöscht wurde. Musikdateien werden weder verändert noch gelöscht.',
  ],
  [
    'STIL and native song-length databases are unavailable in the web player.',
    'STIL und die Längendatenbanken der nativen Apps stehen im Webplayer nicht zur Verfügung.',
  ],
  ['Check selected files', 'Ausgewählte Dateien prüfen'],
  ['Collection check progress', 'Fortschritt der Sammlungsprüfung'],
  ['Cancel check', 'Prüfung abbrechen'],
  ['Save report', 'Bericht speichern'],
  ['Findings', 'Befunde'],
  ['All findings', 'Alle Befunde'],
  ['Damaged or unreadable', 'Beschädigt oder unlesbar'],
  ['Unsupported', 'Nicht unterstützt'],
  ['Identical contents', 'Identische Inhalte'],
  ['Unknown duration', 'Unbekannte Dauer'],
  ['Unavailable reference', 'Verweis nicht verfügbar'],
  ['Found again', 'Wiedergefunden'],
  ['Ambiguous association', 'Mehrdeutige Zuordnung'],
  ['Changed contents', 'Geänderter Inhalt'],
  ['Unknown identity', 'Unbekannte Identität'],
  ['Previous', 'Zurück'],
  ['Next', 'Weiter'],
  ['Update selected references', 'Ausgewählte Verweise aktualisieren'],
  ['Personal collection', 'Persönliche Sammlung'],
  [
    'Exchange favorites, lists, bookmarks and notes with the Mac and iPhone apps. Music files and file permissions are never included.',
    'Tausche Favoriten, Listen, Lesezeichen und Notizen mit der Mac- und iPhone-App aus. Musikdateien und Zugriffsrechte sind in der Sammlungsdatei nicht enthalten.',
  ],
  ['Action', 'Aktion'],
  ['Import collection file', 'Sammlungsdatei importieren'],
  ["Export this browser's collection", 'Sammlung dieses Browsers exportieren'],
  ['Collection JSON file', 'JSON-Sammlungsdatei'],
  ['Included data', 'Enthaltene Daten'],
  ['Refresh preview', 'Vorschau aktualisieren'],
  ['Save original file', 'Originaldatei speichern'],
  ['Import selected data', 'Ausgewählte Daten importieren'],
  [
    'Export this partial or unverified collection; keep all unresolved data in this browser.',
    'Diese unvollständige oder ungeprüfte Sammlung exportieren. Alle nicht zugeordneten Daten bleiben in diesem Browser erhalten.',
  ],
  ['Download collection JSON', 'JSON-Sammlungsdatei herunterladen'],
  ['{position} of {duration}', '{position} von {duration}'],
  ['{volume} percent', '{volume} Prozent'],
  ['{count} minute', '{count} Minute'],
  ['{count} minutes', '{count} Minuten'],
  ['{count} second', '{count} Sekunde'],
  ['{count} seconds', '{count} Sekunden'],
  ['Fallback duration', 'Angenommene Dauer'],
  ['Duration embedded in the SID file', 'In der SID-Datei eingebettete Dauer'],
  ['No .sid files found in drop.', 'In der Auswahl wurden keine .sid-Dateien gefunden.'],
  ['Unknown dropped item', 'Unbekanntes abgelegtes Objekt'],
  ['SID files larger than 32 MiB are not read.', 'SID-Dateien über 32 MiB werden nicht gelesen.'],
  [
    'This SID file could not be read or is empty.',
    'Die SID-Datei ist leer oder konnte nicht gelesen werden.',
  ],
  ['Unknown Composer', 'Unbekannter Komponist'],
  ['C64 Chiptune', 'C64-Chiptune'],
  ['▶ ACTIVE', '▶ WIEDERGABE'],
  ['LIGHT', 'HELL'],
  ['GATE:ON ', 'GATE:AN '],
  ['GATE:OFF', 'GATE:AUS'],
  [
    'Could not read: {paths}{remaining}. Use Open Folder to try again.',
    'Nicht lesbar: {paths}{remaining}. Versuche es erneut über „Ordner“.',
  ],
  ['SUBTUNE: {index}/{count}', 'SUBTUNE: {index}/{count}'],
  [
    'SID {chip} V{voice} · {wave} [{gate}] Freq:{frequency} Env:{envelope}',
    'SID {chip} V{voice} · {wave} [{gate}] Freq.:{frequency} Hüllk.:{envelope}',
  ],
  ['SID {chip} · {model} // 3 TRACES', 'SID {chip} · {model} // 3 SPUREN'],
  ['Mute chip', 'Chip stummschalten'],
  ['Mute', 'Stumm'],
  ['Mix / Solo •', 'Mix / Solo •'],
  ['Preparing loop…', 'Schleife wird vorbereitet …'],
  ['Loop starts with playback.', 'Die Schleife beginnt mit der Wiedergabe.'],
  ['A/B loop active', 'A/B-Schleife aktiv'],
  ['Could not prepare loop.', 'Die Schleife konnte nicht vorbereitet werden.'],
  [
    'Minimum interval: 0.25 s. A seek outside A/B turns the loop off.',
    'Mindestabstand: 0,25 s. Ein Sprung aus dem A/B-Bereich schaltet die Schleife aus.',
  ],
  [
    'Approximate register pitch, A4 = 440 Hz. Noise, combined waveforms and digi samples cannot be identified reliably.',
    'Geschätzte Tonhöhe aus den Registern, A4 = 440 Hz. Rauschen, kombinierte Wellenformen und Digi-Samples lassen sich nicht zuverlässig erkennen.',
  ],
  [
    'Written registers and emulated OSC3/ENV3 values. Read only.',
    'Geschriebene Register und emulierte OSC3-/ENV3-Werte. Nur Anzeige.',
  ],
  ['Mute SID {chip}', 'SID {chip} stummschalten'],
  ['Mute SID {chip}, voice {voice}', 'SID {chip}, Stimme {voice} stummschalten'],
  ['Solo SID {chip}, voice {voice}', 'SID {chip}, Stimme {voice} solo'],
  ['FREQ LO', 'FREQUENZ LO'],
  ['FREQ HI', 'FREQUENZ HI'],
  ['PULSE LO', 'PULS LO'],
  ['PULSE HI', 'PULS HI'],
  ['CONTROL', 'STEUERUNG'],
  ['ATTACK/DECAY', 'ATTACK/DECAY'],
  ['SUSTAIN/RELEASE', 'SUSTAIN/RELEASE'],
  ['CUTOFF LO', 'GRENZFREQ. LO'],
  ['CUTOFF HI', 'GRENZFREQ. HI'],
  ['RESONANCE/ROUTING', 'RESONANZ/ROUTING'],
  ['MODE/VOLUME', 'MODUS/LAUTSTÄRKE'],
  ['OSC3 (emulated)', 'OSC3 (emuliert)'],
  ['ENV3 (emulated)', 'ENV3 (emuliert)'],
  ['New listening list', 'Neue Hörliste'],
  ['Rename list', 'Liste umbenennen'],
  [
    'Delete this saved list? Music files are kept.',
    'Diese gespeicherte Liste löschen? Die Musikdateien bleiben erhalten.',
  ],
  ['Save queue', 'Warteschlange speichern'],
  [
    'Clear the library and queue? Saved lists and music files are kept.',
    'Bibliothek und Warteschlange leeren? Gespeicherte Listen und Musikdateien bleiben erhalten.',
  ],
  ['This selection is empty.', 'Diese Auswahl ist leer.'],
  [
    'No entries in this sequence are available. Select the same files or folder again.',
    'In dieser Wiedergabefolge ist kein Eintrag verfügbar. Wähle dieselben Dateien oder denselben Ordner erneut aus.',
  ],
  [
    'No further entries are available. Select their files again.',
    'Keine weiteren Einträge verfügbar. Wähle die zugehörigen Dateien erneut aus.',
  ],
  ['Move entry up', 'Eintrag nach oben verschieben'],
  ['Move entry down', 'Eintrag nach unten verschieben'],
  ['Play next', 'Als Nächstes abspielen'],
  ['Play all subtunes', 'Alle Subtunes abspielen'],
  ['Remove entry', 'Eintrag entfernen'],
  ['Remove favorite', 'Favorit entfernen'],
  ['Mark favorite', 'Als Favorit markieren'],
  ['Select a list', 'Liste auswählen'],
  ['No active queue', 'Keine aktive Warteschlange'],
  ['In order', 'Der Reihe nach'],
  ['Start a selection or a saved list.', 'Starte eine Auswahl oder eine gespeicherte Liste.'],
  ['★ Favorite subtune', '★ Subtune als Favorit'],
  [
    'Select this file again to restore access.',
    'Wähle diese Datei erneut aus, um den Zugriff wiederherzustellen.',
  ],
  ['All subtunes', 'Alle Subtunes'],
  [' · Select file again', ' · Datei erneut auswählen'],
  ['Add track to selected list', 'Titel zur ausgewählten Liste hinzufügen'],
  ['Load SID files or a folder to begin.', 'Lade SID-Dateien oder öffne einen Ordner.'],
  ['No entries yet.', 'Noch keine Einträge.'],
  ['0 entries', '0 Einträge'],
  [
    '{count} unavailable entries skipped. Select their files again to restore access.',
    '{count} nicht verfügbare Einträge übersprungen. Wähle die zugehörigen Dateien erneut aus.',
  ],
  ['{count} unavailable entries skipped.', '{count} nicht verfügbare Einträge übersprungen.'],
  [
    'Unavailable files: {count}. Reopen the same files or folder; saved lists do not grant file access.',
    'Fehlende Dateien: {count}. Wähle dieselben Dateien oder denselben Ordner erneut aus. Gespeicherte Listen gewähren keinen Dateizugriff.',
  ],
  ['— 1 available tune —', '— 1 verfügbarer Titel —'],
  ['— {count} available tunes —', '— {count} verfügbare Titel —'],
  ['Subtune {index}', 'Subtune {index}'],
  ['All', 'Alle'],
  ['Library', 'Bibliothek'],
  ['Search results', 'Suchergebnisse'],
  ['Library folder', 'Bibliotheksordner'],
  ['Next up', 'Als Nächstes'],
  ['Favorite subtunes', 'Lieblings-Subtunes'],
  [
    'Clear all listening history and heard status? Bookmarks, notes and music files are kept.',
    'Den gesamten Hörverlauf und den Status „gehört“ löschen? Lesezeichen, Notizen und Musikdateien bleiben erhalten.',
  ],
  [
    'Personal data is too large or invalid. Existing data is kept.',
    'Die persönlichen Daten sind zu groß oder ungültig. Vorhandene Daten bleiben erhalten.',
  ],
  [
    'Position jumps are supported up to 20:00 min. Your saved position is kept.',
    'Sprünge sind bis 20:00 min möglich. Die gespeicherte Position bleibt erhalten.',
  ],
  [
    'Several files have this content. Select the intended file in Music.',
    'Mehrere Dateien haben diesen Inhalt. Wähle die gewünschte Datei unter „Musik“ aus.',
  ],
  [
    'This file is unavailable. Select its file or folder again.',
    'Diese Datei ist nicht verfügbar. Wähle sie oder ihren Ordner erneut aus.',
  ],
  [' · whole file', ' · ganze Datei'],
  ['Edit note', 'Notiz bearbeiten'],
  ['From start', 'Vom Anfang'],
  ['Position jumps are supported up to 20:00 min.', 'Sprünge sind bis 20:00 min möglich.'],
  ['Delete bookmark', 'Lesezeichen löschen'],
  [
    'Nothing heard yet. Playback is recorded after ten seconds.',
    'Noch nichts gehört. Die Wiedergabe wird nach zehn Sekunden erfasst.',
  ],
  [
    'No saved entries yet. Add one from the current track.',
    'Noch keine gespeicherten Einträge. Du kannst einen Eintrag zum aktuellen Titel hinzufügen.',
  ],
  [' · Subtune {index}', ' · Subtune {index}'],
  ['{date} · {time} heard', '{date} · {time} gehört'],
  ['At {time}', 'Bei {time}'],
  ['Untitled', 'Ohne Titel'],
  ['File favorites', 'Dateifavoriten'],
  ['Lists and favorite subtunes', 'Listen und Lieblings-Subtunes'],
  ['File and subtune notes', 'Datei- und Subtune-Notizen'],
  ['Listening history and heard status', 'Hörverlauf und Status „gehört“'],
  [
    'Export download prepared. Your browser controls where it is saved.',
    'Der Export ist zum Download bereit. Der Browser bestimmt den Speicherort.',
  ],
  [
    'This browser cannot validate portable Unicode text. Collection exchange is unavailable.',
    'Dieser Browser kann Unicode-Texte für den Austausch nicht prüfen. Der Sammlungsaustausch ist nicht verfügbar.',
  ],
  [
    'Personal end times are not supported by the web player and are excluded. The original collection file is unchanged.',
    'Der Webplayer unterstützt keine persönlichen Endzeiten und lässt sie aus. Die ursprüngliche Sammlungsdatei bleibt unverändert.',
  ],
  ['Read existing and imported values', 'Vorhandene und importierte Werte ansehen'],
  ['Existing', 'Vorhanden'],
  ['Imported', 'Importiert'],
  ['Keep existing', 'Vorhandenen Wert behalten'],
  ['Use imported', 'Importierten Wert verwenden'],
  [
    'This ID belongs to a different list kind. The existing list is kept.',
    'Diese ID gehört zu einem anderen Listentyp. Die vorhandene Liste bleibt erhalten.',
  ],
  [
    'File not selected. Personal MD5 data stays available.',
    'Datei nicht ausgewählt. Die persönlichen MD5-Daten bleiben verfügbar.',
  ],
  ['The selected file has different content.', 'Die ausgewählte Datei hat einen anderen Inhalt.'],
  ['Several selected files have this content.', 'Mehrere ausgewählte Dateien haben diesen Inhalt.'],
  [
    'Select this file again before using it.',
    'Wähle diese Datei erneut aus, bevor du sie verwendest.',
  ],
  [
    'This subtune does not exist in the selected file.',
    'Dieser Subtune ist in der ausgewählten Datei nicht vorhanden.',
  ],
  [
    'The archive has no matching content proof. Accept this path only if it is the intended file.',
    'Der Dateiinhalt lässt sich mit dem Archiv nicht bestätigen. Übernimm diesen Pfad nur, wenn er zur gewünschten Datei führt.',
  ],
  ['Accept this unverified path', 'Diesen ungeprüften Pfad übernehmen'],
  ['No conflicts or unresolved references', 'Keine Konflikte oder nicht zugeordneten Verweise'],
  [
    'The browser has insufficient storage for a safe import. Existing data is preserved.',
    'Der Browser hat zu wenig Speicherplatz für einen sicheren Import. Vorhandene Daten bleiben erhalten.',
  ],
  [' End times in this file: {count}.', ' Endzeiten in dieser Datei: {count}.'],
  [
    '{additions} added · {updates} updated · {duplicates} unchanged · {heard} marked as heard',
    '{additions} hinzugefügt · {updates} aktualisiert · {duplicates} unverändert · {heard} als gehört markiert',
  ],
  [
    'Import while skipping {count} unresolved favorite/list entries. Missing bookmarks and notes are kept.',
    'Beim Import {count} nicht zugeordnete Favoriten und Listeneinträge überspringen. Fehlende Lesezeichen und Notizen bleiben erhalten.',
  ],
  [
    '{omitted} legacy references or heard marks cannot be exported without verified music. {unverified} favorites/list entries have no verified MD5. Unresolved legacy data stays in this browser. Select its music files again to verify the content.',
    '{omitted} ältere Verweise oder Gehört-Markierungen lassen sich ohne bestätigte Musikdateien nicht exportieren. {unverified} Favoriten oder Listeneinträge haben keine geprüfte MD5-Summe. Nicht zugeordnete ältere Daten bleiben in diesem Browser. Wähle die zugehörigen Musikdateien erneut aus, um den Inhalt zu prüfen.',
  ],
  ['Conflict choice: {label}', 'Konflikt lösen: {label}'],
  ['{first}–{last} of {total}', '{first}–{last} von {total}'],
  [
    'Import complete: {additions} added, {updates} updated. The active queue and playback position are preserved.',
    'Import abgeschlossen: {additions} hinzugefügt, {updates} aktualisiert. Die aktive Warteschlange und die Wiedergabeposition bleiben erhalten.',
  ],
  ['Personal-collection.vicious-collection.json', 'Persönliche-Sammlung.vicious-collection.json'],
  ['Original.vicious-collection.json', 'Original.vicious-collection.json'],
  ['No STIL association', 'Keine STIL-Zuordnung'],
  ['Checking selected files…', 'Ausgewählte Dateien werden geprüft …'],
  [
    'Check cancelled. Personal data and music files are unchanged.',
    'Prüfung abgebrochen. Persönliche Daten und Musikdateien sind unverändert.',
  ],
  ['Use this association', 'Diese Zuordnung verwenden'],
  ['No findings in this selection.', 'Keine Befunde in dieser Auswahl.'],
  [
    'Selected personal references updated. Music files are unchanged.',
    'Ausgewählte persönliche Verweise aktualisiert. Die Musikdateien sind unverändert.',
  ],
  ['Collection-check.vicious-audit.json', 'Sammlungsprüfung.vicious-audit.json'],
  ['Checked {count} of {total} selected files', '{count} von {total} ausgewählten Dateien geprüft'],
  [
    'Files checked: {total} · Readable SID files: {valid} · Findings: {count}',
    'Geprüfte Dateien: {total} · Lesbare SID-Dateien: {valid} · Befunde: {count}',
  ],
  [
    'Selected associations: {count}. Only personal references are updated; the active queue keeps its order and position.',
    'Ausgewählte Zuordnungen: {count}. Die Aktualisierung ändert persönliche Verweise. Reihenfolge und Position der aktiven Warteschlange bleiben erhalten.',
  ],
  [
    ' · Additional paths in the saved report: {count}',
    ' · Weitere Pfade im gespeicherten Bericht: {count}',
  ],
  [
    'SID files larger than 32 MiB are unsupported.',
    'SID-Dateien über 32 MiB werden nicht unterstützt.',
  ],
  [
    'The selected file has no readable SID header.',
    'Die ausgewählte Datei hat keinen lesbaren SID-Header.',
  ],
  [
    'Complete file contents are identical. All files are kept.',
    'Die Dateien sind inhaltlich identisch. Alle Dateien bleiben erhalten.',
  ],
  [
    'Several selected files have this content. No automatic association is made.',
    'Mehrere ausgewählte Dateien haben diesen Inhalt. Es erfolgt keine automatische Zuordnung.',
  ],
  [
    'This reference is unavailable or has no verified identity. Reopen its files or folder; this browser cannot prove that a file was deleted.',
    'Dieser Verweis ist nicht verfügbar oder unbestätigt. Öffne die zugehörigen Dateien oder Ordner erneut. Der Browser kann nicht feststellen, ob eine Datei gelöscht wurde.',
  ],
  [
    'Only the fallback duration is known for {unknown} of {total} subtunes. Native databases are unavailable here.',
    'Bei {unknown} von {total} Subtunes ist nur die angenommene Dauer bekannt. Die Längendatenbanken der nativen Apps stehen hier nicht zur Verfügung.',
  ],
  ['Identical file content found: {path}', 'Identischer Dateiinhalt gefunden: {path}'],
  [
    'Subtune {index} is not contained in the selected file. No association is changed.',
    'Subtune {index} fehlt in der ausgewählten Datei. Die Zuordnung bleibt unverändert.',
  ],
  ['File entry', 'Dateieintrag'],
  ['whole file', 'ganze Datei'],
  [
    'This ID already belongs to another note. That note will be kept.',
    'Diese ID gehört bereits zu einer anderen Notiz. Die vorhandene Notiz bleibt erhalten.',
  ],
  ['{name} · Entries: {count}', '{name} · Einträge: {count}'],
  ['{path} · {seconds} s heard', '{path} · {seconds} s gehört'],
  ['Could not start playback.', 'Die Wiedergabe konnte nicht gestartet werden.'],
  [
    'Could not import the dropped files.',
    'Die abgelegten Dateien konnten nicht importiert werden.',
  ],
  ['Load failed: {reason}', 'Laden fehlgeschlagen: {reason}'],
  ['Could not read the SID file.', 'Die SID-Datei konnte nicht gelesen werden.'],
  ['The collection operation failed.', 'Die Aktion für die Sammlung ist fehlgeschlagen.'],
  ['The collection check failed.', 'Die Sammlungsprüfung ist fehlgeschlagen.'],
  ['Playback could not resume.', 'Die Wiedergabe konnte nicht fortgesetzt werden.'],
  [
    'Personal data could not be accessed.',
    'Auf die persönlichen Daten konnte nicht zugegriffen werden.',
  ],
  ['The SID header is incomplete.', 'Der SID-Header ist unvollständig.'],
  ['The file has no PSID or RSID signature.', 'Die Datei hat keine PSID- oder RSID-Signatur.'],
  [
    'Supported versions are PSID v1–v5 and RSID v2–v5.',
    'Unterstützt werden PSID v1–v5 und RSID v2–v5.',
  ],
  ['The SID data offset is invalid.', 'Der Startversatz der SID-Daten ist ungültig.'],
  [
    'MUS data requires an external player and is unsupported.',
    'MUS-Daten benötigen einen externen Player und werden nicht unterstützt.',
  ],
  [
    'The RSID header has invalid load, play or timer fields.',
    'Der RSID-Header enthält ungültige Lade-, Wiedergabe- oder Timer-Felder.',
  ],
  [
    'RSID with a BASIC start requires a C64 BASIC ROM and is unsupported.',
    'RSID mit BASIC-Start benötigt ein C64-BASIC-ROM und wird nicht unterstützt.',
  ],
  ['SID v5 requires 1 to 256 subtunes.', 'SID v5 setzt 1 bis 256 Subtunes voraus.'],
  ['The SID address configuration is invalid.', 'Die SID-Adresskonfiguration ist ungültig.'],
  [
    'This file requires {count} SID chips; the player supports at most 3.',
    'Diese Datei benötigt {count} SID-Chips. Der Player unterstützt maximal 3.',
  ],
  [
    'SID addresses overlap the FM OPL range.',
    'Die SID-Adressen überschneiden sich mit dem FM-OPL-Bereich.',
  ],
  ['FM OPL chips are unsupported.', 'FM-OPL-Chips werden nicht unterstützt.'],
  [
    'Embedded SID lengths are incomplete or invalid.',
    'Die eingebetteten SID-Längen sind unvollständig oder ungültig.',
  ],
  ['The SID file contains no C64 program.', 'Die SID-Datei enthält kein C64-Programm.'],
  [
    'The RSID header has invalid load or initialization fields.',
    'Der RSID-Header enthält ungültige Lade- oder Initialisierungsfelder.',
  ],
  [
    'The SID initialization address is outside the loaded C64 program.',
    'Die SID-Initialisierungsadresse liegt außerhalb des geladenen C64-Programms.',
  ],
  ['Invalid SID file (bad header)', 'Ungültige SID-Datei (fehlerhafter Header)'],
  ['Fetch failed: {status}', 'Abruf fehlgeschlagen: HTTP {status}'],
  ['Unsupported listening data.', 'Die Hördaten werden nicht unterstützt.'],
  ['Invalid catalog identity.', 'Der Katalog enthält eine ungültige Dateiidentität.'],
  [
    'Invalid or unsupported personal data. The original data is preserved.',
    'Die persönlichen Daten sind ungültig oder werden nicht unterstützt. Die Originaldaten bleiben erhalten.',
  ],
  [
    'This browser cannot safely lock personal data. Use a browser with Web Locks support.',
    'Dieser Browser kann den gleichzeitigen Zugriff auf persönliche Daten nicht sicher steuern. Verwende einen Browser mit Web-Locks-Unterstützung.',
  ],
  [
    'An unfinished import conflicts with saved data. All original data and the recovery journal are preserved.',
    'Ein nicht abgeschlossener Import steht im Konflikt mit gespeicherten Daten. Alle Originaldaten und das Wiederherstellungsprotokoll bleiben erhalten.',
  ],
  [
    'Personal data changed in another page, including an older player. Reload this page; the other data is preserved.',
    'Persönliche Daten wurden auf einer anderen Seite geändert, möglicherweise in einer älteren Playerversion. Lade diese Seite neu. Die anderen Daten bleiben erhalten.',
  ],
  [
    'Personal data is limited to 32 MiB per document.',
    'Persönliche Daten sind auf 32 MiB pro Dokument begrenzt.',
  ],
  [
    'Import recovery is required. The saved originals and recovery journal are preserved. Reload before editing.',
    'Der Import muss wiederhergestellt werden. Die gespeicherten Originale und das Wiederherstellungsprotokoll bleiben erhalten. Lade die Seite vor dem Bearbeiten neu.',
  ],
  [
    'Incomplete personal data. Existing data is preserved.',
    'Die persönlichen Daten sind unvollständig. Vorhandene Daten bleiben erhalten.',
  ],
  ['Empty SID file', 'Die SID-Datei ist leer.'],
  ['Loop worker source unavailable', 'Der Code zur Schleifenberechnung ist nicht verfügbar.'],
  [
    'Invalid collection key or text.',
    'Die Sammlung enthält eine ungültige Kennung oder einen ungültigen Text.',
  ],
  ['Personal data is too large.', 'Die persönlichen Daten sind zu groß.'],
  ['Legacy personal data is too large.', 'Die älteren persönlichen Daten sind zu groß.'],
  [
    'Browser storage could not migrate personal data. All original data is preserved.',
    'Der Browserspeicher konnte die persönlichen Daten nicht migrieren. Alle Originaldaten bleiben erhalten.',
  ],
  [
    'Personal data cannot be loaded. The originals are preserved.',
    'Die persönlichen Daten können nicht geladen werden. Die Originale bleiben erhalten.',
  ],
  [
    'Changes could not be saved. They remain available in this session.',
    'Die Änderungen konnten nicht gespeichert werden. Sie bleiben in dieser Sitzung verfügbar.',
  ],
  [
    'Personal data changed during the preview. Refresh the preview.',
    'Die persönlichen Daten haben sich seit der Vorschau geändert. Aktualisiere die Vorschau.',
  ],
  [
    'This listening data version is not supported. The original data is preserved.',
    'Diese Version der Hördaten wird nicht unterstützt. Die Originaldaten bleiben erhalten.',
  ],
  [
    'Invalid listening data. The original data is preserved.',
    'Die Hördaten sind ungültig. Die Originaldaten bleiben erhalten.',
  ],
  [
    'Invalid listening queue. The original data is preserved.',
    'Die Warteschlange ist ungültig. Die Originaldaten bleiben erhalten.',
  ],
  [
    'Invalid listening session. The original data is preserved.',
    'Die Hörsitzung ist ungültig. Die Originaldaten bleiben erhalten.',
  ],
  [
    'Storage is unavailable. Changes are temporary.',
    'Der Speicher ist nicht verfügbar. Änderungen gelten nur für diese Sitzung.',
  ],
  [
    'Saved listening data cannot be read. The original data is preserved.',
    'Gespeicherte Hördaten sind nicht lesbar. Die Originaldaten bleiben erhalten.',
  ],
  [
    'Listening data changed in another page. Reload this page before making changes.',
    'Hördaten wurden auf einer anderen Seite geändert. Lade diese Seite neu, bevor du Änderungen vornimmst.',
  ],
  [
    'Unsupported collection format. The original file is kept.',
    'Das Sammlungsformat wird nicht unterstützt. Die Originaldatei bleibt erhalten.',
  ],
  [
    'Invalid collection data. The original file is kept.',
    'Die Sammlungsdaten sind ungültig. Die Originaldatei bleibt erhalten.',
  ],
  [
    'Invalid collection history. The original file is kept.',
    'Der Hörverlauf in der Sammlung ist ungültig. Die Originaldatei bleibt erhalten.',
  ],
  ['Collection files are limited to 32 MiB.', 'Sammlungsdateien sind auf 32 MiB begrenzt.'],
  [
    'The collection file must contain valid UTF-8 JSON. The original file is unchanged.',
    'Die Sammlungsdatei muss gültiges UTF-8-JSON enthalten. Die Originaldatei bleibt unverändert.',
  ],
  [
    'Ambiguous or invalid music catalog. Select a unique folder.',
    'Der Musikkatalog ist mehrdeutig oder ungültig. Wähle einen eindeutigen Ordner aus.',
  ],
  [
    'The selected music changed. Refresh the preview before importing.',
    'Die ausgewählten Musikdateien haben sich geändert. Aktualisiere die Vorschau vor dem Import.',
  ],
  [
    'Personal data changed. Refresh the preview and check the conflicts again.',
    'Die persönlichen Daten haben sich geändert. Aktualisiere die Vorschau und prüfe die Konflikte erneut.',
  ],
  [
    'The selected music changed. Run the collection check again.',
    'Die ausgewählten Musikdateien haben sich geändert. Prüfe die Sammlung erneut.',
  ],
  [
    'No unchanged personal references remain. Run the collection check again.',
    'Es sind keine unveränderten persönlichen Verweise mehr vorhanden. Prüfe die Sammlung erneut.',
  ],
  [
    'The association is no longer unique. Run the collection check again.',
    'Die Zuordnung ist nicht mehr eindeutig. Prüfe die Sammlung erneut.',
  ],
  [
    'Personal references changed. Run the collection check again.',
    'Persönliche Verweise haben sich geändert. Prüfe die Sammlung erneut.',
  ],
]);

function t(source, values) {
  const message = (webLocale === 'de' && german.get(source)) || source;
  return values === undefined
    ? message
    : message.replace(/\{(\w+)\}/g, (match, key) =>
        Object.prototype.hasOwnProperty.call(values, key) ? String(values[key]) : match
      );
}

// Die native App und der Webplayer speichern verschiedene Standardnamen.
// Nur integrierte Listen übersetzen, auch bei gleichnamigen eigenen Listen.
function isFavoriteListName(list) {
  return (
    list.kind === 'subtuneFavorites' &&
    ['Favorite subtunes', 'Lieblings-Subtunes'].includes(list.name)
  );
}

function listDisplayName(list) {
  return isFavoriteListName(list) ? t('Favorite subtunes') : list.name;
}

function applyWebLocalization(document) {
  document.documentElement.lang = webLocale;
  if (webLocale === 'en') return;
  // Nur direkte Textknoten übersetzen. Labels behalten Eingaben, Optionen und IDs.
  for (const element of document.querySelectorAll('[data-l10n]')) {
    for (const node of element.childNodes) {
      if (node.nodeType !== 3 || !node.data.trim()) continue;
      node.data = node.data.replace(node.data.trim(), (source) => t(source));
    }
  }
  for (const element of document.querySelectorAll('[data-l10n-attrs]')) {
    for (const attribute of element.dataset.l10nAttrs.split(' ')) {
      element.setAttribute(attribute, t(element.getAttribute(attribute)));
    }
  }
}

const decimalFormats = [0, 1, 2].map(
  (digits) =>
    new Intl.NumberFormat(webLocale, {
      minimumFractionDigits: digits,
      maximumFractionDigits: digits,
      useGrouping: false,
    })
);
function webDecimal(number, digits) {
  return decimalFormats[digits].format(number);
}

function webProblem(error, fallback) {
  const message = typeof error === 'string' ? error : error?.message;
  if (german.has(message)) return t(message);
  // Parser und Audio-Wrapper behalten ihre Diagnosemeldungen für externe Aufrufer.
  const chips = /^This file requires (\d+) SID chips; the player supports at most 3\.$/.exec(
    message
  );
  if (chips)
    return t('This file requires {count} SID chips; the player supports at most 3.', {
      count: chips[1],
    });
  const fetchStatus = /^Fetch failed: (\d{3})(?: |$)/.exec(message);
  if (fetchStatus) return t('Fetch failed: {status}', { status: fetchStatus[1] });
  return t(fallback);
}

function webStorageProblem(error) {
  return error ? webProblem(error, 'Personal data could not be accessed.') : '';
}

Object.assign(exports, {
  applyWebLocalization,
  isFavoriteListName,
  listDisplayName,
  t,
  webDecimal,
  webLocale,
  webProblem,
  webStorageProblem,
});
