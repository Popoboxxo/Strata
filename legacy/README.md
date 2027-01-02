# Strata for older hardware (Unraid and TrueNAS)

> **Experimental and unofficial. Use at your own risk.** No warranty and no support promise. Tested on one system only
> (5 GB Pascal card, `ornith/Q4_K_M`); every other model is untested. Not affiliated with the Strata
> authors. Changes: [CHANGELOG.md](CHANGELOG.md).

One Docker image of [Strata](https://github.com/Niko1221/Strata) for x86-64 CPUs with AVX but without AVX2/FMA, with
NVIDIA cards from Pascal (sm_61) to Blackwell. It comes with an Unraid template and a TrueNAS compose file. Upstream's
own images need AVX2; if your CPU has it, use those.

## Requirements

- NVIDIA driver 575.51 or newer: on Unraid through the **Nvidia Driver** plugin, built into TrueNAS 25.10
- Plenty of RAM: on small cards most of the model runs on the CPU
- An SSD with free space, 20 to more than 200 GB per model

## Install on Unraid

Run this in the Unraid terminal:

```sh
wget -O /boot/config/plugins/dockerMan/templates-user/my-strata.xml \
  https://raw.githubusercontent.com/Popoboxxo/Strata/main/legacy/unraid/strata-legacy.xml
```

Then open the **Docker** tab, choose **Add Container** and pick `strata-legacy` under "User templates".

1. Set an **API key** of 16 characters or more (`openssl rand -hex 24`).
2. Set the **GPU UUID** (from the Nvidia Driver plugin page), or keep `all`.
3. Keep the **Data folder** on an SSD pool, never on the array.
4. Choose **Model and quantization**, then **Apply**.

The first start downloads the model. Follow the container log until it says `Strata is serving`, then open the WebUI.
The default host port is 8083.

## Install on TrueNAS

Tested on TrueNAS 25.10 with `glimmer/GSQ-RCO-IQ2_XS` (serves, about 0.8 tokens/s) and tried once with `ornith/Q4_K_M` (first start failed; see [TESTED.md](TESTED.md)). TrueNAS 25.10 supports cards from Turing (RTX 20) up; older cards have no driver there.

1. Create a dataset for the data on an SSD pool.
2. In the TrueNAS shell, run `nvidia-smi -L` and copy the card's UUID (`GPU-...`).
3. **Apps**, **Discover Apps**, menu, **Install via YAML**: paste [truenas/compose.yaml](truenas/compose.yaml).
4. Change the lines marked `CHANGE`: dataset path, API key, GPU UUID.
5. Save and follow the app's log until it says `Strata is serving`, then open `http://<server>:8083/`.

Settings are the environment variables in the file, with the same values as the fields below. ZFS uses free RAM as
cache; a model that needs most of the RAM competes with it.

## Settings

| Field | Meaning |
|---|---|
| Model and quantization | `family/size`. `auto` lets Strata choose; `custom` uses the fields "Custom family" and "Custom size". The template's default is `ornith/Q4_K_M`, the tested combination. |
| Context | How much text the model keeps in mind, in tokens. Longer needs more video memory. |
| Conversation memory | How precisely that text is stored on the card: `default` (most exact), `fp16`, `int8`, `q4_0`. Each step needs less memory; `q4_0` loses accuracy on long texts. |

On the tested 5 GB card `16k` fits with the default memory format and `32k` does not. With `int8`, `32k` and `48k` fit.
Measured with `ornith/Q4_K_M` and `int8` (one system, 120 GB RAM, CPU without AVX2):

| Prompt | Time to read it | Answer speed afterwards |
|---|---|---|
| short chat | under 1 s | about 21 tokens/s |
| 11,600 tokens | 54 s | 10 tokens/s |
| 23,500 tokens | 2 min | 7 tokens/s |
| 45,800 tokens | 9 min | 4.5 tokens/s |

A follow-up question on the same text starts within a second.

A field added in a newer template does not appear in an existing container. Add it by hand (**Add another Path, Port,
Variable**; for conversation memory: variable `KV`), or add the container again from the template.

### Pictures (vision)

The image contains the `strata-vision` picture reader for the main engine models (`ornith`, `qwen36`,
Qwen3.8-Flash-Next: `qwen`, `swift`, `coder`, `unsloth`, `gyro`) and for `qwen4-35b-a3b` (its own q4_lite package).
Set **Pictures** (`VISION`) to `cpu`: the picture is encoded on the processor, which uses about 1 GB of RAM and no
graphics memory but takes several seconds per picture on an old CPU. The first picture also downloads the model's
`mmproj` file (about 0.9 GB for Ornith). `VISION=gpu` is accepted by the container but is not exposed in the template
and is untested on the supported cards; the tested profile keeps pictures off. The other shape models (`nemochonk`,
`deepseek41`, `glimmer`, `hy4-flash`) read pictures inside their own engine and need no `strata-vision`.

## Profiles

The field **Strata legacy profile** (variable `STRATA_LEGACY_PROFILE`) picks a combination that was started and measured
on real hardware. It replaces Model, Context, Conversation memory, Drafting, Pictures and Parallel, and ignores "Own
model files"; the log lists what it replaced. With `none` or empty, nothing is replaced. API key, port, data folder and
GPU are always yours.

| Profile | Settings | Measured on |
|---|---|---|
| `pascal-5gb-ornith` | `ornith/Q4_K_M`, context 32k, `int8`, no drafting, no pictures, 1 request | 5 GB Pascal card, 120 GB RAM, CPU without AVX2: about 21 tokens/s, a 23,500-token prompt read in about 2 minutes |

## Models

| Engine in the image | Families |
|---|---|
| `strata` | Qwen3.8-Flash-Next (`qwen`, `swift`, `coder`, `unsloth`, `gyro`), Qwen3.6 (`qwen36`), `ornith`, `hy4-flash` |
| `q4_lite` | `qwen4-35b-a3b` |
| `nemochonk` | `nemochonk` |
| `dsv41` | `deepseek41` |
| `glimmer` | Muse-Glimmer 1.5 30B (`glimmer`), NVIDIA cards from Volta / RTX 20 up, not Pascal |

Not included: Ling-3.2-Air (needs AVX2), Inkling-2-Mini and NVFP4.

Selectable does not mean it runs. The smallest downloads are about 20 GB (`ornith`, `qwen36`, `qwen4-35b-a3b`), the
largest more than 200 GB (`deepseek41`).

Changing the model keeps the API key. The first model's settings are saved as preset `docker`, each further model gets
its own (the log names it); a variable `PRESET` of your own always wins.

## Cleaning up models

Container icon, **Console**:

| Command | Does |
|---|---|
| `strata-clean` | lists all models with size and marks the one in use; deletes nothing |
| `strata-clean NAME` | deletes this model (asks first) |
| `strata-clean --unused` | deletes all but the one in use (asks for each) |

Settings, API key and logs stay. A deleted model is downloaded again when you choose it.

If the container does not run (for example because the disk is full), there is no console. Use the Unraid terminal:

```sh
docker run --rm -it -v /mnt/user/appdata/strata:/data ghcr.io/popoboxxo/strata:latest-legacy strata-clean
```

This lists the models. To delete one, append its name and `--force`: `strata-clean NAME --force`. Stop the container
first, because without a running model nothing tells which one is in use. Change the path if your data folder is
elsewhere.

## Other commands

In the container console:

| Command | Does |
|---|---|
| `strata launch --status` | whether the server is running, and with what |
| `strata launch --show-key --preset docker` | shows the API key |
| `strata logs --follow` | follows the engine log (stop with Ctrl+C) |
| `cat /data/diagnosis.txt` | last system report and the cause of a failed start |

## Updates and going back

Unraid shows "update ready" when there is a new `latest-legacy`. Every publish also gets a GitHub release and a fixed
image tag, `<strata version>-legacy.N`. To go back, put that tag instead of `latest-legacy` in the "Repository" field.

## When it does not work

Problems and questions: [GitHub issues](https://github.com/Popoboxxo/Strata/issues).

The container log shows a system report before every start and, after a failed one, the likely cause. Both are also
saved in `diagnosis.txt` in the data folder (without the API key).

- `does not fit on this graphics card`: lower **Context** or choose a smaller **Conversation memory**.
- `not enough device memory`: keep Context short and Drafting off, or choose a smaller model.
- `qwen4-35b-a3b` hangs during the start (page-locked tier): on Unraid raise `--shm-size=2g` to `8g` in the container's extra parameters; on TrueNAS use `shm_size: 8gb` (see `truenas/compose-qwen4.yaml`). Also keep the models on an SSD.
- `illegal instruction`: something uses AVX2 after all. Keep the log and report it. Warnings about a missing AVX2
  no longer trigger this line; only exit code 132, `Illegal instruction` or `SIGILL` does.
- Warnings about a CPU without AVX2 are expected with this image.
- `hybrid CPU+GPU FFN active` in the engine log with a CPU without AVX2: part of Muse-Glimmer runs on the processor
  with the slow base path (about 0.8 tokens/s). The container log warns about this after the start, and
  `diagnosis.txt` keeps the engine's line.

## How it is built

Nothing runs by itself: a push or merge starts no build. A release happens only on request: run
`.github/workflows/legacy-image.yml` by hand on `main` with **release** ticked. If only the scripts or the template
changed, also set **base_image** (for example `ghcr.io/popoboxxo/strata:latest-legacy`): the engines of that image are
reused and only the files in `legacy/` are added, which takes minutes instead of hours. The workflow:

1. `check.py`: every model in the dropdown must still exist in that release.
2. `build-engines.sh`: upstream's packaging scripts with the build-copy patches (sm_6x `__nanosleep`, AVX2 LUT `constexpr` for 0.2.47+, glimmer AVX floor for older CPUs), CUDA 12.9, sm_61 to sm_120, AVX as the CPU floor, including the `strata-vision` picture reader (main engine and the q4_lite shape for Qwen4) built with the same AVX floor and CUDA architectures.
3. Upstream's `tools/docker/build.sh`, then `Dockerfile` on top (`entrypoint.sh`, diagnosis, `strata-clean`).
4. `smoke.Dockerfile`: all five engines, both picture readers and `strata --families` start on an emulated Ivy Bridge CPU.
5. Only on request: push to `ghcr.io/popoboxxo/strata` and create the release.

Our additions live in files upstream does not have (`legacy/`, `.github/workflows/legacy-image.yml`, `.meta-config/`,
`.claude/`). The fork does change three upstream files on purpose: AGENTS.md, CLAUDE.md and .gitignore (agent-meta),
so a sync can conflict there and the fork's version is kept. If upstream changes its build scripts so that the build
no longer fits, the workflow fails and the old image stays.

For maintainers:

- When the check prints "upstream sizes not offered", add them to `MODEL_CHOICE` in the template.
- The Community Applications repository is a copy. After changing the template, run `sh legacy/ca-repo.sh <folder>`
  and push the result to `Popoboxxo/unraid-templates`.
