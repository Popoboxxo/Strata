# Tested and planned models

What was tried with this image, and what is still to be tried. One system each, so treat the results as examples, not promises.

Defaults unless a table says otherwise: conversation memory (`KV`) `default`, drafting off, vision off, parallel 1.
The column names are the settings `MODEL_CHOICE`, `CONTEXT`, `KV`, `DRAFTING`, `VISION` and `PARALLEL`.

## Tested on Unraid

Card class: small Pascal card. CPU with AVX but no AVX2.

| MODEL_CHOICE | CONTEXT | KV | DRAFTING | VISION | PARALLEL | Result |
|---|---|---|---|---|---|---|
| `ornith/Q4_K_M` | 16k | default | off | off | 1 | Loads and serves. |
| `ornith/Q4_K_M` | 32k | default | off | off | 1 | Does not fit. |
| `ornith/Q4_K_M` | 32k | `int8` | off | off | 1 | Works (profile `pascal-5gb-ornith`). About 21 tokens/s, a 23.5k-token prompt read in about 2 minutes, code word recalled 3 of 3. |
| `qwen36/Q8_0` | not recorded | default | off | off | 1 | Downloaded, launch failed with code 6. Cause unknown. |

Speeds with `ornith/Q4_K_M` and `int8`:

| Prompt | Time to read it | Answer speed afterwards |
|---|---|---|
| short chat | under 1 s | about 21 tokens/s |
| 11,600 tokens | 54 s | 10 tokens/s |
| 23,500 tokens | 2 min | 7 tokens/s |
| 45,800 tokens | 9 min | 4.5 tokens/s |

## Tested on TrueNAS

Card class: 8 GB card, RTX generation. Image `0.2.46-legacy.5`.

| MODEL_CHOICE | CONTEXT | KV | DRAFTING | VISION | PARALLEL | Result | Compose |
|---|---|---|---|---|---|---|---|
| `glimmer/GSQ-RCO-IQ2_XS` | 16k | default | off | off | 1 | Loads and serves, but too slow for daily use: about 0.8 tokens/s. Download 12.6 GB. | [compose-glimmer.yaml](truenas/compose-glimmer.yaml) |
| `ornith/Q4_K_M` | 16k | default | off | off | 1 | First start failed, see below. Retry result not recorded. | [compose-ornith.yaml](truenas/compose-ornith.yaml) |

### Glimmer

| Prompt tokens | Time to first token | Output rate |
|---|---|---|
| 159 | 4 s | 0.74 tokens/s |
| 157 | 3 s | 0.84 tokens/s |
| 2,169 | 13 s | 0.85 tokens/s |
| 8,169 | 39 s | 0.82 tokens/s |

- Prompt reading: about 230 tokens/s.
- Answer quality not judged: in the outputs seen, the token limit was used up during thinking.
- While answering: video memory almost full, GPU load 0 % in samples, CPU busy.
- Part of the model runs on the CPU (engine log: hybrid CPU+GPU FFN active, 11 layers split). Glimmer's fast CPU kernels need AVX2; without it the base path runs. This is likely the limit, not proven by a profile.
- Image `0.2.46-legacy.7` builds the glimmer baseline files with the AVX floor (upstream issue #13037): on an AVX-only CPU the base path uses 256-bit AVX instead of SSE4.2. Upstream measured 1.60x on CPU picture encoding (124.2 s to 77.7 s for a 12 MP photo); not re-measured on this host.
- The container log warns when the engine log shows that hybrid split and the CPU lacks AVX2/FMA/F16C; `diagnosis.txt` keeps the engine's hybrid line, and a memory failure names the lowest free video memory seen while the engine ran.
- Two starts failed with `cudaMalloc` out of memory; a later start with the same settings worked. Cause unknown.
- Details: [issue #17](https://github.com/Popoboxxo/Strata/issues/17).

### Ornith

- The first start said `This engine does not run Ornith yet`.
- A later manual `strata --families` check listed `qwen35moe`, so the engine can run it.
- Suspected, not proven: the check at start ran into its 60 s timeout.
- The report's `Cause: CPU instruction` line was wrong. It matches the AVX2 warning.
- Vision: image `0.2.46-legacy.7` and newer contain the `strata-vision` reader with the AVX CPU floor for the main engine models (Ornith, Qwen3.6, Qwen3.8-Flash-Next) and for Qwen4 in the q4_lite package, so `VISION=cpu` is possible. A real image request has not been tested on this host yet; expect slow CPU encoding, about 1 GB extra RAM and the 0.9 GB `mmproj` download on first use.

## What to try instead

Nothing here is proven on TrueNAS.

1. `ornith/Q4_K_M`: first choice. It runs on the main engine, built for AVX; about 21 tokens/s in the Unraid test on a small Pascal card.
2. `qwen4-35b-a3b/Compact`, context 8k.
3. `coder/IQ1_M`: needs much more RAM; check free RAM first.

Glimmer on an 8 GB card without AVX2 is not recommended. There is no smaller GSQ quant than `IQ2_XS`. A card with more video memory would probably help; not tested.

## Planned on TrueNAS (not tested)

| MODEL_CHOICE | CONTEXT | KV | DRAFTING | VISION | PARALLEL | Notes | Compose |
|---|---|---|---|---|---|---|---|
| `qwen4-35b-a3b/Compact` | 8k first, then 32k | default | off | off | 1 | Tried once: starts with shm_size 8gb, but only 1 to 2 tokens/s and the engine stopped four times in 10 minutes (see below). There is no 16k step for Qwen4. Download about 23 GB. | [compose-qwen4.yaml](truenas/compose-qwen4.yaml) (8k) |
| `coder/IQ1_M` | 16k | default | off | off | 1 | Download about 58 GB. Probably slow on a small card. | [compose-coder.yaml](truenas/compose-coder.yaml) |

### Qwen4 (tried once, image `0.2.46-legacy.6`)

- With `shm_size: 2gb` the first start stopped at the page-locked tier (`Q4S page-locked tier: 3.73 GiB of VRAM-held experts handed back before it is sized`) and the engine was stopped after about 10 minutes; the models also sat on an HDD pool at first.
- With `shm_size: 8gb` and the models on an SSD pool the start worked (about 11 to 13 minutes).
- After that: about 1 to 2 tokens/s decode; a 16k prompt returned HTTP 400 (the settings were off-spec: Qwen4 has no 16k step); the engine stopped four times in 10 minutes. Not usable on this host.
- On Unraid, raise `--shm-size=2g` to `8g` in the container's extra parameters for Qwen4.
