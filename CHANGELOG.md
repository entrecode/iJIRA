# Changelog

Alle nennenswerten Änderungen an iJIRA. Das Format ist angelehnt an
[Keep a Changelog](https://keepachangelog.com/de/1.1.0/), die Versionierung
folgt [SemVer](https://semver.org/lang/de/) (Git-Tags ohne v-Präfix).

Neue Änderungen kommen unter **Unreleased**; beim Release verschiebt
`scripts/release.sh` sie automatisch in einen Versionsabschnitt.

## [Unreleased]

## [1.6.2] – 2026-12-23

### Geändert

- **Update-Hinweise:** Der Update-Dialog zeigt alle Neuerungen seit der
  installierten Version, nicht nur die der neuesten. Beim Update auf diese
  Version stehen einmalig noch alle Versionen seit 1.1.1 untereinander.

### Behoben

- **Listen mit Links:** Enthielt ein Listenpunkt oder eine Aufgabe einen Link,
  stand der Aufzählungspunkt, die Ziffer oder die Checkbox eine Zeile über dem
  Text. Jetzt stehen beide wieder auf einer Höhe.
- **Kommentare im Newsfeed:** Im Glocken-Popover klebten Überschriften am
  folgenden Text, Listen hatten weder Punkte noch Ziffern, und Trennlinien,
  Panels, Datum, Status und Anhänge fehlten. Kommentare sehen dort jetzt aus wie
  in der Issue-Ansicht, nur kompakter. Auch in Vorschau und Mitteilungen steht
  nach Überschriften ein Umbruch.

## [1.6.1] – 2026-12-07

### Behoben

- **Abgeschnittene Kommentare:** Je nach Fensterbreite kürzte die
  Issue-Ansicht mehrzeilige Absätze und Listenpunkte in Kommentaren auf eine
  Zeile mit „…“, darunter blieb eine Lücke. Text bricht jetzt bei jeder Breite
  vollständig um, auch in Beschreibung und Testplan.

## [1.6.0] – 2026-12-04

### Neu

- **Sechs Sprachen:** iJIRA gibt es jetzt auf Deutsch, Englisch, Spanisch,
  Französisch, Japanisch und Portugiesisch (Brasilien). Die App folgt der
  Sprache des Systems; passt keine davon, startet sie auf Englisch.
- **Einrichtung im Hauptfenster:** Beim ersten Start, nach „Trennen“ und wenn
  Jira die Anmeldung ablehnt, zeigt das Hauptfenster das Verbindungsformular
  mit kurzer Anleitung zum API-Token.
- **Hilfe-Menü:** „Problem melden …“ und „Funktion vorschlagen …“ öffnen ein
  GitHub-Issue mit passender Vorlage; App- und macOS-Version sind schon
  eingetragen. Dazu Links auf Versionshinweise und Projektseite.
- **„Fertig ab“ in Review & Plan:** Pro Board lässt sich wählen, ab welcher
  Spalte Issues als fertig zählen. Ohne Auswahl entscheidet Jiras
  Status-Kategorie „Erledigt“.
- **Jira Service Management:** In Service-Projekten wählt man unter dem
  Kommentarfeld „Intern“ oder „An Kunden“. Standard ist die interne Notiz –
  bisher ging jede Antwort aus der App öffentlich an den Kunden. Interne und
  auf eine Rolle oder Gruppe beschränkte Kommentare sind gekennzeichnet.
- **Pflichtfelder beim Anlegen:** Verlangt Jira für einen Issue-Typ Felder,
  die der Dialog nicht kennt, sagt er das und öffnet auf Wunsch Jiras eigene
  Maske, vorbelegt mit Titel und Beschreibung.

### Geändert

- **Was in Review & Plan als fertig zählt:** Bisher waren es fest die beiden
  letzten Board-Spalten, jetzt standardmäßig nur Spalten mit Status der
  Kategorie „Erledigt“. Wer z. B. eine Test- oder Review-Spalte mitzählen will,
  stellt das einmal über „Fertig ab“ ein.
- **Zeitzone und Datumsformat:** Uhrzeiten, Kalendertage (auch Harvest) und
  Sprintzeiträume richten sich nach Zeitzone und Region des Macs statt fest
  nach Deutschland.
- **Site-URL:** Es genügt der Name vor `.atlassian.net`; ein eingefügter
  Board- oder Issue-Link wird auf die Adresse der Site gekürzt.
- **Abgelehnte Anmeldung:** Die Meldung weist darauf hin, dass API-Tokens nach
  spätestens einem Jahr ablaufen und gesperrt sein können.
- **Ticket-Karten:** Beim Senden wird aus einem nackten `ABC-123` nur noch dann
  eine Ticket-Karte, wenn es das Projekt gibt; „UTF-8“ oder „SHA-256“ bleiben
  Text.
- **Fehlende Berechtigung:** Ein Issue, das es nicht gibt oder das man nicht
  sehen darf, meldet das jetzt so, statt nach der Site-URL zu fragen.
- **Personensuche:** Findet die Suche beim Zuweisen oder Erwähnen kaum
  jemanden, fragt sie Jira – für Firmen mit mehr Personen, als die App
  vorlädt.
- **Icons für Typ und Priorität** erkennen die Standard-Typen und
  -Prioritäten auch, wenn Jira ihre Namen in eine andere Sprache übersetzt.

### Behoben

- **Boards ohne Sprints:** Team-managed Boards ohne aktivierte Sprints laden
  wie Kanban-Boards, statt bei „Lade Board …“ hängen zu bleiben. Scheitert ein
  Board, zeigt es den Fehler mit „Erneut versuchen“.
- **Panels:** Info-, Warn-, Fehler- und Erfolgs-Panels haben jetzt ihre
  eigene Farbe (bisher waren alle blau) und behalten beim Bearbeiten der
  Beschreibung ihren Typ.
- **„Stand in 0 s“:** Frisch geladene Daten zeigen „gerade eben“.
- **Ticket-Links in der Vorschau:** Im Newsfeed und in Mitteilungen fehlte an
  der Stelle eines Smart Links der Text („erledigt in .“). Jetzt steht dort der
  Key bzw. die Adresse.
- **Harvest-Popover:** Unter den Zeit-Knöpfen standen Projekt und Aufgabe als
  Nummern („Projekt 501 · Task 601“), solange die Einstellungen seit dem Start
  nicht offen waren. Jetzt stehen dort die Namen.
- **Projektliste:** Der Neues-Issue-Dialog lädt alle Projekte, nicht nur die
  ersten 200.
- **Beschreibung bearbeiten verliert nichts mehr:** Bilder, Anhänge, Panels,
  Ausklappbereiche, Tabellen, Datum, Status, farbiger Text, Smart-Links und
  Makros stehen im Editor als graue Pille an ihrer Stelle und kommen beim
  Sichern unverändert zurück, statt ans Ende zu rücken oder wegzufallen.
  Pillen lassen sich verschieben und löschen. Außerdem bleiben leere Absätze,
  Leerzeilen, geschützte Leerzeichen, Spaltenbreiten, die Umbruch-Option von
  Code-Blöcken sowie Keys und URLs, die in Jira reiner Text sind, erhalten.
  Gilt auch für das Testplan-Feld.
- **Datum in der Issue-Ansicht:** Datumsangaben in Beschreibung und
  Kommentaren werden angezeigt (fehlten bisher).
- **Statuswechsel nach „Erledigt“:** Hat der Übergang in Jira eine Maske mit
  Resolution, setzt die App sie wie Jiras Dialog vor. Bisher landeten solche
  Issues ohne Resolution in „Done“ und galten in Filtern weiter als offen.
  Verlangt die Maske weitere Angaben, sagt die Meldung, dass das nur in Jira
  geht.
- **Neues Issue mit Team:** Das vorbelegte Team geht nur noch mit, wenn der
  Issue-Typ ein Team-Feld hat – sonst lehnte Jira das ganze Issue ab.
- **Boards mit mehr als 100 eigenen Issues** werden weitergeblättert statt
  abgeschnitten.

## [1.5.0] – 2026-12-04

### Neu

- **Newsfeed im Hauptfenster:** Eine Glocke oben rechts im Hauptfenster öffnet
  den Newsfeed, der bisher nur über das Menüleisten-Symbol erreichbar war; ein
  Badge zeigt die ungelesenen Einträge. Unter Einstellungen → Allgemein lässt
  sich wählen: Menüleisten-Symbol, Glocke im Hauptfenster oder beides. Ohne
  Menüleisten-Symbol öffnet ein Klick auf eine Mitteilung den Newsfeed im
  Hauptfenster.
- **Anhänge herunterladen:** Rechtsklick auf einen Anhang bietet
  „Herunterladen“; die Datei landet im Downloads-Ordner und wird im Finder
  gezeigt.

### Geändert

- **Mentions und Anhänge im Editor:** Beim Schreiben erscheinen @-Erwähnungen
  und hineingezogene Dateien wie im fertigen Kommentar, als `@Name` bzw. mit
  Büroklammer und Dateiname statt als Markdown-Syntax. Sie verhalten sich wie
  ein Zeichen: Der Cursor springt über sie hinweg, ⌫ entfernt sie ganz.
- **Mitwachsendes Eingabefeld:** Das Kommentarfeld (Issue-Ansicht und
  Newsfeed) sowie die Beschreibungs-Editoren wachsen mit dem Text mit; erst
  ab einer Höchsthöhe scrollen sie.
- **Links mit Zeigehand:** Über Links in Beschreibungen, Kommentaren und dem
  Newsfeed wird der Mauszeiger zur Hand. Links im Fließtext reagieren jetzt
  auch, wenn sich die Maus beim Klicken leicht bewegt.

### Behoben

- **Dateianhänge in Kommentaren öffnen:** In Jira hochgeladene Dateien wie PDF
  oder HTML, die im Kommentar ohne Dateinamen stehen, erschienen nur als nicht
  klickbarer „Anhang“-Platzhalter. Sie werden jetzt dem richtigen Anhang
  zugeordnet und lassen sich öffnen. Kennt macOS keine App für den Dateityp,
  zeigt der Finder die Datei.

## [1.4.0] – 2026-11-04

### Neu

- **Zurück-Button:** Ganz links in der Kopfzeile des Hauptfensters geht es zur
  vorherigen Ansicht zurück, auch über mehrere Schritte, z. B. vom verlinkten
  Issue zurück zum vorherigen Issue und weiter zu Review & Plan. Gedrückt
  halten zeigt den Verlauf zum direkten Springen. Dazu ⌘[ / ⌘] (Menü
  „Ansicht“) und die Seitentasten der Maus.
- **Board und Review & Plan merken sich die Scrollposition:** Beim
  Zurückkehren, egal ob per Zurück, Umschalter oder ⌘1–3, steht alles wie
  verlassen. In Review & Plan bleiben auch auf- und zugeklappte Themen erhalten.
- **⌘-Klick öffnet ein neues Fenster:** Auf Issue-Links, Karten und Zeilen
  öffnet ⌘-Klick (wie bisher ⌥-Klick) das Issue als Einzelfenster. ⌘-Klick auf
  Zurück öffnet das vorherige Issue im neuen Fenster.
- **Testplan in der Issue-Ansicht:** Ist das Testplan-Feld gefüllt, erscheint
  es als eigene Karte unter der Beschreibung und lässt sich wie die
  Beschreibung bearbeiten. Ist es leer, lässt es sich über „+ Testplan“ anlegen.
- **Kommentar-Entwürfe bleiben erhalten:** Ein angefangener Kommentar ist nach
  dem Verlassen des Issues weiterhin da, solange die App läuft, auch zwischen
  Menüleiste und Hauptfenster.

### Geändert

- **Aufgeräumte Kopfzeile:** Die leere Fläche links in der Kopfzeile von
  Hauptfenster und Issue-Fenstern ist weg; Zurück-Button bzw. Issue-Key stehen
  jetzt ganz links.

## [1.3.0] – 2026-10-13

### Neu

- **Archivierte Issues erkennbar:** Ein Banner über dem Titel zeigt an, wenn
  ein Issue archiviert ist (wann und von wem). Solange es archiviert ist, sind
  alle Eingabefelder gesperrt. Mit „Aus dem Archiv holen“ lässt es sich direkt
  wiederherstellen.

### Behoben

- **Falscher Anmeldefehler:** Fehlte nur die Berechtigung für eine Aktion
  (HTTP 403, z. B. bei archivierten Issues), meldete die App „Anmeldung
  fehlgeschlagen – E-Mail oder API-Token prüfen“. Jetzt erscheint Jiras
  eigentliche Fehlermeldung.

- **Update-Dialog auf Deutsch:** Der Update-Dialog (Sparkle) erschien auf
  Englisch, weil die App macOS gegenüber nur Englisch als Sprache angab.
  iJIRA ist jetzt als deutschsprachig ausgewiesen; damit erscheinen auch
  System-Texte wie Standard-Menüeinträge auf Deutsch. Wirkt ab dem Update
  *nach* dieser Version — den Dialog zeigt immer die gerade installierte App.

## [1.2.0] – 2026-10-07

### Hinzugefügt

- **Tabellen:** Tabellen in Beschreibungen und Kommentaren werden jetzt als
  echte Tabelle dargestellt statt als Hinweis „bitte im Web ansehen" — mit
  Kopfzeile, Zeilenumbruch in langen Zellen, verbundenen Zellen und
  Zellfarben. In der Menüleiste erscheinen sie kompakt Zeile für Zeile.
- **Markdown-Tabellen schreiben:** Eine Markdown-Tabelle (`| a | b |` mit
  `|---|---|`-Trennzeile) in Kommentar, Beschreibung oder neuem Issue wird zur
  echten Jira-Tabelle — im Web wie in iJIRA. Beim Bearbeiten der Beschreibung
  erscheinen vorhandene Tabellen als Markdown-Tabelle an ihrer Stelle (statt
  ans Ende zu rücken); nur Tabellen mit verbundenen oder eingefärbten Zellen
  bleiben unverändert erhalten. Im Editor sind Tabellenzeilen monospaced.
- **Mehr Markdown:** Eingefügtes Markdown kommt jetzt so in Jira an, wie es
  gemeint ist: verschachtelte Listen per Einrückung, Aufgabenlisten
  (`- [ ]` / `- [x]`), Listen ab beliebiger Nummer, `~~durchgestrichen~~`,
  `_kursiv_`/`__fett__`/`***beides***`, verschachtelte Formatierung
  (**fett mit `code`**), Escapes (`\*`), `~~~`-Code-Blöcke, `***`/`___` als
  Trennlinie, `<br>` und `<https://…>`. `snake_case` und `5 * 3` bleiben Text.
  Aufgabenlisten werden auch in iJIRA dargestellt.

### Behoben

- **Beschreibung bearbeiten:** Text, der wie Formatierung aussieht (`*`,
  `_` am Wortrand, „1." oder „-" am Zeilenanfang), wird beim Öffnen des
  Editors escaped und beim Speichern nicht mehr ungewollt zu Liste oder
  Kursivschrift. Zeilenumbrüche in Listenpunkten und verschachtelte Listen
  überstehen das Speichern.

## [1.1.1] – 2026-08-14

### Behoben

- **Components im „Neues Issue"-Dialog abwählbar:** Im Components-Dropdown des
  Anlegen-Dialogs ließen sich einmal gewählte Komponenten nicht wieder
  abwählen — nur neue hinzufügen. Die Einträge sind jetzt native abhakbare
  Menüpunkte, An- und Abwählen funktioniert in beide Richtungen.

## [1.1.0] – 2026-08-07

### Hinzugefügt

- **Automatische Updates:** iJIRA sucht im Hintergrund nach neuen Versionen und
  bietet sie zur Installation an — kein manuelles Herunterladen mehr. Manuell
  anstoßen über **iJIRA → Nach Updates suchen …**, abschalten unter
  **Einstellungen → Allgemein**. Umgesetzt mit Sparkle; die Update-Infos liegen
  als signierte Datei im Repo, es gibt keinen eigenen Updateserver. Jedes
  Update wird vor der Installation gegen den in der App hinterlegten
  Schlüssel geprüft.

- **Genaue Zeit per Mouse-over:** Alle relativen Zeitangaben („vor 3 Std.") —
  an Kommentaren, Board-Karten, in der Timeline und bei „zuletzt
  aktualisiert" — zeigen beim Überfahren das genaue Datum samt Uhrzeit.
- **Link zu einzelnen Kommentaren:** Beim Überfahren eines Kommentars in der
  Detail-Ansicht erscheint ein Link-Knopf, der den Jira-Deeplink auf genau
  diesen Kommentar kopiert (Jira springt beim Öffnen direkt dorthin). In der
  Timeline im Popover liegt derselbe Link jetzt neben „Im Web öffnen".

### Verbessert

- **iJIRA ist eine normale App:** Bisher lief sie als reiner
  Menüleisten-Agent, der sich nur zeitweise ein Dock-Icon zulegte. Jetzt ist
  sie durchgängig eine gewöhnliche App mit Dock-Icon und Menüleiste — das
  Menüleisten-Symbol samt Timeline bleibt daneben erhalten. Wie gehabt läuft
  sie nach dem Schließen des letzten Fensters weiter und synchronisiert
  weiter.
- **Installation als Disk-Image:** Releases erscheinen jetzt als `.dmg` mit
  `Programme`-Alias zum Hineinziehen statt als Zip-Archiv. Damit landet die App
  verlässlich in `/Applications` — aus einem Zip heraus wurde sie oft direkt im
  Download-Ordner gestartet, was Login-Item und Update-Installation stört.

### Behoben

- **Sporadischer Absturz beim Öffnen der Auswahl-Popover:** Ein Klick auf
  Assignee, Parent, Labels oder Fix-Versions konnte die App beenden. Das
  Suchfeld wurde fokussiert, während macOS das Popover-Fenster noch
  einblendete — die dabei eingehängte Eingabe-Systemview (out-of-process)
  brachte AppKit zum Absturz, gehäuft auf der macOS-27-Beta. Der Fokus wird
  jetzt erst gesetzt, wenn das Popover fertig präsentiert ist
  (`NSPopover.didShowNotification` statt Run-Loop-Raten).

## [1.0.6] – 2026-08-04

### Hinzugefügt

- **Untergeordnete Vorgänge in der Detail-Ansicht:** Über den verlinkten
  Vorgängen steht jetzt, was unter dem Issue hängt — bei einem Epic die
  enthaltenen Vorgänge, bei einer Story die Sub-Tasks. Je Zeile Typ-Symbol,
  Key, Titel und Status; Klick öffnet das Issue. Die Karte erscheint nur, wenn
  es Kinder gibt.
- **Link zum Issue kopieren:** Neuer Link-Knopf im Kopfbereich der
  Detail-Ansicht (Einzelfenster wie Hauptfenster-Tab) legt die Browse-URL in
  die Zwischenablage — kurzes Häkchen als Bestätigung. Dazu **⌘⇧C** und der
  Eintrag „Link zum Issue kopieren" im Bearbeiten-Menü, die aufs vorderste
  Issue wirken. Rechtsklick auf Key-Chip oder Link-Knopf bietet beides an
  (Key bzw. Link), damit man nicht den richtigen Knopf treffen muss.

### Behoben

- **Lange Beschreibungen und Kommentare wurden abgeschnitten:** Enthielt ein
  Text ein Zitat, kürzte iJIRA alle anderen Absätze auf eine Zeile mit „…" —
  am deutlichsten bei Listen. Ursache war der Zitat-Balken: als Shape ohne
  Höhenbegrenzung beanspruchte er beliebig viel Platz, sodass der übrige Text
  gequetscht wurde. Er liegt jetzt als Overlay hinter dem Zitat und nimmt nur
  dessen Höhe ein — nebenbei verschwindet damit auch die große Leerfläche, die
  unter Zitaten stand.

## [1.0.5] – 2026-07-28

### Verbessert

- **Mehr Glas:** Der Fenster-Hintergrund nutzt jetzt das dünnste
  System-Material statt `.sidebar` — der Desktop scheint deutlich stärker
  durch, bleibt dabei aber unscharf. Die Panels darauf (Themen- und
  Sektions-Karten, Board-Spalten, Issue-Karten) sind 10 % durchscheinender;
  bewusst viel weniger als der Hintergrund, weil darüber Text lesbar bleiben
  muss.

### Behoben

- **Links in Beschreibungen und Kommentaren:** Smart Links zeigten einen
  kryptischen Text (`F7AA484D-744` statt `admin.appsite.de`) — die
  Key-Erkennung hatte eine UUID in der URL als Jira-Key gelesen. Und sie waren
  kaum anklickbar: Links liegen jetzt als Chip mit großzügiger Trefferfläche
  vor, statt als Link innerhalb eines Textabsatzes.
- **Verknüpfungen wurden in der falschen Richtung angelegt:** „ONE-1 blocks …"
  ergab eine Verknüpfung „ONE-1 is blocked by …". Alle Beziehungen waren beim
  Hinzufügen vertauscht; die Anzeige bestehender Verknüpfungen war korrekt.
- Der Frost-Effekt verschwand, sobald das Fenster den Fokus verlor (etwa weil
  das Einstellungs-Fenster davor lag): Das Material wechselte dann auf sein
  flaches, deckendes „inactive"-Aussehen.

## [1.0.4] – 2026-07-28

### Neu

- **Dritter Bereich „Review & Plan"** (⌘3) für Sprint Review und Planning, in
  drei Blöcken untereinander:
  - **Aktueller Sprint** — meine Issues des laufenden Sprints, gruppiert nach
    Thema (Epic), Themen absteigend nach der *in diesem Sprint* geloggten Zeit.
    Pro Thema getrennt in „fertig" (die beiden hintersten Board-Spalten) und
    „nicht fertig", mit Fertigstand-Balken. Zeiten kommen aus **Harvest**, wenn
    Harvest konfiguriert ist (Zuordnung wie beim Zeit-Button: `external_reference`
    oder Jira-Key in der Notiz), sonst aus den Jira-Worklogs — immer begrenzt auf
    den Sprintzeitraum (ganze Tage, Europe/Berlin). Die verwendete Quelle steht
    in der Ansicht.
  - **Nächster Sprint** — was im nächsten geplanten Sprint liegt, ebenfalls nach
    Themen, ohne fertig/nicht-fertig.
  - **Nicht eingeplant** — meine offenen Issues, die in keinem laufenden *oder*
    geplanten Sprint sind.
  Sub-Tasks bekommen keine eigene Zeile, sondern rollen mit ihrer Zeit in ihr
  Parent-Issue und lassen sich dort aufklappen. Themen sind einklappbar. Die
  Ansicht lädt beim Öffnen bzw. per ⌘R und wird als Snapshot zwischengespeichert.

## [1.0.3] – 2026-07-24

### Neu

- Bild-/Datei-Upload per Drag & Drop in die Kommentar-Editoren (Issue-Detail
  und Konversations-Antwort) — Dateien werden als Anhang hochgeladen und beim
  Senden als eingebettete Bilder/Videos in den Kommentar übernommen.
- Menüleisten-Icon im Stil des App-Icons (drei gestaffelte Winkel) statt des
  generischen Glockensymbols; systemkonform in schwarz/weiß getintet.
- Version und Build-Nummer sind in der App sichtbar (Einstellungen-Fenster
  und „Über iJIRA“).

### Behoben

- Crash beim Öffnen der Auswahl-Popover (Parent, Assignee, Labels,
  Fix Versions): Das Suchfeld wird jetzt erst nach dem Einblenden des
  Popovers fokussiert.
- Crash beim Loggen von Harvest-Zeiten.

### Intern

- Releaseprozess: `scripts/release.sh` bumpt Version, pflegt das Changelog
  und taggt; `scripts/notarize.sh` leitet Version/Build aus Git ab —
  App-Version und Git-Tags können nicht mehr auseinanderlaufen.

## [1.0.2] – 2026-07-22

### Neu

- Hauptfenster mit Board- und Backlog-Ansicht inklusive Statuswechsel per
  Drag & Drop, Sprint-Ansicht und Volltextsuche.
- Eigenständiges Issue-Detail-Fenster: Titel, Beschreibung, Status, Assignee,
  Parent, Labels, Fix Version, Team, Components, Issue-Type und Sprint
  direkt editierbar; Verknüpfungen und Mentions.
- „Neues Issue“-Dialog mit Team- und Components-Auswahl.
- Harvest-Zeiterfassung mit Rücksync.
- Anhänge per Drag & Drop ins Issue-Detail hochladen.
- App-Icon (drei Neon-Pfeilspitzen) und transparenterer Look.

### Verbessert

- Detail-Dropdowns vereinheitlicht (Button + Popover, Pfeil konsistent am
  Zeilenende).
- Fix-Version-Auswahl als Tippsuche mit Versions-Sortierung statt eines
  überlangen Dropdowns.
- Menüleisten-Popover verliert keine Kommentar-Entwürfe mehr; Leertaste beim
  Tippen wird zuverlässig zugestellt.

### Intern

- Developer-ID-Signing für alle Builds (stabile Identität, notariell
  identisch mit dem Release).

## [1.0.1] – 2026-07-17

### Neu

- Eigene Kommentare erscheinen in der Timeline.
- Mentions in Kommentaren; „Bei Anmeldung starten“ (Login-Item);
  Benachrichtigungs-Historie.

### Verbessert

- Konversation: Header bleibt sichtbar (sticky), Verlauf startet unten beim
  neuesten Eintrag.
- Robustere JIRA-Anbindung: Paginierung und Retry-After-Behandlung.

### Behoben

- SwiftData-Store liegt auf einem app-eigenen Pfad (behebt Datenverlust bei
  Updates).

## [1.0.0] – 2026-06-24

Erstes Release: Menüleisten-App mit JIRA-Notifications als Messenger-artige
Timeline, Antworten mit Markdown-Support (`code`, Code-Blöcke, **fett**,
*kursiv*) und echten macOS-Push-Benachrichtigungen.

[Unreleased]: https://github.com/entrecode/iJIRA/compare/1.6.2...HEAD
[1.6.2]: https://github.com/entrecode/iJIRA/compare/1.6.1...1.6.2
[1.6.1]: https://github.com/entrecode/iJIRA/compare/1.6.0...1.6.1
[1.6.0]: https://github.com/entrecode/iJIRA/compare/1.5.0...1.6.0
[1.5.0]: https://github.com/entrecode/iJIRA/compare/1.4.0...1.5.0
[1.4.0]: https://github.com/entrecode/iJIRA/compare/1.3.0...1.4.0
[1.3.0]: https://github.com/entrecode/iJIRA/compare/1.2.0...1.3.0
[1.2.0]: https://github.com/entrecode/iJIRA/compare/1.1.1...1.2.0
[1.1.1]: https://github.com/entrecode/iJIRA/compare/1.1.0...1.1.1
[1.1.0]: https://github.com/entrecode/iJIRA/compare/1.0.6...1.1.0
[1.0.6]: https://github.com/entrecode/iJIRA/compare/1.0.5...1.0.6
[1.0.5]: https://github.com/entrecode/iJIRA/compare/1.0.4...1.0.5
[1.0.4]: https://github.com/entrecode/iJIRA/compare/1.0.3...1.0.4
[1.0.3]: https://github.com/entrecode/iJIRA/compare/1.0.2...1.0.3
[1.0.2]: https://github.com/entrecode/iJIRA/compare/1.0.1...1.0.2
[1.0.1]: https://github.com/entrecode/iJIRA/compare/1.0.0...1.0.1
[1.0.0]: https://github.com/entrecode/iJIRA/releases/tag/1.0.0
