# Changelog (template and legacy image)

Image versions are automatic: every publish creates the release `v<upstream>-legacy.N` and the image tag
`<upstream>-legacy.N`. This file records what we changed; the template's `<Date>` is the newest entry.

## 2026-12-30

- First public version of the template, marked as beta, with warnings.
- Context starts at 16k because 32k did not fit a 5 GB card. Choices: 8k, 16k, 32k, 48k, 64k, 128k, 256k.
- Diagnosis in the log and in `diagnosis.txt`: system report before the start, cause and engine log after a failure.
- Default host port is 8083 (8080 is often taken); inside the container it stays 8080.
- Field `Conversation memory` (KV): a smaller format fits a longer context.
- `strata-clean` in the container console lists and deletes downloaded models.
- One image for NVIDIA cards from Pascal (sm_61) to Blackwell; before it ran on Pascal only.
- Compose file for TrueNAS (`truenas/compose.yaml`).
- Template name is `strata-legacy`.
- Every publish gets a GitHub release and a fixed image tag.
- One dropdown for model and quantization; engines for Qwen, Qwen4, NemoChonk and DeepSeek.
