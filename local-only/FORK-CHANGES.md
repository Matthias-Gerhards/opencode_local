# Fork-Änderungen (local-only) – Protokoll für Release-Wechsel

Dieses Dokument listet **jede** Abweichung dieses Forks von Upstream (`origin/dev`) so, dass sie nach einem
Wechsel auf ein neues Upstream-Release erneut umgesetzt werden kann – per Merge/Rebase oder notfalls von Hand.

- Ziel und Regeln des Forks: [`CLAUDE.md`](../CLAUDE.md)
- Automatische Prüfung nach dem Wechsel: [`local-only/check-fork.sh`](check-fork.sh)
- Alle Code-Stellen tragen den Kommentar `local-only:` → `grep -rn "local-only:" packages local-only`

**Pflege:** Wer eine neue Fork-Änderung einbaut, ergänzt hier einen Abschnitt (gleiches Schema) und in
`check-fork.sh` eine Prüfung.

Letzte Upstream-Basis: `d4d8567da8` (2026-11-09, „fix(tui): give the shell output dialog new-design footer
actions (#62932)“). Nach jedem Release-Wechsel hier aktualisieren.

---

## Branch-Modell

| Branch | Inhalt | Regeln |
| --- | --- | --- |
| `dev` | reiner Spiegel von Upstream (`anomalyco/opencode`, Branch `dev`) | **keine eigenen Commits**. Nur per „Sync fork“ auf GitHub bzw. Pull von Upstream aktualisieren |
| `local` | Upstream + alle Fork-Änderungen; Default-Branch des Forks | Fork-Änderungen kommen nur per PR oder Merge hinein |
| Feature-Branches | einzelne Fork-Änderungen | von `local` abzweigen, PR nach `local` |

PRs immer im Fork anlegen (`Matthias-Gerhards/opencode_local`, base `local`). GitHub schlägt bei Forks
standardmäßig Upstream als Ziel vor. Ein solcher PR würde die Fork-Änderungen bei opencode einreichen.

`git diff origin/dev origin/local` zeigt jederzeit genau die Fork-Änderungen.

## Vorgehen beim Release-Wechsel

```sh
# 1. dev auf neuen Upstream-Stand bringen: GitHub → "Sync fork" auf dev, dann
git fetch origin
# 2. Upstream in einem Arbeitsbranch in local mergen, alter Stand bleibt erhalten
git switch -c update-<release> origin/local
git merge origin/dev
#   Konflikte anhand der Abschnitte unten lösen (Abschnitt "Konflikt-Hinweise")
bun install
local-only/check-fork.sh                          # Marker + Verhalten + Restliste externer Hosts
# 3. PR update-<release> → local (im Fork!), danach "Letzte Upstream-Basis" oben aktualisieren
```

**Merge statt Rebase**, weil `local` gepusht und Default-Branch ist: Ein Rebase würde einen Force-Push auf
`local` erfordern. Die Abschnitte unten beschreiben jede Änderung so, dass Konflikte trotzdem gezielt lösbar
bleiben.

Falls der Merge zu aufwendig wird, Änderungen auf frischem Upstream neu aufsetzen (Ergebnis per PR nach `local`):

```sh
git switch -c update-<release> origin/dev
git checkout origin/local -- local-only CLAUDE.md packages/tui/assets/tree-sitter \
  packages/tui/script/vendor-parsers.mjs packages/tui/script/parsers-languages.json \
  packages/tui/src/parsers-local.node.ts packages/tui/src/tree-sitter-assets.d.ts \
  packages/tui/test/util/parsers-local.test.ts packages/cli/test/updater-offline.test.ts
node packages/tui/script/vendor-parsers.mjs       # Grammatiken passend zur neuen parsers-config.ts (braucht Netz)
# danach die Code-Eingriffe aus den Abschnitten 1–4, 9 und 10 von Hand einbauen
```

Nach dem Wechsel zusätzlich die **Restliste externer Zugriffe** neu erzeugen (`check-fork.sh` gibt sie aus) und
mit der Tabelle in `CLAUDE.md` abgleichen: Upstream kann neue Internet-Zugriffe hinzufügen.

---

## 1. Modellkatalog nur aus lokalem Mirror

**Zweck:** opencode lädt den Modellkatalog nie von `https://models.opencode.ai`. Abruf/Refresh nur, wenn
`OPENCODE_MODELS_URL` (lokaler Mirror) gesetzt ist; sonst gebündelter Snapshot bzw. `OPENCODE_MODELS_PATH`.
Gilt auch für Prozesse ohne Offline-Env-Variablen (z. B. Hintergrund-Server).

**Commit:** `8eb3d92aed fix(core): never fetch models catalog without configured mirror`

**Datei:** `packages/core/src/models-dev.ts`, Funktion `layer` (Service `ModelsDev`)

```ts
// vorher
const fetch = options?.fetch ?? true
// nachher
// local-only: only fetch from an explicitly configured mirror (OPENCODE_MODELS_URL), never
// from models.opencode.ai, so a process started without the offline env vars stays offline.
const fetch = (options?.fetch ?? true) && !!options?.url
```

und am Anfang von `refresh`:

```ts
const refresh = Effect.fn("ModelsDev.refresh")(function* (force = false) {
  // local-only: without a configured mirror there is nothing to refresh from.
  if (!options?.url) return
```

**Tests:** `packages/core/test/models.test.ts`
- Konstante `const mirror = "https://models.opencode.ai"` (Mock-Host) und `url: mirror` in `buildLayer`-Default
  sowie in allen Tests mit `fetch: true`.
- Upstream-Test „uses the default models URL when the configured URL is empty“ ersetzt durch
  „never fetches or refreshes without a configured URL“ (erwartet `[]` und keine HTTP-Calls).

**Konflikt-Hinweise:** Wenn Upstream `layer`/`refresh` umbaut, Ziel neu umsetzen: *jede* Stelle, die
`defaultSource` als Abrufziel nutzt, nur ausführen, wenn `options.url` gesetzt ist. Neue Tests von Upstream mit
`fetch: true` brauchen `url: mirror`.

**Prüfen:** `cd packages/core && bun test test/models.test.ts`

---

## 2. ripgrep nie herunterladen

**Zweck:** Kein Download von GitHub-Releases. Fehlt `rg`, gibt es einen klaren Fehler. `rg` muss im `PATH` liegen
oder unter `Global.Path.bin` (`~/.cache/opencode/bin`; Windows: `install.bat` kopiert `rg.exe` nach
`%USERPROFILE%\.cache\opencode\bin\`, Abschnitt 7).

**Commit:** `cfcc008606 feat(core): disable ripgrep download …`

**Datei:** `packages/core/src/ripgrep/binary.ts`

Im `namespace RipgrepBinary` oben:

```ts
// local-only: the download path below stays for upstream merges but is never taken.
const OFFLINE = true
```

Direkt nach der Prüfung `if (yield* fs.isFile(target)...) return target` und **vor** der Platform-/Download-Logik:

```ts
// local-only: never download ripgrep from GitHub; it must be installed on PATH or placed at `target`.
if (OFFLINE)
  return yield* Effect.fail(
    new Error(`ripgrep not found: put the rg executable on PATH or at ${target} (downloads are disabled)`),
  )
```

**Tests:** `packages/core/test/ripgrep.test.ts` – Block `describe("RipgrepBinary offline", …)` am Dateiende
(+ Import `withEnv` aus `./fixture/env`).

**Konflikt-Hinweise:** Der Upstream-Download-Code bleibt absichtlich stehen (kleiner Diff). Wenn Upstream die
Datei umbaut: den Fehler-Return an die Stelle setzen, an der der Download beginnt. Test prüft auf den Text
„downloads are disabled“.

**Prüfen:** `cd packages/core && bun test test/ripgrep.test.ts`

---

## 3. TUI-Syntax-Highlighting aus lokalen Dateien

**Zweck:** Tree-sitter-Grammatiken (`.wasm`) und Queries (`.scm`) liegen im Repo, statt zur Laufzeit von GitHub
geladen zu werden. Nur die Sprachen aus `parsers-languages.json` werden mitgeliefert (TypeScript, JavaScript,
Markdown bringt opentui selbst mit).

**Commit:** `39430c5048 feat(tui): bundle tree-sitter grammars locally`

**Neue Dateien (übernehmen, konfliktfrei):**

| Datei | Inhalt |
| --- | --- |
| `packages/tui/script/vendor-parsers.mjs` | Download-Skript (nur Entwicklungszeit, braucht Netz) |
| `packages/tui/script/parsers-languages.json` | Liste der mitgelieferten Sprachen |
| `packages/tui/assets/tree-sitter/**` | heruntergeladene Dateien + `manifest.json`, `sources.json` (generiert) |
| `packages/tui/src/parsers-local.bun.ts` | generiert: statische `with { type: "file" }`-Imports |
| `packages/tui/src/parsers-local.node.ts` | Node-Variante, liest `manifest.json` |
| `packages/tui/src/tree-sitter-assets.d.ts` | Typen für `*.wasm` / `*.scm` |
| `packages/tui/test/util/parsers-local.test.ts` | keine URLs, Dateien vorhanden, passt zu `parsers-config.ts` |

**Eingriffe in Upstream-Dateien:**

`packages/tui/package.json` → unter `"imports"` (neben `#string-width`):

```json
"#tree-sitter-parsers": {
  "bun": "./src/parsers-local.bun.ts",
  "node": "./src/parsers-local.node.ts",
  "default": "./src/parsers-local.bun.ts"
},
```

`packages/tui/src/routes/session/index.tsx`:

```ts
// vorher
import parsers from "../../parsers-config"
addDefaultParsers(parsers.parsers)
// nachher
// local-only: lokal mitgelieferte Grammatiken statt der GitHub-URLs aus parsers-config.ts (script/vendor-parsers.mjs)
import { parsers } from "#tree-sitter-parsers"
addDefaultParsers(parsers)
```

`packages/tui/test/cli/tui/group-view.test.tsx`: gleicher Austausch (Import + `addDefaultParsers(parsers)`).

`packages/cli/script/node-assets.ts`:

```ts
const treeSitterRoot = path.resolve(dir, "../tui/assets/tree-sitter")   // neben `const dir = …`
// in collectNodeAssets(), Liste der Assets:
// local-only: lokal mitgelieferte Tree-sitter-Grammatiken (packages/tui/src/parsers-local.node.ts)
...(await collectFiles(treeSitterRoot))
  .filter((relative) => !relative.endsWith(".json"))
  .map((relative) => ({
    key: `@opencode/tui/tree-sitter/${relative.replaceAll(path.sep, "/")}`,
    source: path.join(treeSitterRoot, relative),
  })),
```

**Nach jedem Release-Wechsel:**
1. Prüfen, ob Upstream `parsers-config.ts` geändert hat: `git diff <alte-basis> origin/dev -- packages/tui/src/parsers-config.ts`
2. Falls ja (oder Test „entspricht parsers-config.ts“ schlägt fehl): `node packages/tui/script/vendor-parsers.mjs`
   ausführen (einmalig mit Netz), Ergebnis committen.
3. Weitere Stellen suchen, die `parsers-config` importieren:
   `grep -rnE 'from "[^"]*parsers-config"' packages/*/src --include='*.ts' --include='*.tsx'`
   – jede neue Laufzeit-Verwendung auf `#tree-sitter-parsers` umstellen.

**Prüfen:** `cd packages/tui && bun test test/util/parsers-local.test.ts test/cli/tui/group-view.test.tsx`

---

## 4. Websuche fest einkompiliert gesperrt

**Zweck:** Die Websuche (`websearch`-Tool, Server-Aktion `websearch.query`) ist im Programm selbst gesperrt, nicht
nur per Config. Grund: Suchanfragen des Modells können Code aus der Session an einen externen Dienst schicken. Der
Anwender kann die Sperre weder in seiner Config noch per `OPENCODE_CONFIG_CONTENT` noch über die System-Config
aufheben. webfetch bleibt bewusst per Config geregelt (Abschnitt 5).

**Neue Datei:** `packages/core/src/config/builtin.ts` – die einkompilierte Config als JSONC-Text:

```jsonc
{
  "websearch": false,
  "policies": [{ "action": "websearch.use", "resource": "*", "effect": "deny" }]
}
```

`websearch: false` nimmt dem Modell das Tool weg; die Policy entfernt zusätzlich alle Suchanbieter
(`packages/core/src/config/plugin/policy.ts`), sodass auch eine direkte Server-Anfrage ins Leere läuft.

**Eingriff:** `packages/core/src/config.ts`
- Import `ConfigBuiltin` neben `ConfigManaged`.
- Vor `const loadFile`: Text mit `parseInfo` lesen, bei Fehler `Effect.die` (fail closed), daraus
  `const builtin = new Document(...)`.
- In `load` als letzter Eintrag der Liste `managed` (nach Systemverzeichnis und MDM-plist):
  `...(sources.system ? [builtin] : [])`. Dadurch gilt die Rangfolge der verwalteten Config: Einstellungen werden
  zuletzt geladen, Policies zuerst geprüft – beides hat Vorrang vor allen anderen Quellen.
- Übersprungen wird die eingebaute Config nur mit der Test-Option `system: false` (in Produktion nie gesetzt), damit
  Upstream-Tests unabhängig von den Fork-Sperren bleiben.

**Tests:**
- Neu: `packages/core/test/config/builtin.test.ts` (Benutzer-, Projekt-, System- und Content-Config schalten die
  Websuche ein und erlauben sie → Ergebnis bleibt `false`/`deny`; ohne Systemverzeichnis ebenso).
- Angepasst: `packages/core/test/config/config.test.ts`, Test „keeps only the policies of documents from
  integrations managed policy denies“ – der Hilfsfilter `supplied` schließt `ConfigManaged.Document` aus
  (+ Import `ConfigManaged`), weil die eingebaute Config wie Integrations-Dokumente keinen Pfad hat.

**Sperre aufheben (falls nötig):** Text in `builtin.ts` auf `{}` setzen oder die betreffenden Zeilen entfernen und
neu bauen. `config.ts` bleibt unverändert. Bewusst gibt es keinen Laufzeit-Schalter (Env-Variable o. Ä.).

**Konflikt-Hinweise:** Wenn Upstream die Ladereihenfolge in `load` umbaut, die eingebaute Config wieder hinter allen
verwalteten Quellen einhängen (Einstellungen: zuletzt geladen; Policies: zuerst geprüft). Neue Upstream-Tests, die
mit einem System-Verzeichnis alle Dokumente aufzählen, sehen zwei zusätzliche Einträge ohne Pfad.

**Prüfen:** `cd packages/core && bun test test/config/builtin.test.ts test/config/config.test.ts`

---

## 5. Offline-Konfiguration (nur `local-only/`, konfliktfrei)

| Datei | Zweck |
| --- | --- |
| `local-only/opencode.jsonc_template` | Config, die per Config abschaltbare Zugriffe sperrt: `update: disable`, `share: disabled`, `formatter: false`, webfetch-Deny (Loopback erlaubt), festes Standardmodell, Provider-Vorlage `organisation` (OpenAI-kompatibel, lokale Basis-URL, Standard-Denkstufe `high` mit umschaltbaren `variants`, Limits 128000/64000) mit auskommentierten Beispiel-Modelleinträgen `<mistral-large-4-id>`, `<mistral-small-4-id>`, `<gpt-oss-120b-id>` (Platzhalter-Schlüssel, von den Install-Skripten nicht ersetzt; Limits einheitlich 128000/64000, Sampling und stärkste Denkstufe als Standard-`body` laut Modellkarten, umschaltbare Denkstufen als `variants`, gpt-oss nur Texteingabe) |

Bis 2026-12-08 gab es zusätzlich `local-only/offline.env` (macOS/Linux) und den Windows-Starter
`local-only/opencode-offline.cmd`. Sie setzten `OPENCODE_DISABLE_MODELS_FETCH`, `OPENCODE_DISABLE_AUTOUPDATE` und
`OPENCODE_DISABLE_FREE_MODELS` und legten `rg.exe` in den `PATH`. Entfernt, weil alles davon fest im Programm steht
(Abschnitte 1, 9, 10) bzw. `install.bat` es erledigt (`rg.exe`, API-Key; Abschnitt 7). Umgebungsvariablen waren
außerdem unzuverlässig: der Hintergrund-Server behält die Umgebung des Aufrufs, der ihn gestartet hat.

**Nach jedem Release-Wechsel:** prüfen, ob die verwendeten Config-Schlüssel und Env-Flags noch existieren
(Upstream benennt gelegentlich um):

```sh
grep -rn "OPENCODE_MODELS_URL\|OPENCODE_MODELS_PATH" packages/*/src | head
```

Config-Schlüssel (`update`, `share`, `formatter`, `permissions`, `policies`; `websearch` siehe Abschnitt 4) im Schema unter
`packages/schema/src/config/` gegenüberprüfen.

---

## 6. Projektdokumentation

- `CLAUDE.md`: Fork-Ziel, Regeln, Tabelle der bekannten externen Zugriffe (✅ = erledigt).
- `local-only/FORK-CHANGES.md` (diese Datei), `local-only/check-fork.sh`.
- `LOCAL_ONLY_FORK_README.md` (Repo-Root, neben den Upstream-READMEs): Überblick über den Fork für Anwender und
  Betrieb (Einrichtung, Grenzen). Bei neuen Fork-Änderungen mitpflegen. Eigene Datei, damit `README.md` konfliktfrei
  bleibt.

Konflikte in `CLAUDE.md` sind unwahrscheinlich (Upstream nutzt `AGENTS.md`); die erste Zeile `@AGENTS.md` muss
erhalten bleiben.

---

## 7. Windows-Distribution bauen (nur `local-only/`, konfliktfrei)

**Zweck:** Die ZIP `opencode-windows-x64.zip` für die GitHub-Releases (`local-windows-<datum>`) reproduzierbar
bauen. Bis 2026-11-10 wurde sie von Hand zusammengestellt; die Anleitung (bis dahin `LIESMICH.txt`, deutsch) existierte nur in den ZIPs.

| Datei | Zweck |
| --- | --- |
| `local-only/build-windows.sh` | Cross-Compile von `opencode.exe` auf macOS/Linux (`OPENCODE_TARGET=windows-x64 bun run script/build.ts` in `packages/cli`), Ordner `opencode-windows/` zusammenstellen, Textdateien auf CRLF umstellen, ZIP packen. Gibt Prüfsumme, Commit und den passenden `gh release create`-Befehl aus |
| `local-only/Readme.md` | Einrichtungs- und Fehlerhinweise für Windows-Anwender, englisch, Markdown (im Repo LF, in der ZIP CRLF) |
| `local-only/install.bat` | Fragt `Organisations_Name`, `Model_Name`, `Model_Url`, `Windows_Username` (Enter = angemeldeter Benutzer) und optional `ORGANISATION_API_KEY` (Enter = nicht ändern) ab, erzeugt `opencode.jsonc` aus `opencode.jsonc_template` daneben (Vorlage bleibt unverändert) und kopiert sie nach `C:\Users\<Windows_Username>\.config\opencode\` (nur `.config\opencode` wird bei Bedarf angelegt; `C:\Users\<Windows_Username>` muss existieren, sonst Fehler vor jedem Schreibzugriff; in Windows verbotene Zeichen im Namen werden abgelehnt). Ersetzt wörtlich `Organisation LLM` (durch `Organisations_Name`), `Organisation model` und `model-id` (beide durch `Model_Name`) sowie `http://llm.intern:8000/v1` (überall, auch im Kommentar `<model-id>`). Eine vorhandene `opencode.jsonc` wird an beiden Orten vorher als `opencode.jsonc.bak` gesichert (überschreibt die Sicherung des vorigen Laufs). Ersetzung per PowerShell (`String.Replace`, UTF-8 ohne BOM), Benutzereingaben nur über `$env:`, nie per `%…%`. Lehnt `"` und `\` ab und verlangt `http(s)://`. Ein eingegebener API-Key wird (ohne Rand-Leerzeichen) per `[Environment]::SetEnvironmentVariable(…, 'User')` als Benutzervariable `ORGANISATION_API_KEY` gesetzt, nach dem Kopieren der Config; da das nur für den angemeldeten Benutzer geht, ist Key + anderer `Windows_Username` ein Fehler vor jedem Schreibzugriff. Kopiert `rg.exe` (muss neben `install.bat` liegen, sonst Fehler vor den Fragen) nach `C:\Users\<Windows_Username>\.cache\opencode\bin\rg.exe` (= `Global.Path.bin`; ein gesetztes `XDG_CACHE_HOME` wird nicht beachtet), dort findet `binary.ts` ripgrep ohne `PATH`. Damit startet `opencode.exe` direkt, ohne Starter |
| `local-only/install.sh` | Testfassung von `install.bat` mit gleichen Abläufen für macOS/Linux (fragt und prüft den API-Key ebenso, setzt aber keine Variable; kopiert `rg.exe` nach `<Benutzerordner>/.cache/opencode/bin/`, zum Testen genügt eine beliebige Datei `rg.exe`) (awk mit `index()`, da Bash 3.2 Quotes in `${var//…}` falsch behandelt). Nicht in der ZIP; Änderungen immer in beiden Dateien nachziehen. Im Repo aufgerufen, schreibt es `local-only/opencode.jsonc` (+ `.bak`), beide gitignored. Benutzerordner: Elternordner von `$HOME`; zum Testen `USERS_DIR=<tmp>` setzen, sonst wird die eigene `~/.config/opencode/opencode.jsonc` überschrieben |
| `.github/workflows/local-only-install.yml` | Testet `install.bat` auf `windows-latest` in echtem `cmd.exe` mit PowerShell 5.1 (CRLF wie in der ZIP, Eingaben per `install.bat < input.txt`): ungültige Eingaben und fehlender Benutzerordner (Exit 1, nichts geschrieben), zwei gültige Läufe (Kopie nach `C:\Users\runneradmin\.config\opencode`, Backups, kein BOM, CRLF, Vorlage unverändert) und gleicher Inhalt wie `install.sh` (Git Bash; Vergleich ohne CR, da awk dort CR beim Lesen entfernt), API-Key: wörtlich mit Sonderzeichen gesetzt, Enter behält ihn, anderer Benutzer wird abgelehnt; `rg.exe` (Platzhalterdatei): fehlt sie, Abbruch ohne Schreibzugriff, sonst Kopie nach `.cache\opencode\bin`. Läuft bei PRs, die `install.*`/`opencode.jsonc_template` ändern, und per Hand. Neue Datei, kein Upstream-Konflikt |

```sh
local-only/build-windows.sh <pfad/zu/rg.exe> [ausgabeordner]    # Standard: local-only/dist/ (gitignored)
```

Inhalt der ZIP: `opencode.exe`, `rg.exe`, `install.bat`, `opencode.jsonc_template`, `Readme.md`
(alle im Unterordner `opencode-windows/`). Werden die Platzhalter in `opencode.jsonc_template` umbenannt, `install.bat`,
`install.sh` und die Platzhalter-Prüfungen in `check-fork.sh` mitziehen.

**rg.exe** wird nicht eingecheckt (Binärdatei). Erwartet wird ripgrep 15.1.0 aus
`ripgrep-15.1.0-x86_64-pc-windows-msvc.zip` (Release-Seite von BurntSushi/ripgrep); das Skript prüft die
SHA-256-Summe (`RG_SHA256`). Bei einem ripgrep-Update `RG_SHA256`/`RG_VERSION` im Skript und die Versionsangabe in
`Readme.md` anpassen.

**Release:** Branch pushen, Release-Text in `notes.md` schreiben (bisheriges Schema: „Neu gegenüber …“, „Update“,
„Inhalt“), dann den vom Skript ausgegebenen `gh release create`-Befehl ausführen, immer mit
`-R Matthias-Gerhards/opencode_local`. Ändert sich `opencode.jsonc_template` oder `Readme.md`, im Release-Text darauf
hinweisen, dass Anwender ihre eigene `opencode.jsonc` nicht überschreiben, sondern abgleichen.

**Channel fest `local-only`:** Ohne `OPENCODE_CHANNEL` leitet `packages/script/src/index.ts` den Channel aus dem
Git-Branch ab. Ein Build vom Branch `local` bekäme den Upstream-Channel für Entwickler-Builds: alle experimentellen
Feature-Flags an (`packages/core/src/flag.ts`, `onByDefault`), eingebettete Source-Maps (+19 MB,
`packages/cli/script/build.ts`), Datenbank `opencode-local.db` und fester Service-Port. Das Skript setzt deshalb
`OPENCODE_CHANNEL=local-only` (Datenbank `opencode-local-only.db`, `packages/cli/src/database-path.ts`). Die
Releases bis 2026-11-10 hatten den Channel `local-tree-sitter`; `Readme.md` beschreibt das Umbenennen der
Datenbank. Den Channel nur mit Migrationshinweis im Release ändern.

**Nach jedem Release-Wechsel:** prüfen, ob `packages/cli/script/build.ts` noch `OPENCODE_TARGET`, `--outdir` und
den Ausgabepfad `<outdir>/cli-windows-x64/bin/opencode.exe` unterstützt und ob `OPENCODE_CHANNEL` weiterhin
ausgewertet wird (Skript einmal laufen lassen, die Zeile `"channel": "local-only"` am Anfang der Ausgabe prüfen).

---

## 8. Upstream-Workflows im Fork deaktiviert (nur GitHub-Einstellung, keine Datei geändert)

**Zweck:** Upstream-Workflows zur Triage sollen im Fork nicht laufen: Teile zielen fest auf `anomalyco/opencode`
(schreiben aus dem Fork heraus dorthin, nächtliche Fehlermails), die übrigen wenden Upstream-Regeln auf PRs im Fork an.

| Workflow | Grund |
| --- | --- |
| `triage-close-prs` | `script/github/close-prs.ts` hat `defaultRepo = "anomalyco/opencode"`, will dort alte PRs kommentieren und schließen; scheiterte seit 2026-11-23 täglich mit `403 Resource not accessible by integration` |
| `triage-close-issues` | `script/github/close-issues.ts` hat `repo = "anomalyco/opencode"` fest eingetragen, gleiches Problem, sobald ein Issue passt |
| `triage-pr-standards` | prüft PRs gegen die Upstream-PR-Vorlage, setzt `needs:compliance` und kommentiert (traf PR #4 und #5) |
| `triage-compliance-close` | schließt PRs mit `needs:compliance` nach 72 h (alle 30 Min.); Owner ausgenommen, PRs anderer wären betroffen |
| `triage-contributor` | setzt Upstream-Contributor-Labels |

**Eingriff:** Am 2026-12-01 per `gh workflow disable <datei> --repo Matthias-Gerhards/opencode_local` abgeschaltet.
Die Workflow-Dateien bleiben unverändert, daher keine Merge-Konflikte. Rückgängig: `gh workflow enable <datei>`.
Weiter aktiv: `local-only-install` (Windows-Test von `install.bat`), `nightly-beta` (läuft nur in `anomalyco/opencode`).

**Nach jedem Release-Wechsel:** neue geplante und PR-Workflows (`grep -lnE "schedule:|pull_request_target:" .github/workflows/*.yml`)
auf fest eingetragene Upstream-Ziele und Upstream-Regeln prüfen und ggf. ebenso deaktivieren. Stand prüfen:
`gh workflow list --all --repo Matthias-Gerhards/opencode_local`.

---

## 9. Update-Prüfung und Upgrades fest abgeschaltet

**Zweck:** Weder die automatische Update-Prüfung noch die manuelle Prüfung in der TUI noch `opencode upgrade`
verbinden sich mit opencode.ai, formulae.brew.sh oder Paketquellen, unabhängig von Config und Env. Vorher galt nur
`"update": "disable"` bzw. `OPENCODE_DISABLE_AUTOUPDATE` für die automatische Prüfung; die manuelle Prüfung
(`updater.check()`) beachtete beides nicht.

**Eingriff:**
- `packages/cli/src/services/updater.ts`: neues `export const offlineLayer` am Dateiende. Es baut den echten
  Updater (`make`) und ersetzt `run` (→ `undefined`), `check` (→ `unavailable` mit Hinweis), `apply`, `latest` und
  `upgrade` (→ Fehler „Updates are disabled in this offline build …“). `method` und `removal` (Deinstallation,
  lokal) bleiben.
- `packages/cli/src/index.ts`: `Effect.provide(Updater.layer)` → `Effect.provide(Updater.offlineLayer)`.

Die Upstream-Logik in `make` bleibt unverändert, ebenso ihre Tests (`updater-install.test.ts`, `upgrade.test.ts`),
die `Updater.layer` bzw. einen eigenen Stub verwenden.

**Test:** neu `packages/cli/test/updater-offline.test.ts` (Config mit `update: auto`: `run` liefert nichts,
`check` meldet `unavailable`, `latest`/`upgrade`/`apply` schlagen fehl, ohne einen Prozess zu starten).

**Konflikt-Hinweise:** Kommt in `Interface` eine neue Methode mit Netzzugriff hinzu, im `offlineLayer` ebenfalls
ersetzen. Wird `Updater.layer` an weiteren Stellen eingehängt (`grep -rn "Updater.layer" packages/cli/src`), dort
ebenfalls `offlineLayer` verwenden.

**Prüfen:** `cd packages/cli && bun test --timeout 30000 test/updater-offline.test.ts`

---

## 10. Kostenlose opencode-Modelle fest gesperrt

**Zweck:** Die kostenlosen Zen-Modelle des Anbieters `opencode` laufen in der Cloud. Upstream schaltet den Anbieter
ohne Zugangsdaten mit dem Schlüssel `public` frei, außer mit `OPENCODE_DISABLE_FREE_MODELS=1`. Im Fork bekommt er
diesen Schlüssel nie; ohne Zugangsdaten bleibt der Anbieter samt allen Modellen gesperrt. Vorher hing das an der
Env-Variable bzw. an der Policy `provider.use * deny` in der Config.

**Eingriff:** `packages/core/src/plugin/provider/opencode.ts`: `const disableFree = true` statt Auswertung von
`OPENCODE_DISABLE_FREE_MODELS`.

Bewusst **nicht** geändert: die gleichnamige Zeile in `packages/core/src/model.ts` (filtert kostenlose Modelle aus
dem Katalog). Fest auf `true` gesetzt würde sie fünf weitere Upstream-Tests brechen (`catalog.test.ts`,
`config/provider.test.ts`, `plugin/models-dev.test.ts`, `plugin/verbosity.test.ts`, `model-free.test.ts`), die
kostenlose `opencode`-Modelle als Testdaten nutzen, ohne zusätzlichen Schutz: ohne Schlüssel ist keines nutzbar.

**Tests angepasst:** `packages/core/test/plugin/provider-opencode.test.ts`: die drei Tests „… without credentials“
erwarten keinen `public`-Schlüssel, keinen verfügbaren Anbieter und keine Modelle (umbenannt in „uses no public key
and hides paid models …“, „hides free models …“, „hides output-only cost models as free …“).

**Konflikt-Hinweise:** Ändert Upstream die Zeile mit `OPENCODE_DISABLE_FREE_MODELS` in `opencode.ts`, wieder
`const disableFree = true` setzen. Neue Upstream-Tests in `provider-opencode.test.ts`, die den `public`-Schlüssel
ohne Zugangsdaten erwarten, entsprechend anpassen.

**Prüfen:** `cd packages/core && bun run script/test.ts test/plugin/provider-opencode.test.ts`

---

## Offene Punkte (noch nicht umgesetzt)

Siehe Tabelle in `CLAUDE.md` – Einträge ohne ✅: Console/Konto, webfetch im Code, Cloud-Provider-Plugins,
OAuth/MCP, Upsell/Stats, Plugin-Downloads, Sharing. Diese sind derzeit nur über die Config abgeschaltet
(Abschnitt 5), nicht im Code. Fest im Code: Websuche (Abschnitt 4), Updates (9), kostenlose Modelle (10).
