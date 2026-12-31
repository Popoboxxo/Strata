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
