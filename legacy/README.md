# Strata für ältere Hardware (Unraid)

Image für NVIDIA-Pascal-Karten (sm_61) und x86-64-CPUs mit AVX, aber ohne AVX2/FMA. Experimentell und langsam.
Mit einem Modell wurde noch nichts gemessen.

## Wie es gebaut wird

`.github/workflows/legacy-image.yml` läuft täglich. Gibt es einen neuen Upstream-Release, baut er ihn:

1. `build-engines.sh`: Upstreams `tools/packaging/build_cuda_linux.sh`, CUDA 12.9, nur sm_61, `STRATA_ISA_FLOOR=avx`,
   Haupt-Engine und `q4_lite` (Qwen4-35B-A3B), ohne Bilderkennung.
2. Upstreams `tools/docker/build.sh`.
3. `smoke.Dockerfile`: beide Engines starten auf einer emulierten Ivy-Bridge-CPU.
4. Push nach `ghcr.io/popoboxxo/strata:<version>-legacy` und `:latest-legacy`.

Keine Upstream-Datei wird geändert. „Sync fork“ auf GitHub geht deshalb ohne Konflikte, und der Build braucht
es nicht einmal: er holt den Release direkt von `Niko1221/Strata`. Ändert Upstream die Bauskripte so, dass der
Build nicht mehr passt, schlägt der Workflow fehl und das alte Image bleibt stehen.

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

Dann Docker, Add Container, Template `strata`, API-Key eintragen, Datenordner auf die SSD legen, Apply.
Der erste Start lädt das Modell (über 15 GB): im Log des Containers verfolgen.

Updates: Unraid zeigt „update ready“, sobald ein neues `latest-legacy` da ist.

## Wenn es nicht läuft

- `illegal instruction`: eine Stelle nutzt doch AVX2. Log sichern.
- `not enough device memory`: der Grafikspeicher reicht für diese Einstellung nicht. `CONTEXT` klein lassen, `DRAFTING=off`.
  Sonst ein anderes Modell wählen, z. B. `MODEL=UD-IQ3_XXS`.
