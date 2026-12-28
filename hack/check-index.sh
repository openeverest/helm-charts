#!/usr/bin/env bash
# Fails if a Helm repository index lists a chart at 2.x or later that isn't
# one of the OpenEverest v2 previews already published here.
#
# This repository's index keeps v1 and those previews, and gets no new v2
# release: OpenEverest 2 is published by openeverest/openeverest to
# oci://ghcr.io/openeverest/charts and https://openeverest.io/openeverest.
# A 2.0.0 entry here would be picked by every v1 `helm upgrade` run without
# --version.
#
# Usage: hack/check-index.sh <index.yaml>
set -euo pipefail

index=${1:?usage: $0 <index.yaml>}

# <chart> <version>: the v2 entries the index may keep. Never add to this list.
frozen="
openeverest 2.0.0-dev.1
openeverest 2.0.0-dev.2
openeverest 2.0.0-dev.3
openeverest 2.0.0-dev.4
openeverest 2.0.0-alpha.1
openeverest 2.0.0-alpha.2
everest-crds 2.0.0-dev.1
everest-crds 2.0.0-dev.2
everest-crds 2.0.0-dev.3
everest-crds 2.0.0-dev.4
everest-crds 2.0.0-alpha.1
everest-crds 2.0.0-alpha.2
"

entries=$(yq '.entries | to_entries | .[] | .key as $name | .value[] | $name + " " + .version' "$index")
if [[ -z $entries ]]; then
  echo "::error::$index lists no chart: is it a Helm repository index?"
  exit 1
fi

status=0
while read -r name version; do
  major=${version#v}
  major=${major%%.*}
  if [[ $major =~ ^[0-9]+$ ]] && (( major < 2 )); then
    continue
  fi
  if ! grep -qxF "$name $version" <<<"$frozen"; then
    echo "::error::$index lists $name $version. This repository publishes no new chart at 2.x or later; OpenEverest 2 is published by openeverest/openeverest."
    status=1
  fi
done <<<"$entries"

if (( status == 0 )); then
  echo "$index: $(wc -l <<<"$entries" | tr -d ' ') entries, no chart at 2.x or later beyond the frozen previews."
fi
exit $status
