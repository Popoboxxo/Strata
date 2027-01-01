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
| `glimmer/GSQ-RCO-IQ2_XS` | 16k | default | off | off | 1 | Downloads (12.6 GB), loads and serves. Speed and answer quality not measured yet. | [compose-glimmer.yaml](truenas/compose-glimmer.yaml) |
| `ornith/Q4_K_M` | 16k | default | off | off | 1 | First start failed, see below. Retry result not recorded. | [compose-ornith.yaml](truenas/compose-ornith.yaml) |

About the `ornith` failure:

- The first start said `This engine does not run Ornith yet`.
- A later manual `strata --families` check listed `qwen35moe`, so the engine can run it.
- Suspected, not proven: the check at start ran into its 60 s timeout.
- The report's `Cause: CPU instruction` line was wrong. It matches the AVX2 warning.

## Planned on TrueNAS (not tested)

| MODEL_CHOICE | CONTEXT | KV | DRAFTING | VISION | PARALLEL | Notes | Compose |
|---|---|---|---|---|---|---|---|
| `qwen4-35b-a3b/Compact` | 8k first, then 32k | default | off | off | 1 | There is no 16k step for Qwen4. Download about 23 GB. | [compose-qwen4.yaml](truenas/compose-qwen4.yaml) (8k) |
| `coder/IQ1_M` | 16k | default | off | off | 1 | Download about 58 GB. Probably slow on a small card. | [compose-coder.yaml](truenas/compose-coder.yaml) |
