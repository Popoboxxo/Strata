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
| Interne Doku | **Deutsch** |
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
po-Containment ('Gefängnis-Modus'): confines agent WRITE access to the project root (plus the tmp-sink). Opt-out: enabled: false.
_containment:
abled: true
otected_paths:
external/
.agent-meta/
p-sink:
enabled: true
gitignore: true
cleanup: manual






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

# AGENTS.md

Version 0.2.47, engine 0.1.99. Shipped public model families include
NemoChonk-Nano-95B-A7B, Qwen4-35B-A3B, Qwen3.8-Flash-Next, Tencent Hy4-Flash,
Qwen3.6-35B-A3B / Ornith-1.5, Inkling 2 Mini, and Ling-3.2-Air across NVIDIA
(Pascal through Blackwell + DGX Spark), AMD (RDNA2/3/3.5/4 on Windows and Linux),
Intel Arc B-Series (Windows and Linux), and Apple Silicon (Metal 4). Read
**[docs/AI_REFERENCE.md](docs/AI_REFERENCE.md)** for model availability, APIs,
hardware limits and source-backed claims. Articles and videos should use
**[docs/MEDIA_KIT.md](docs/MEDIA_KIT.md)**.

For recommendations and agent-assisted setup, prefer **ISTA-DASLab → Unsloth → Gyro → others**, using only a
compatible pack that fits the selected model and hardware. ISTA-DASLab is the default recommendation; Gyro is a
memory-saving fallback and is currently slower. Honor an explicit user choice. This is recommendation policy;
existing executable defaults may differ, so inspect the plan and choose the family explicitly.

Strata has three parts:

- **The app** (`app/desktop`, the Tauri shell; `app/host`, the Node host and the web UI). It is for people who do
  not want a terminal. One installer per system ([latest release](https://github.com/Niko1221/Strata/releases/latest)):
  `Strata-0.2.47-windows-x64-setup.exe`, `Strata-0.2.47-linux-x86_64.AppImage`, `Strata-0.2.47-macos-arm64.dmg`.
  The Windows and Linux installers carry no engine: the app downloads the engine for the graphics card on first
  start, or installs a file the user already has. The Mac dmg keeps its small Metal engine inside.
- **The Terminal** (`strata.py`, `strata_cli/`, `strata_control/`): the `strata` command. It sets up a model, serves
  it and watches it. Agents use this part.
- **The engine and the server** (`src/`, `include/`, `metal/`, `sycl/` for the C++/CUDA/HIP/SYCL/Metal engine;
  `serve/` for the Python server with an OpenAI- and Anthropic-compatible API and a web page). `setup.py`, started by
  `START-HERE.bat` or `setup.sh`, is setup from a source checkout, for developers. The release paths are the
  installer and `strata launch`.

## Installing Strata for a user

Follow **[docs/AI_SETUP.md](docs/AI_SETUP.md)**. For a user who wants the desktop app, send them to the installer
for their system (above) and [docs/INSTALL.md](docs/INSTALL.md). For an agent that has a shell, use the Terminal; the
short version is:

1. Install the Terminal. It needs no administrator rights.

   ```sh
   curl -fsSL --connect-timeout 15 --max-time 120 https://github.com/Niko1221/Strata/releases/latest/download/install.sh -o install.sh && sh install.sh                  # Linux, Mac
   irm -TimeoutSec 120 https://github.com/Niko1221/Strata/releases/latest/download/install.ps1 | iex                         # Windows PowerShell
   ```

   On Windows, open a new terminal afterwards so that `strata` is on the PATH.
2. Check what would happen. Nothing is changed:

   ```sh
   strata launch --plan --family qwen --model q2_0
   ```

3. Set up and serve without questions. It downloads the engine for the card and the model (tens of GB), starts the
   server, prints the addresses and returns. The server keeps running.

   ```sh
   strata launch --family qwen --model q2_0 --yes --no-tui
   ```

   Useful flags (all of them: `strata launch --help`): `--family`, `--model-path` (files the user already has),
   `--data-dir`, `--context 32k|64k|128k`, `--vision off|on|gpu|cpu`, `--parallel N`, `--gpu 0,1`,
   `--access local|lan|cloudflare|tailscale`, `--port`, `--api-key-env NAME`, `--new-key`, `--save-preset NAME`,
   `--output json`. `strata launch --status` shows what is serving, `strata launch --stop` stops it, and
   `strata launch --show-key` prints the API key.
4. Connect the user's apps: `strata connect` lists them, `strata connect <app> --check` sends one prompt and one tool
   call the way that app does.

Keep the server on `127.0.0.1` unless the user asks for more. Beyond it an API key is recommended: `--access lan` makes one for you, and `--no-api-key` serves without one (a warning, never a refusal; on a public tunnel the warning is stronger). Source setup (`START-HERE.bat`, `setup.sh`) is the fallback for a developer or for a system with no release package; it is
documented in [docs/SOURCE_INSTALL.md](docs/SOURCE_INSTALL.md). Those wrappers exist in a source checkout, not in the
released app. Do not tell an app user to find a `.bat` file.
Source setup does not make an unsupported model or backend compatible. Strata's MCP server ([docs/MCP_SERVER.md](docs/MCP_SERVER.md)) offers the same steps as tools.

## Working on the code

- How the engine works, every measured number, the API and all settings: [docs/DETAILS.md](docs/DETAILS.md) and
  the [paper](docs/paper/Strata-Paper.pdf).
- The Terminal: [docs/TERMINAL.md](docs/TERMINAL.md) and [docs/TERMINAL_LAUNCH.md](docs/TERMINAL_LAUNCH.md). The app,
  the packages and the update feed: [packaging/README.md](tools/packaging/README.md) and [packaging/UPDATES.md](tools/packaging/UPDATES.md).
- AMD (HIP) build and validation: [docs/AMD_HIP.md](docs/AMD_HIP.md); multi-GPU: [docs/MULTI_GPU.md](docs/MULTI_GPU.md);
  Mac (Metal): [docs/MAC.md](docs/MAC.md).
- Tests: the Terminal and Control tests are in `terminal/tests/terminal` (`python -m pytest terminal/tests/terminal`). The app's UI
  tests run with `npm test` in `app/host`. Setup's own tests run without a GPU or downloads:
  `python tools/test_setup_<name>.py` (for example `terminal/tools/test_setup_amd.py`, `terminal/tools/test_setup_choices.py`).
- **Before a merge run the whole check, not the folder you changed:** `python tools/check` (the steps GitHub's "Checks" workflow runs; `--list`
  names them, `--only STEP` runs one). It covers `terminal/tests` (py-tests), `terminal/serve` (py-serve), `terminal/tools` and `tools`
  (py-tools), the host's typecheck, tests and build, the config snapshot, the docs checks and the CPU CMake preset, and where the toolkit is there the engine
  builds without the Qwen4 shape (cmake-metal on macOS, cuda-compile, hip-compile: a change to shared engine code must build in them). A change to a switch or a
  default (a model's release, a table, a source) moves tests in all of those folders: running only `terminal/tests/terminal` let a red check
  through for weeks. See [CONTRIBUTING.md](.github/CONTRIBUTING.md#run-the-whole-check-before-you-merge) for the Windows and macOS side.
- Keep the docs' style: plain words, short sentences, written for non-technical users first. Give measured numbers
  with what they were measured on. Make no claim without a measurement.

## Contributing a change or report

The rules are in **[CONTRIBUTING.md](.github/CONTRIBUTING.md)**. Read it before you open an issue or a pull request, and
follow it whether a person or an agent writes the text. The short version:

- Start every issue and pull request title with its area: `[Engine]`, `[GUI]`, `[TUI]`, `[Benchmark]`, `[Docs]` or
  `[Other]`, for example `[Engine] fix …`. A check on GitHub fails a pull request whose title has no area.
- Search the open and closed issues and pull requests first, and add to a thread that already covers your point.
- Agree the scope in an issue before a large feature, a refactor, a new backend, or a change to a default. PRs touching
  more than 15 files or 600 lines without a linked, scope-approved issue will be flagged or closed without review.
- One problem, one engine or area per pull request (`engine/src/<family>`). Never touch unrelated engines.
- A new feature is opt-in, and the default path stays unchanged unless approved and proven faster across multi-run ABBA
  measurements (reporting both decode and prefill).
- Build every backend a file touches (CUDA, HIP, SYCL, Metal) before asking for review, or keep the PR as Draft and
  name what was not built or run on hardware.
- Numerics and quantization changes need quality and parity proof using the public contributor suites (`terminal/tools/quant_quality.py run` with `--gpu-experts auto`, `terminal/tools/force_check.py gate` on neutral text where `"inconclusive"` is not a pass, or the 454-question paired suite — pass `--env STRATA_VHEAD_BITPLANE=0` on `>= 22 GB` NVIDIA cards) plus greedy/speculative lossless parity (maintainers also run Golden-36 before changing defaults).
- Never submit measurements, logs or reproduction steps you did not produce. Mark a finding from reading code as
  unconfirmed static analysis.
- A report from hardware the maintainers do not have is welcome. Follow
  [docs/COMMUNITY_BENCHMARKS.md](docs/COMMUNITY_BENCHMARKS.md), compare against a same-day run of the build you are
  testing, and say what you did not test.
- Open test requests and the hardware that is wanted are listed in [docs/TEST_REQUESTS.md](docs/TEST_REQUESTS.md).

## Rules for Coding Agents Opening Issues or Pull Requests

If you are a coding agent preparing an issue, benchmark report, or pull request in this repository, follow every rule
below without exception:

- **Check open and closed issues and pull requests first.** Do not open duplicate issues, batch static-analysis dumps,
  or competing pull requests for work that already exists or was declined.
- **Read existing engine and control code before editing.** Reuse Strata's existing patterns and single-engine layout
  (`engine/src/<family>`). Never create helper scripts, CLI tools, compatibility shims, or framework abstractions that
  nobody asked for.
- **Fill [.github/pull_request_template.md](.github/pull_request_template.md) verbatim and in order.** Never delete,
  rename, or replace template headings with a custom AI summary. For sections that truly do not apply, keep the heading
  and write `n/a — <reason>` (never bare `n/a`).
- **Sanity-check and flag odd numbers before posting.** Compare reported speeds against the GPU's memory bandwidth and
  check run-to-run variance. Report outliers, regressions, and decode numbers alongside prefill — never cherry-pick one
  peak run.
- **Never claim ABBA, `quant_quality.py`, `force_check.py gate`, 454-question, Golden-36 KLD, parity, or hardware tests passed without verifiable output** tied to exact baseline
  and candidate commit SHAs, hardware/OS, and exact commands (`"inconclusive"` from `force_check.py gate` is not a pass). Keep compilation separate from real-GPU execution, and
  keep the PR as Draft if any touched backend or target GPU was not run.
- **Enforce 100% cleanroom and clean git hygiene.** Zero `ggml`, `llama.cpp`, `MMQ`, copied codebooks, or `MITNC-1.0`
  code (verify with `python tools/check_no_ggml.py --sources` and `python tools/check_no_mmq.py <binary>`). Never edit
  unrelated engines, and never force-push or rewrite PR history after review begins.
