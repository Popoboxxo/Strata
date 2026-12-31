# Strata (fork Popoboxxo/Strata)

> Projektbeschreibung für Claude-Agenten. Diese Datei ist die **einzige Quelle**
> für projektspezifischen Kontext — Agenten lesen sie, statt eigenen Kontext zu haben.
>
> Generiert von agent-meta v2.0.0-beta.21 — `2026-12-28`
>
> **Längenempfehlung:** 200–500 Zeilen optimal. Über 500 Zeilen → Detailwissen in
> eigene Doku-Dateien (z.B. ARCHITECTURE.md, API.md) auslagern und manuell verlinken.
> Agent-spezifisches Wissen → `.claude/3-project/<rolle>-ext.md` (Extension).
>
> **CLAUDE.md Hierarchie (Claude Code lädt in dieser Reihenfolge):**
> 1. `~/.claude/CLAUDE.md` — global, alle Projekte (~50 Zeilen max, persönliche Präferenzen)
> 2. `<projekt>/CLAUDE.md` — diese Datei, projektspezifisch (von agent-meta verwaltet)
> 3. `<ordner>/CLAUDE.md` — optional in Unterordnern (z.B. `src/backend/CLAUDE.md`)

---

## Eigene Notizen

Hier kannst du eigene, projektspezifische Notizen eintragen. Dieser Bereich wird von `agent-meta` nicht überschrieben!

---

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

## Agenten-Konfiguration

<!-- agent-meta:managed-begin -->
<!-- Dieser Block wird von sync.py bei jedem sync automatisch aktualisiert. -->
<!-- Manuelle Änderungen hier werden überschrieben. -->

> **AI ROUTING:** Claude -> CLAUDE.md | Opencode -> AGENTS.md

Generiert von agent-meta v2.0.0-beta.21 — `2026-12-28`
DoD-Preset: **rapid-prototyping** | REQ-Traceability: false | Tests: false | Codebase-Overview: false | Security-Audit: false
> **Einstiegspunkt:** Starte mit dem `orchestrator`-Agenten für alle Entwicklungsaufgaben — Ausnahmen siehe Abschnitt »Orchestrator — Universal Router«.
<!-- agent-meta:managed-end -->
