{{- /*
Refuses an in-place upgrade from an OpenEverest release that this one can't
upgrade (see everest-crds.upgradeCheck in _helpers.tpl), then one that would
leave installed extensions unsupported (see everest-crds.extensionCheck).
Users upgrade this chart first, and the openeverest chart's check-crd.yaml
refuses to upgrade until the CRDs match it, so this guards both charts, also
when the openeverest chart installs this one as its subchart.

The file name doesn't end in .yaml because the CRD sync and the release
scripts treat every templates/*.yaml as a CRD.
*/ -}}
{{- $check := dict "root" . "release" .Chart.AppVersion "annotations" .Chart.Annotations -}}
{{- include "everest-crds.upgradeCheck" $check -}}
{{- include "everest-crds.extensionCheck" $check -}}
