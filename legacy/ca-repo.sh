#!/bin/sh
# Writes the Community Applications repository (profile, licence, icon, template) into an empty folder.
#   sh legacy/ca-repo.sh <folder>
set -eu
here=$(cd "$(dirname "$0")" && pwd) out=$1
mkdir -p "$out/templates"
cp "$here/ca-repo/ca_profile.xml" "$here/ca-repo/README.md" "$here/unraid/icon.png" "$here/../LICENSE" "$out/"
new=https://raw.githubusercontent.com/Popoboxxo/unraid-templates/main
old=https://raw.githubusercontent.com/Popoboxxo/Strata/main/legacy/unraid
sed -e "s|$old/strata-legacy.xml|$new/templates/strata-legacy.xml|" -e "s|$old/icon.png|$new/icon.png|" \
  "$here/unraid/strata-legacy.xml" > "$out/templates/strata-legacy.xml"
