# Strata (fork Popoboxxo/Strata)

## Projekt

**Name:** Strata (fork Popoboxxo/Strata)
**Präfix:** Str
**Plattform:** Docker (NVIDIA CUDA 12), Unraid Community Apps, TrueNAS apps
**Beschreibung:** Fork of Niko1221/Strata (local LLM engine) that packages it for older hardware as one Docker image with an Unraid template and a TrueNAS compose file. Experimental and unofficial.

> Struktur: siehe Verzeichnisstruktur im Repo (`ls`/`find`); deklarativ: `.meta-config/project.yaml` → `variables.PROJECT_STRUCTURE`.

> Runtime & Abhängigkeiten: siehe Projekt-Manifest (`pyproject.toml` / `requirements.txt` / `package.json` / `manifest.json`).

**Entry-Point:** `legacy/entrypoint.sh (container), .github/workflows/legacy-image.yml (build and release)
`

**Besondere Patterns:**
Wrap or layer upstream, never edit it.
Every build is checked by legacy/check.py and legacy/smoke.Dockerfile (emulated Ivy Bridge CPU).


## Code-Konventionen

POSIX sh for container scripts. Plain words in user docs, English.
Commit and PR titles start with the area, for example [Other].


> Build: `gh workflow run legacy-image.yml --ref main (by hand only; no local engine builds)` · Test: `python3 legacy/check.py .` · Dev: `` · Reload: ``

## Anforderungs-Kategorien

Kategorien für Anforderungen:

- **Kernfunktionalität** — Kernfeatures des Projekts
- **Lifecycle** — Startup, Shutdown, Fehlerbehandlung
- **Nichtfunktionale Anforderungen** — Performance, Sicherheit, Wartbarkeit


## Commands

commands/0-external/ < commands/1-generic/ < commands/2-platform/ (spätere gewinnt); Kollision überschreibt Projektdatei mit Backup.

<!-- agent-meta:managed-begin -->
> **AI ROUTING:** Claude -> CLAUDE.md | Opencode -> AGENTS.md
> **ENTRY:** `orchestrator`-Agent (für alle Dev-Tasks).
`agent-meta v2.0.0-beta.21` | DoD: `rapid-prototyping` | REQ-Trace: `false`



## Regeln

# A2A Anti-Re-Delegation Gates

## Enforced Gates (aktiv prüfen — HARD REJECT)

1. **No Self-Handoff / No Re-Delegation:** Ein `payload`, der mit "Du bist..." beginnt, ist ein Re-Delegations-/Spec-Dump-Versuch → HARD REJECT.
2. **Orchestrator-Topologie (Session-Einstieg):**
   G1 Ein Worker dispatcht NIE einen `orchestrator` — HARD REJECT, bei jedem N.
   G2 Der Orchestrator ist der Session-Einstieg; ein Start im Main Chat erfüllt
      dieses Gate nur, wenn er jede Entwicklungsaufgabe an den `orchestrator`
      delegiert (oder `orchestrator.mode: main-chat` setzt). Höchstens
      1 gleichzeitig (bei 1 gilt der heutige Singleton),
      jede mit eindeutiger `orchestrator_id` und disjunktem Scope. Fehlende
      oder doppelte ID = HARD ERROR beim Spawn (beide Eigentümer nennen).
   G3 Ein Orchestrator dispatcht NIE einen Orchestrator — HARD REJECT.
   Fehlende Provider-Unterstützung degradiert laut auf `subagent`.
3. **Execution-Trace-Isolation:** Worker-Output muss strukturiert sein (STATUS, RESULT, ARTIFACTS). Keine rohen Logs propagieren. Ein Worker-Lauf, der ohne diesen Abschluss-Report endet, gilt als `failed`.

## Degradierte Checks (Doku-Pflicht, kein Gate — Issue #346)

Diese Checks sind dokumentierte Konventionen, keine erzwungenen Gates. Die
eigene Modell-Prüfung war Ritual ohne Gate-Wirkung — Plattform-Limits decken
den praktischen Fehlerfall ab:

| Check | Status | Begründung |
|---|---|---|
| `delegation_depth ≤ 10` | dokumentiert | Die Plattform (z.B. Claude Code) erzwingt Tiefenlimits ohnehin; eigene Prüfung ist redundant. |
| Plattform-Tiefenlimit | Hinweis | Laut Plattform-Doku (Claude Code, in diesem Repo nicht verifiziert): Subagenten schachteln bis 3 Ebenen unter dem Main Chat; änderbar über die Env-Var `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`. |
| `max_depth` via project.yaml (`orchestrator.delegation.max_depth`) | live (Soft Gate) | sync liest den Key (Default 10, geklemmt 1–50) in `A2A_MAX_DEPTH`; der Orchestrator rendert ihn als Soft Gate `depth>10`. Kein Hard-Reject: der enforced-Pfad wurde aus `validate_envelope()` entfernt |

## Schema-erzwungen: `payload.t ≤ 300 Zeichen` (Issue #812)

Das Task-Zeilen-Limit ist **kein** reiner Doku-Check mehr, sondern maschinell hinterlegt:

- **JSON Schema:** `schemas/a2a-handoff.schema.json` deklariert `maxLength: 300`
  für `payload.t` (Einzel-Envelope) und für jeden Batch-Eintrag `payload[].t`; das
  universelle Payload-Schema `schemas/handoffs/task-spec.schema.json` trägt dasselbe Limit
  für `t`. Jede Schema-Validierung (z.B. via `jsonschema`) weist überlange Task-Zeilen ab.
- **Validator:** `validate_envelope()` in `scripts/lib/delegation_syntax.py` prüft die Länge
  zusätzlich stdlib-only (ohne `jsonschema`) und meldet getrennt `payload.t` bzw.
  `payload[<index>].t` mit einem klaren Fehler.
- **Eine Quelle:** Das Limit stammt aus `orchestrator.handoff.t-size-limit` (Default 300),
  aufgelöst über `resolve_a2a_t_size_limit()` in `scripts/lib/config.py` — dieselbe Quelle
  wie der Platzhalter `300`. Ein Konsistenztest bindet Schema-`maxLength`
  und Framework-Default aneinander.

> Laufzeit-Hinweis: `validate_envelope()` bleibt eine manuell aufrufbare Utility ohne
> automatischen Dispatch-Interception-Punkt (siehe „Bekannte Grenzen"). Das Schema-Limit
> greift überall dort, wo ein Envelope tatsächlich schema-validiert wird; der
> Prompt-Appell bleibt für den normalen Dispatch bestehen.

## Per-Task-Tier: `payload.tier_override` (optional — Issue #346)

Neues optionales Envelope-Feld: `payload.tier_override: <tier>` übersteuert die
Rolle→Tier-Auflösung (`role-defaults.yaml` → `model`) nur für genau diesen Dispatch.

**Guardrails (Referenz-Implementierung: `resolve_tier_override()` in `scripts/lib/delegation_syntax.py`):**

1. **Preset-Bounds:** Der Tier-Name muss im aktiven tier-preset existieren (`config/tier-presets.yaml` — globales `tiers:` plus `providers.<provider>.tiers` wenn Provider-Kontext vorliegt). Unbekannter Tier oder Tier außerhalb des Presets → Override wird verworfen, Fallback auf Rollen-Default.
2. **Kein Downgrade sicherheitskritischer Rollen:** Rollen aus `tier-override-policy.security-critical-roles` (`config/role-defaults.yaml`; Default: `code-reviewer`) können per Override nur gleich- oder höhergestuft werden.
3. **Audit-Log-Pflicht:** Jeder Override-Versuch — angenommen ODER abgelehnt — wird im Delegations-Tracker/Checkpoint protokolliert: `tier_override=<tier> (applied|rejected: <reason>)`.

## Per-Task-Modell: `payload.model_override` (optional)

`payload.model_override: <modell-id>` (auch je Batch-Eintrag) wählt ein Modell aus dem effektiven Pool des Ziel-Providers; `provider` ist Pflicht vom Aufrufer, nie aus dem Envelope.

**Guardrails (`resolve_model_override()`):**

1. **Pool-Containment:** nur Modelle aus dem effektiven Pool (Tiers plus aktive Sammler, Ignore-Flags beachtet), sonst Rollen-Default.
2. **Kein Free-Modell für sicherheitskritische Rollen** ohne `allow-free-for-security: true` (`model-routing.security-free-blocked`; Opt-in: WARNUNG `model-routing.security-free-optin`).
3. **Audit:** `model_override=<id> (applied|rejected: <reason>)` im Tracker.

## Runtime-Enforcement-Tier: `permission`

Ob der `# CRITICAL GATE` („MAIN CHAT darf nicht selbst editieren") auf diesem
Provider per Runtime-Gate (`hook`/`plugin`), nur partiell über den
Permission-Layer (`permission`, ohne Delegations-Provenienz) oder rein
prompt-basiert (`advisory`) durchgesetzt wird, nennt das Tier
`permission`. Die konkreten Grenzen dieses Schutzes stehen unter
„Bekannte Grenzen".

## Bekannte Grenzen

- **Destructive-Gate-Ask (#1217, DEFAULT AUS):** Der optionale `ask`-Pfad für `git branch -D` / `git push --delete` / `git push :<ref>` zeigt den unveränderten Befehl im Harness-Dialog; die Freigabe gibt ausschließlich der Mensch, nie ein Agent, Sentinel (`#agent-meta:agent=…`), `agent_id` oder vom Modell geschriebener Text. Diese Quellen können weder `ask` auslösen noch `permissionDecision: "allow"` erzeugen, und ein späteres Strict-/Mutations-Verdikt gewinnt immer (`exit 2`). Ohne positiv festgestellte Interaktivität (Headless/unbekannt) bleibt es beim harten `exit 2` — kein Fail-Open. Der Audit-Eintrag `decision=asked` bedeutet nur „Prompt angeboten", nicht „Befehl ausgeführt"; `approved`/`denied` ohne Harness-Event werden nicht geloggt. Aktivierung bleibt bis zum dokumentierten Live-Test aus (Spec OFFEN 1).
- **Singleton-Orchestrator (Punkt 2) stützt sich nur auf die selbstdeklarierte Agenten-Identität** (`#agent-meta:agent=<name>` in `.claude/hooks/orchestrator-guard.sh`), im Hook dokumentiert als "soft, self-reported convention, not a security boundary". Jeder Agent kann sich als privilegiert deklarieren; das Harness-`agent_id` nennt nur "irgendein Subagent", nicht die Rolle. **Bewusste Design-Grenze, kein behebbarer Bug.** Harte Grenzen brauchen Kontrollen außerhalb des Agenten-Systems (Branch-Protection, Pre-Receive-Hooks, Review-Pflicht); destruktive Operationen bleiben nutzergenehmigt.
- **`resolve_tier_override()` und `resolve_model_override()` sind dormant by design** — es gibt keinen Interception-Punkt im Runtime-Dispatch (siehe `validate_envelope()`-Docstring in `scripts/lib/delegation_syntax.py`). Die Guardrails sind prompt-basiert durchgesetzt (Orchestrator-Template, Tier-/Modell-Selection-Sektion); die Python-Funktionen sind die testbaren Referenz-Implementierungen.
- **`subagent_permissions` (optional) ist auf ALLEN Providern prompt-basiert plus Sync-Time-Validierung** — es gibt keinen Runtime-Dispatch-Gate. Die `strict`/`warn`-Anweisung oben wird nur gerendert, wenn der Modus aktiv ist; ein Modell kann sie ignorieren (identische, akzeptierte Grenze wie bei `orchestrator.mode: strict`). Bei `off` wird nichts gerendert.
- **Große Ergebnisse gehören in Dateien, nicht in den Return-Channel.** Der synchrone Tool-Result-Kanal hat ein undokumentiertes Größenlimit; überlange Antworten können ohne Fehlersignal beschnitten zurückkommen (agent-meta #514). Read-only-Rollen ohne `Write` (`Plan`, `Explore`, `code-reviewer`) sind davon strukturell betroffen. Daher: Artefakte ab ~1000 Zeilen (Pläne, Konzepte, Reviews) immer von einer schreibfähigen Rolle in eine Datei schreiben lassen und nur den Pfad zurückgeben. Empfangene Ergebnisse auf Vollständigkeit prüfen (fehlender Kopf/erste Abschnitte = Truncation), nicht blind weiterverarbeiten.



# Artefakt-Ausgabeorte (artifact-locations)

> Lazy-Regel — bei Bedarf per `Read` öffnen: `.opencode/skills/artifact-locations/SKILL.md`.

Diese Regel ist die verbindliche Übersicht über die **23 Artefakt-Klassen** der
Matrix `artifact-locations` (Issue #1186). Die Matrix ist die einzige Wahrheits-
quelle für Ausgabeort, Modus, Naming und Git-Behandlung. Rollen schreiben
ausschließlich in die unten genannten Variablen — niemals in ein Pfad-Literal.
Konkrete, aufgelöste Werte liefert `python3 scripts/sync.py --status-artifacts --json`.

## Modus-Semantik

| Modus | Bedeutung |
|---|---|
| `files` | Ausgabe in das klassenbezogene Verzeichnis / die klassenbezogene Datei; das Ziel wird idempotent angelegt. |
| `inline` | Das Artefakt bleibt im Prompt / Chat — kein Datei-Ziel, kein Output-Datei-Versprechen. |
| `off` | Die Klasse ist deaktiviert; ein Schreibziel entfällt (bei Bedarf mit `fallback-parent` umleiten). |

## Klassen-Tabelle — 14 Nicht-SE + 9 SE

### Nicht-SE-Klassen (14)

| Klasse | Variable(n) | Zweck / kind |
|---|---|---|
| specs | `docs/specs` | Spezifikationen |
| plans | `docs/plans` | Implementierungspläne |
| concepts | `docs/concepts` | Konzepte |
| spikes | `docs/spikes` | Spikes |
| reviews | `docs/reviews` | Reviews (kind: code, concept, domain, copyedit, proofread, se) |
| audits | `docs/audits` | Audits (kind: security, dependency, a11y, lifecycle, prompt, ai-security) |
| analysis | `docs/analysis` | Analysen (kind: analysis, triage, perf, log, research, estimate, conclusion) |
| reports | `docs/reports` | Reports (kind: vv) |
| adr | `docs/adr` | Architecture Decision Records |
| traceability | `docs/traceability` | Traceability-Matrizen |
| runbooks | `docs/runbooks` | Runbooks |
| project-docs | `ARTIFACT_ARCHITECTURE_FILE`, `ARTIFACT_CODEBASE_OVERVIEW_FILE`, `ARTIFACT_REQUIREMENTS_FILE`, `ARTIFACT_ISSUE_LABELS_FILE` | Projekt-Dokumente (Datei-Set); konkrete Pfade via `--status-artifacts --json` |
| scratch | `.tmp` | Ephemere Zwischenstände (ignored) |
| state | `.meta-viz` | Ephemerer Zustand / Event-Log (ignored) |

### SE-Klassen (9)

Basis ist `SE` (Alias `SE_BASE_DIR`); `se-root` ist keine eigene
Klasse, sondern der Default der neun `path`-Felder.

| Klasse | Variable | Leaf-Muster |
|---|---|---|
| se-requirements | `SE` | L{level}_Requirements |
| se-architecture | `SE` | L{level}_Architecture |
| se-decomposition | `SE` | Architektur-Dekomposition |
| se-interfaces | `SE` | L{level}_Interfaces |
| se-implementation | `SE` | L{level}_Impl |
| se-testplan | `SE` | L{level}_TestPlan |
| se-validation | `SE` | L{level}_Validation |
| se-verification | `SE` | L{level}_Verification |
| se-decisions | `SE` | L{level}_Decisions |

SE-globale Reviews, Reports, ADR und Traceability sind keine eigenen Klassen,
sondern abgeleitete Projektionen von `SE`:
`SE/reviews`, `SE/reports`,
`SE/ADR`, `SE/traceability`.
`mode`, `git`, `naming`, `legacy[]` und `unmanaged[]` kommen ausschließlich aus
der Matrix — `unmanaged[]` ist keine Klasse.

## Rollen-Anleitung

- Niemals ein Pfad-Literal schreiben; immer die Variable der jeweiligen Klasse
  aus der Tabelle verwenden (`ARTIFACT_*_DIR` bzw. `ARTIFACT_*_FILE`).
- `mode: inline` ⇒ kein Output-Datei-Ziel erwähnen; `mode: off` ⇒ `fallback-parent`
  beachten; Roh-Evidenz verbleibt auf `.tmp` / `.tmp`.
- Naming folgt dem Token-Kanon der Matrix; Dateinamen erzeugt die Rolle, das
  Verzeichnis kommt aus der Variable.
- Legacy-Ablagen sind read-only und kein Default; der Default liegt unter
  `SE`.



# Branch-Guard

Verwende Feature-Branches (`feat/`, `fix/`, `chore/`). Keine Code-Änderungen direkt auf `main` oder `master`.

Details (Guard-Terminologie: Convention vs. Security Boundary, bekannte technische Grenzen): `rules/1-generic/branch-guard.md`.


# Commit-Konventionen

Verwende Conventional Commits (feat, fix, chore).
Beschreibungssprache: `Englisch`
Max 72 Zeichen in erster Zeile. Imperativ.
Format: `<type>: <beschreibung>` (Bsp: `feat: ...`)

Trailer: Die per `commit.trailers` (Projekt-Config) konfigurierten Trailer stehen wörtlich (verbatim, je Zeile genau einmal) im Footer der Commit-Message. Vorrang: expliziter Auftrag > Projekt-Config > Harness-Attribution (siehe `git`-Agent, Abschnitt Commit trailers).



# Definition of Done (DoD)

Pflicht: Code komplett, Konventionen & Conv. Commits eingehalten, keine Regressions.



# GitHub Issue Lifecycle

Issues referenzieren und am Ende mit passendem Keyword (`Fixes #123`, `Closes #123`) im PR oder Commit schließen. Kommentiere das Issue nach Fertigstellung.

## Checkbox-Sync beim Merge

- **Vollfix:** Wird ein Issue per Closing-Keyword geschlossen, hake alle Checkboxen ab oder schließe das Issue mit einem Kommentar, der jede nicht erledigte Checkbox begründet.
- **Teilfix:** Hake erledigte Checkboxen ab und kommentiere die verbleibenden Punkte als „Rest offen: …"; das Issue bleibt offen.
- **Nach dem Merge:** Kommentiere PR/Commit und den aktuellen Stand; ein geschlossenes Issue darf keine offenen Checkboxen behalten.

Mechanischer Check: `python3 scripts/issue_hygiene_check.py --pr-body <file> [--check-citations]` meldet Issues mit offenen Checkboxen, die per Closing-Keyword referenziert oder bereits geschlossen sind (CI-Job `issue-hygiene`).

## Pfad-Referenzen

`path:line`-Referenzen in Issue-Bodies sind repo-relativ (ab Projektwurzel) und vor dem Bearbeiten zu verifizieren; Shorthand (`datei.py:3` ohne Pfad) ist zu vermeiden.



# Sprachregeln

| Kontext | Sprache |
|---|---|
| User-Kommunikation | **Deutsch** |
| User-Input | **Deutsch** |
| Externe Doku | **Englisch** |
| Interne Doku | **Englisch** |
| Code/Commits | **Englisch** |



# Lifecycle-Tasks

Beim Start prüfen: existiert die in diesem Provider-Kontext genannte pending-tasks-Datei?
Falls ja und enthält `- [ ]`: User fragen ob delegiert werden soll.
Nach Erledigung: löschen. Datei nicht committen.



# MCP Hard Prohibitions

> Kurzfassung der harten Tool-Verbote aktiver MCP-Server. Vollständige Tool-Listen und
> Hinweise: pro Provider in `.opencode/skills` — jeweils `mcp-<server>/SKILL.md` (`use-lazy-rules.md`).

- (keine aktiven MCP-Server mit gesperrten Tools)



# No Worktree Isolation

**Anti-Pattern:** Niemals `isolation: "worktree"` beim Spawnen verwenden — Agenten schreiben dann in `.claude/worktrees/agent-<id>/` statt ins Projektverzeichnis (Datenverlust).

**Cross-Harness-Checkouts** (ein Checkout pro Harness) sind kein `isolation`-Argument und bleiben erlaubt.

Alle Agenten arbeiten direkt im Projektverzeichnis (Isolation weglassen). `.claude/` u. ä. ist Infrastruktur-Ordner, kein Arbeitsverzeichnis.



# Repo-Containment („Gefängnis-Modus")

Repo-Containment ist AKTIV: Schreibzugriffe nur in Projekt-Wurzel und Zusatzwurzeln (unten); Scratch-Sink ist `.tmp/`.
Durchsetzung: PreToolUse-Hook = **Convention boundary** (keine Security Boundary, nur gegen akzidentellen Missbrauch; Convention boundary = fail-closed nur gegen akzidentellen Missbrauch, Security boundary = auch gegen deliberate Umgehung).
Zusatzwurzeln (#1415/#1593, ADR 0006): `scratchpad_dir` (Opt-out `allow-harness-scratchpad`) und `additionalDirectories` aus `extra-roots-sources` (nie repo-lokal/System-Temp/Zusatzwurzel) nur strikt unter System-Temp; Bash-Indirektion bleibt unbegrenzt.
Kerngrenzen: Indirektion (`eval`, `bash -c`, `xargs`, Interpreter, Variablen-Ziele) und exotische Redirections/`cd`-Ketten umgehen den Tokenizer; Symlink-/TOCTOU-Escape ist nur per `realpath` gemildert; MCP-/Nicht-Tool-Schreibpfade und Selbst-Deaktivierung des Guards durch den Agenten sind nicht abgedeckt; hook-lose Provider erhalten nur die Prompt-Konvention.



# Report-Contract

Für `analysis`/`audits`. Prüfung: `scripts/lib/consistency/report_content.py`;
Skelett: `templates/reports/analysis-report.template.md`.

- Kopf (≤20 Zeilen): `> Status: WIP|ABGESCHLOSSEN` (Aliase: `DRAFT`=WIP, `FINAL`=ABGESCHLOSSEN); erste gültige Zeile gewinnt, zwei Werte → `report.duplicate-status`.
- Pflichtsektion: `## Nicht geprüft`|`## Not verified`.
- Pending: `_(pending)_`, `TODO`, `TBD`, `_(wird nach Abschluss befüllt)_`; WIP/DRAFT still, final → `report.incomplete-final`.
- `report.completeness` (Kopf/Sektion fehlt): ERROR nur geändert, sonst WARNING; andere `report.*` immer WARNING.
- Zitate (opt-in `--check-citations`): `path:line`/`path:start-end` repo-relativ; Findings `report.citation-*`; nur Range-Plausibilität.



# SE-Kaskade: ADR-Standard

Verbindlicher MADR-Minimal-Standard für Architecture Decision Records in der
SE-Kaskade (Issue #339 B1). Normativ nur bei aktiver SE-Kaskade.




# SE-Kaskade: Artefakt-Taxonomie

Verbindliche Taxonomie, Trennregel und Output-Location-Regeln für alle SE-Artefakte
(Issue #339 B3/B4, Issue #334). Normativ nur bei aktiver SE-Kaskade.




# SE-Kaskade: Review-Lifecycle

Verbindlicher Review-Lifecycle mit Protokoll-Pflicht und RVW-Finding-IDs für die
SE-Kaskade (Issue #339 B5). Normativ nur bei aktiver SE-Kaskade.




# Security Paved Roads

Security wird als vorgeprüfte Paved-Road-Blöcke geliefert, nicht als DIY-Aufgabe:
**invisible, consistent, embedded, non-optional** (Netflix Paved Roads / Golden Path).
Ein Block ist ausgereift, sicherheitsgeprüft und wird identisch überall verwendet —
niemand implementiert Security-Logik selbst neu.

## Block-Katalog

| Block | Abdeckt | Eigentümer-Agent |
|-------|---------|------------------|
| `auth-flow` | Authentifizierung (Login, Session, Token) | *(keine aktive Eigentümer-Rolle)* |
| `dependency-check` | SBOM + CVE-Scan der Abhängigkeiten | *(keine aktive Eigentümer-Rolle)* |
| `input-validation` | Eingabevalidierung (Schema, Sanitizing) | *(keine aktive Eigentümer-Rolle)* |
| `rate-limiting` | Rate-Limiting / Throttling | *(keine aktive Eigentümer-Rolle)* |
| `cors-config` | CORS-Konfiguration | *(keine aktive Eigentümer-Rolle)* |
| `secret-scanning` | Secret-Scan (Leaks in Diffs, Commits, Logs) | *(keine aktive Eigentümer-Rolle)* |

## Enforcement

- **Vor jedem Commit:** Secret-Scan über den Block `secret-scanning` ausführen.
- **Vor jedem Deploy:** `dependency-check` (SBOM + CVE) ausführen.
- **Für neue Features:** den `auth-flow`-Block nutzen statt Auth selbst zu bauen.

DIY-Security ist eine Anti-Pattern: jede Variante erzeugt unbekannte Lücken.
Abweichungen vom Block-Katalog werden als Review-Befund
gemeldet, nicht als Eigenbau gerechtfertigt.



# Session-Abschluss

Delegate Session-Zusammenfassung an `documenter` am Ende großer Features, um CODEBASE_OVERVIEW.md aktuell zu halten.



# Submodule-Schutzkonzept

Regeln für den Umgang mit allen Git-Submodulen (`.agent-meta/`, `external/*/`, und alle weiteren in `.gitmodules`, falls vorhanden):

- **Keine direkten Änderungen in Submodul-Verzeichnissen:** Dateien in `.agent-meta/`, `external/*/` und allen anderen Submodul-Pfaden aus einer vorhandenen `.gitmodules` dürfen in Konsumenten-Repositories niemals direkt editiert oder committet werden. Submodule sind separate Repositories mit eigenem Lifecycle (Build, Push, Deploy, Version-Tags). Änderungen MÜSSEN im Submodul-Repo selbst durchgeführt, committet und gepusht werden — danach aktualisiert das Parent-Repo die Pinned-Commit-Referenz.
- **Keine Mutation von `.gitmodules` / Git Staging:** `.gitmodules` darf nicht automatisch modifiziert werden und Submodule dürfen nicht automatisch via `git add` gestaged werden.
- **Kein Source-Code-Scaffolding in Konsumenten-Projekten:** In Konsumenten-Projekten wird kein Anwendungscode generiert/gerüstet; verwaltet werden ausschließlich `.meta-config/project.yaml` und die Managed Blocks.
- **Framework-Änderungen nur im agent-meta Repo:** Änderungen am agent-meta Framework müssen auf Feature-Branches im agent-meta Repository selbst durchgeführt werden.



# Threat Model — die 4 Fragen

Vor jedem öffentlichen Release die 4 Fragen beantworten (Igor Andriushchenko,
CISO Lovable):

1. **Was baust du?** — Datenspeicherung, Auth, Autorisierung, woher kommen die User?
2. **Was könnte schiefgehen?** — Worst-Case-Szenarien (Leak, Bypass, Datenverlust).
3. **Was tust du dagegen?** — konkrete Gegenmaßnahme pro Risiko.
4. **Was sind die Konsequenzen?** — Business-Impact, Datenverlust, Reputation.

## Anwendung

- `orchestrator` stellt die 4 Fragen vor Feature-Releases.
- **Interne Apps:** vereinfacht — 1–2 Fragen reichen.
- **Customer-facing Apps:** vollständig — alle 4 Fragen plus dokumentiertes Threat Model.



# CRITICAL GATE (runtime-partially enforced)
Der `orchestrator` ist in diesem Projekt der Session-Einstieg (`strict` verlangt das).
Eine Session im Main Chat erfüllt dieses Gate nur, wenn sie jede Entwicklungsaufgabe an
den `orchestrator` delegiert — vorausgesetzt, der Provider lässt diesen Start aus dem
Main Chat zu — oder wenn der Nutzer `orchestrator.mode: main-chat` setzt (dann ist der
Main Chat Router + Worker).
Provider-native Permissions block Main-Chat-Writes; Delegations-Provenienz ist
NICHT erzwungen (Prompt + Permission-Layer).

## Git Delegation
Git-Mutationen -> `git` Agent. Strict: Main Chat ohne Bash (auch read-only Git) — Lesezugriffe via Subagent.
**Merge-Muster (#1172):** Main Chat -> `git` direkt (PR-Merges); Orchestrator-Pfad 2026-11-06 als „Merge Without Review" blockiert (Ursache außerhalb des Repos, nicht reproduziert), Fallback; #783.
Ohne `git`-Sentinel: kein `git init`/`git config`-Write/`git stash` (Guard-Mutationsliste).

**Direct-Dispatch-Ausnahmen:** `orchestrator` ist einziger Dispatcher für Dev/Review/Commit-Loops; Main Chat: Brief. **1-Step** = ein lesender Tool-Call (`Read`/`Glob`/`Grep`), kein Edit/Shell/Spawn. **Ziele:** `orchestrator` (Pflichtroute), `git` (Merge-Muster oder Einzelbefehl). **User-Override** nur `advisory`/`main-chat`, nie `strict`. Verboten: direkter Dispatch an Worker-Rollen (Dev-Tiers, Reviewer, Test-Rollen) statt an `orchestrator`/`git`.

**Geparkter Orchestrator:** Ein Orchestrator mit laufenden Workern ist geparkt, nicht fertig. Keinen zweiten starten; den bestehenden über das verfügbare Worker-Control-/Messaging-Tool fortsetzen (kein neuer Dispatch).

Native Extensions erlaubt; Branch-Guard/DoD binden.
Skill-Loops wie `subagent-driven-development` sind KEINE dritte Ausnahme: nur im `orchestrator`-Loop, nie als Dev-Task-Einstieg. Einzige Ausnahmen: Direct-Dispatch-Ausnahmen (oben).

Anti-Recursion: Worker dürfen nicht an `orchestrator` zurück delegieren.



Fork rules. The fork's own work lives in legacy/ and .github/workflows/legacy-image.yml.
- Do not change upstream files; the fork must stay mergeable with upstream. Exception: AGENTS.md, .gitignore and the agent-meta files.
- Release only when the user asks for it: run legacy-image.yml on main with "release" ticked. No automatic triggers.
- Script or template changes only: set the workflow input base_image; do not rebuild the engines.
- No local engine builds; compile through GitHub Actions and ask before heavy local work.
- Upstream is pinned to v0.2.46: 0.2.47 does not run without AVX2 (issue #7).
- Never name the user's machines anywhere in the project; write "Unraid" or "TrueNAS". Never commit API keys.
- After a release, copy the template to Popoboxxo/unraid-templates (sh legacy/ca-repo.sh <folder>).






## Übrige Regeln (Lazy-Load)

Nicht-Kern-Regeln liegen als `<name>/SKILL.md` in .opencode/skills (Progressive Disclosure, #192) — bei Bedarf per `Read` laden.



## Agent Directory
> Agenten (Prompts) liegen in `.opencode/agents`.

| Agent | Core Capabilities |
|-------|-------------------|
| `agent-meta-manager` | agent-meta verwalten: Upgrade, Sync, Feedback |
| `code-reviewer` | Clean Code Gatekeeper: Blast-Radius-Analyse, SOLID/DRY Prüfung, Code-Qualität |
| `developer` | Feature-Implementierung, Bugfixes |
| `docker` | Dev-Stack verwalten, Test-Stack starten, Binary-Management |
| `documenter` | CODEBASE_OVERVIEW, ARCHITECTURE, README |
| `git` | Commits, Branches, Tags |
| `meta-feedback` | Verbesserungsvorschläge für agent-meta als GitHub Issues einreichen |
| `orchestrator` | Einstiegspunkt für alle Entwicklungsaufgaben |
| `release` | Versioning, Changelog, Build-Artifact |
| `tester` | TDD, Test-Suite ausführen, Testabdeckung sichern |




<!-- agent-meta:managed-end -->

## Eigene Notizen

Hier kannst du eigene, projektspezifische Notizen eintragen. Dieser Bereich wird von `agent-meta` nicht überschrieben!
