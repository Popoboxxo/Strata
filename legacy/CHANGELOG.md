# Changelog

Newest first. Every publish creates the release `v<strata version>-legacy.N` and the image tag `<strata version>-legacy.N`.
The template shows the same list; its `<Date>` is the date of the newest entry.

## 0.2.46-legacy.7 (2027-01-02)
### New

- Pictures for Ornith, Qwen3.6, Qwen3.8-Flash-Next and Qwen4: the image now builds the `strata-vision` picture reader for the main engine and for the q4_lite shape (Qwen4), with the same AVX CPU floor and the same Pascal-to-Blackwell CUDA architectures as the engine. Set **Pictures** (`VISION`) to `cpu`; encoding runs on the processor (about 1 GB RAM, no graphics memory). A real picture on legacy hardware is not tested yet, and GPU encoding is not exposed in the template. The other shape models (NemoChonk, DeepSeek, Muse-Glimmer, hy4-flash) read pictures in their own engine.

### Changed

- Default model in the Unraid template is now `ornith/Q4_K_M`, the tested combination (was `qwen4-35b-a3b/Compact`)
- TrueNAS `compose-qwen4.yaml`: `shm_size: 8gb` (Qwen4 allocates a 3.7 GB page-locked tier)
- Glimmer on a card that is too small: the container log warns when part of the model runs on a CPU without AVX2/FMA/F16C (about 0.8 tokens/s), and `diagnosis.txt` keeps the engine line `hybrid CPU+GPU FFN active`
- Muse-Glimmer on AVX-only CPUs: the glimmer CPU files are now built with the AVX floor (upstream issue #13037), so the CPU share no longer runs the SSE4.2 baseline; upstream measured 1.6x on CPU picture encoding, text on the card is unchanged
- A failed start with too little video memory now names the lowest free video memory seen while the engine ran
- A warning about a missing AVX2 no longer makes the diagnosis claim `illegal instruction`

## 0.2.46-legacy.6 (2027-01-01)
### Fixed

- Changing the model on an existing install no longer stops the start; each further model gets its own saved settings, and the API key stays

## 0.2.46-legacy.5 (2026-12-31)
### New

- Muse-Glimmer 1.5 30B (`glimmer`), on NVIDIA cards from Volta / RTX 20 up; not tested on a graphics card yet

## 0.2.46-legacy.4 (2026-12-31)
### New

- One image for NVIDIA cards from Pascal (sm_61) to Blackwell; before it ran on Pascal only
- Compose file for TrueNAS (`truenas/compose.yaml`)
- Field "Strata legacy profile": pick a tested combination; first one is pascal-5gb-ornith
- Console commands listed in the template description
- A failed start now also shows the last lines of the start itself (the API key is masked)
- The report lists the engine versions and recognises a downloaded engine

### Changed

- Tested settings updated: 32k and 48k with `int8`
- The support link leads to the issues page

### Fixed

- Setting up a model no longer downloads a newer engine from upstream, which does not run on this hardware

## 0.2.46-legacy.3 (2026-12-30)
### New

- Field "Conversation memory": smaller formats fit a longer context
- Console command strata-clean lists and deletes downloaded models
- Setup, settings and troubleshooting explained in the template

### Changed

- Context choices sorted: 8k to 256k

## 0.2.46-legacy.2 (2026-12-30)
### New

- Diagnosis in the log and in diagnosis.txt when a start fails
- Experimental and own-risk warnings

### Changed

- Default port is 8083 (8080 is often taken)
- Context starts at 16k (32k does not fit a 5 GB card)

## 0.2.46-legacy.1 (2026-12-30)
### New

- First build for Pascal cards and CPUs without AVX2
