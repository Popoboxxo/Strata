# Strata for older hardware (Unraid and TrueNAS)

> **Experimental and unofficial. Use at your own risk.** No warranty and no support promise. Tested on one system only
> (5 GB Pascal card, `ornith/Q4_K_M`, context 16k); every other model is untested. Not affiliated with the Strata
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

Not tested on TrueNAS yet. TrueNAS 25.10 supports cards from Turing (RTX 20) up; older cards have no driver there.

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
| Model and quantization | `family/size`. `auto` lets Strata choose; `custom` uses the fields "Custom family" and "Custom size". |
| Context | How much text the model keeps in mind, in tokens. Longer needs more video memory. |
| Conversation memory | How precisely that text is stored on the card: `default` (most exact), `fp16`, `int8`, `q4_0`. Each step needs less memory; `q4_0` loses accuracy on long texts. |

On the tested 5 GB card `16k` fits with the default memory format and `32k` does not. The smaller formats should fit a
longer context; this is calculated from the engine's figures and not measured yet.

A field added in a newer template does not appear in an existing container. Add it by hand (**Add another Path, Port,
Variable**; for conversation memory: variable `KV`), or add the container again from the template.

## Models

| Engine in the image | Families |
|---|---|
| `strata` | Qwen3.8-Flash-Next (`qwen`, `swift`, `coder`, `unsloth`, `gyro`), Qwen3.6 (`qwen36`), `ornith`, `hy4-flash` |
| `q4_lite` | `qwen4-35b-a3b` |
| `nemochonk` | `nemochonk` |
| `dsv41` | `deepseek41` |

Not included: Ling-3.2-Air (needs AVX2), Inkling-2-Mini, Muse-Glimmer and NVFP4.

Selectable does not mean it runs. The smallest downloads are about 20 GB (`ornith`, `qwen36`, `qwen4-35b-a3b`), the
largest more than 200 GB (`deepseek41`).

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

## Updates and going back

Unraid shows "update ready" when there is a new `latest-legacy`. Every publish also gets a GitHub release and a fixed
image tag, `<strata version>-legacy.N`. To go back, put that tag instead of `latest-legacy` in the "Repository" field.

## When it does not work

The container log shows a system report before every start and, after a failed one, the likely cause. Both are also
saved in `diagnosis.txt` in the data folder (without the API key).

- `does not fit on this graphics card`: lower **Context** or choose a smaller **Conversation memory**.
- `not enough device memory`: keep Context short and Drafting off, or choose a smaller model.
- `illegal instruction`: something uses AVX2 after all. Keep the log and report it.
- Warnings about a CPU without AVX2 are expected with this image.

## How it is built

`.github/workflows/legacy-image.yml` runs daily. When upstream Strata has a new release, it builds it:

1. `check.py`: every model in the dropdown must still exist in that release.
2. `build-engines.sh`: upstream's packaging scripts, CUDA 12.9, sm_61 to sm_120, AVX as the CPU floor, no GPU picture reader.
3. Upstream's `tools/docker/build.sh`, then `Dockerfile` on top (`entrypoint.sh`, diagnosis, `strata-clean`).
4. `smoke.Dockerfile`: all four engines start on an emulated Ivy Bridge CPU.
5. Push to `ghcr.io/popoboxxo/strata` and create the release.

No upstream file is changed, so syncing the fork causes no conflicts. If upstream changes its build scripts so that the
build no longer fits, the workflow fails and the old image stays.

For maintainers:

- When the check prints "upstream sizes not offered", add them to `MODEL_CHOICE` in the template.
- The Community Applications repository is a copy. After changing the template, run `sh legacy/ca-repo.sh <folder>`
  and push the result to `Popoboxxo/unraid-templates`.
- GitHub turns off schedules in public repositories after 60 days without activity; turn the workflow on again then.
