# Strata für ältere Hardware (Unraid)

> **Experimentell und inoffiziell. Nutzung auf eigene Gefahr.** Keine Gewähr, kein zugesagter Support, nur auf einem System
> getestet (Pascal mit 5 GB, `ornith/Q4_K_M`, Context 16k); alle anderen Modelle sind ungetestet. Kein Angebot der Strata-Autoren. Änderungen: [CHANGELOG.md](CHANGELOG.md).

Image für NVIDIA-Pascal-Karten (sm_61) und x86-64-CPUs mit AVX, aber ohne AVX2/FMA. Experimentell und langsam.
Mit einem Modell wurde noch nichts gemessen.

## Modelle

Im Template wählst du Modell und Quantisierung in einem Feld (`Familie/Größe`).

| Engine im Image | Familien |
|---|---|
| `strata` | Qwen3.8-Flash-Next (`qwen`, `swift`, `coder`, `unsloth`, `gyro`), Qwen3.6 (`qwen36`), `ornith`, `hy4-flash` |
| `q4_lite` | `qwen4-35b-a3b` |
| `nemochonk` | `nemochonk` |
| `dsv41` | `deepseek41` |

Nicht dabei: Ling-3.2-Air (braucht AVX2), Inkling-2-Mini und Muse-Glimmer (brauchen eine Karte ab sm_70), NVFP4.

„Wählbar“ heißt nicht „läuft“: Keines dieser Modelle wurde auf solcher Hardware gestartet. Die kleinsten
Downloads sind rund 20 GB (`ornith`, `qwen36`, `qwen4-35b-a3b`), die größten über 200 GB (`deepseek41`).
`auto` überlässt Strata die Wahl, `custom` nimmt die Felder „Custom family“ und „Custom size“.

## Wie es gebaut wird

`.github/workflows/legacy-image.yml` läuft täglich. Gibt es einen neuen Upstream-Release, baut er ihn:

1. `check.py`: Jeder Eintrag des Auswahlfelds muss es im Release noch geben.
2. `build-engines.sh`: Upstreams Paketierskripte, CUDA 12.9, nur sm_61, AVX als Untergrenze, ohne GPU-Bildleser.
3. Upstreams `tools/docker/build.sh`, darauf `Dockerfile` mit `entrypoint.sh` (das Auswahlfeld).
4. `smoke.Dockerfile`: alle vier Engines starten auf einer emulierten Ivy-Bridge-CPU.
5. Push nach `ghcr.io/popoboxxo/strata:<version>-legacy` und `:latest-legacy`.
6. GitHub-Release mit Tag `v<version>-legacy.N`, das Image bekommt denselben Tag `<version>-legacy.N`. Für einen
   alten Stand auf Unraid diesen Tag statt `latest-legacy` ins Feld „Repository“ eintragen.

Keine Upstream-Datei wird geändert. „Sync fork“ auf GitHub geht deshalb ohne Konflikte, und der Build braucht
es nicht einmal: er holt den Release direkt von `Niko1221/Strata`. Ändert Upstream die Bauskripte so, dass der
Build nicht mehr passt, schlägt der Workflow fehl und das alte Image bleibt stehen.

Meldet der Check „upstream sizes not offered“, gibt es neue Modelle: im Template in `MODEL_CHOICE` ergänzen.

## Einmalig

1. GitHub, Fork, Actions: Workflows erlauben und „Legacy hardware image“ aktivieren (Zeitpläne sind in Forks aus).
2. Nach dem ersten Push: Package `strata`, Package settings, Change visibility, **Public**.
   GitHub schaltet Zeitpläne in öffentlichen Repos nach 60 Tagen ohne Aktivität ab; dann wieder aktivieren.

## Auf Unraid installieren

Voraussetzung: Plugin „Nvidia Driver“ mit Treiber 575.51 oder neuer.

```sh
wget -O /boot/config/plugins/dockerMan/templates-user/my-strata.xml \
  https://raw.githubusercontent.com/Popoboxxo/Strata/main/legacy/unraid/strata-legacy.xml
```

Dann in der Unraid-Oberfläche: Reiter **Docker**, **Add Container**, im Feld **Template** unter
„User templates“ `strata` wählen:

- **API Key** eintragen.
- **GPU UUID**: aus der Seite des Nvidia-Driver-Plugins (`GPU-...`), oder `all`.
- **Data folder** auf einen SSD-Pool, nie aufs Array.
- **Model and quantization** wählen, Apply.

Der erste Start lädt das Modell: im Log des Containers verfolgen.

Updates: Unraid zeigt „update ready“, sobald ein neues `latest-legacy` da ist.

## Modelle aufräumen

Container-Icon → **Console**:

| Befehl | macht |
|---|---|
| `strata-clean` | zeigt alle Modelle mit Größe und welches läuft, löscht nichts |
| `strata-clean NAME` | löscht dieses Modell (fragt nach) |
| `strata-clean --unused` | löscht alle außer dem laufenden (fragt je Modell) |

Einstellungen, API-Key und Logs bleiben. Ein gelöschtes Modell wird beim nächsten Auswählen neu geladen.

Läuft der Container nicht (z. B. Platte voll), gibt es keine Console. Dann im Unraid-Terminal:

```sh
docker run --rm -it -v /mnt/user/appdata/strata:/data ghcr.io/popoboxxo/strata:latest-legacy strata-clean
```

Das zeigt die Modelle. Zum Löschen den Namen und `--force` anhängen: `strata-clean NAME --force`. Vorher den
Container stoppen, denn ohne laufendes Modell schützt `--force` keines. Pfad anpassen, falls dein Data folder
woanders liegt.

## Wenn es nicht läuft

Im Container-Log steht vor jedem Start ein Systembericht und nach einem Fehlstart die vermutete Ursache. Beides liegt
auch in `diagnosis.txt` im Data-Ordner (ohne API-Key).

- `illegal instruction`: eine Stelle nutzt doch AVX2. Log sichern.
- `not enough device memory`: der Grafikspeicher reicht für diese Einstellung nicht. `Context` klein lassen,
  `Drafting` = `off`, sonst ein kleineres Modell wählen.
- Die Warnung „This computer's CPU has no AVX2“ ist bei diesem Image erwartet.
