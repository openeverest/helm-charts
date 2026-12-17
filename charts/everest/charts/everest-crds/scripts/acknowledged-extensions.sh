#!/bin/bash
# acknowledged-extensions.sh
#
# Adds the openeverest.io/acknowledged-extensions annotation to every CRD in a
# directory. Its value is a template that renders the chart's
# acknowledgedExtensions value (see everest-crds.acknowledgedExtensionsAnnotation
# in templates/_helpers.tpl), in a double-quoted string so that the CRD stays
# valid YAML for the scripts that edit it with yq. crds-gen runs it on the
# CRDs it syncs, and running it again changes nothing.
#
# Helm applies the files in the openeverest chart's crds/ without rendering
# them, so `make link-crds` leaves this line out of the copies it writes there.
#
# Usage:
#   ./scripts/acknowledged-extensions.sh templates

set -euo pipefail

DIR="${1:?Usage: $0 <directory>}"

KEY="openeverest.io/acknowledged-extensions"
VALUE='{{ include `everest-crds.acknowledgedExtensionsAnnotation` . }}'

shopt -s nullglob
for file in "${DIR}"/*.yaml; do
  echo "Annotating ${file}"
  K="${KEY}" V="${VALUE}" yq eval -i '.metadata.annotations[strenv(K)] = (strenv(V) | . style="double")' "${file}"
done
