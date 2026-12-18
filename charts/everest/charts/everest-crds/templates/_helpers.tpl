{{/*
everest-crds.upgradeCheck fails the render when the cluster runs an
OpenEverest release that this one can't upgrade in place. It takes a dict of:

  root         the root context;
  release      the OpenEverest release of the chart, its appVersion;
  annotations  the chart's annotations. openeverest.io/upgradable-from, which
               annotate-chart copies from the CRDs for a release
               (UPGRADE_CHECK=true), lists the releases this one upgrades in
               place, comma-separated; empty, the release needs a fresh
               install. Without it, as in the charts built from main and in
               feature builds, nothing is checked.

The installed release is the openeverest.io/version label of each core CRD in
the cluster, a CRD of an openeverest.io group with the everest.percona.com/crd
label, or its everest.percona.com/version label, the only one the CRDs of
2.0.0-alpha.1 carry. The check passes when there are none, as on a fresh
install or a render without a cluster (helm template, Argo CD), for the
release of the chart, for a listed release, and for the release
upgrade.acknowledgeUnsupportedFrom names. It fails before anything is applied,
so a refused upgrade leaves no failed release behind.
*/}}
{{- define "everest-crds.upgradeCheck" -}}
{{- $release := .release -}}
{{- $declared := false -}}
{{- $upgradableFrom := list -}}
{{- range $key, $value := .annotations -}}
  {{- if eq $key "openeverest.io/upgradable-from" -}}
    {{- $declared = true -}}
    {{- range splitList "," $value -}}
      {{- if trim . -}}
        {{- $upgradableFrom = append $upgradableFrom (trim .) -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- if $declared -}}
  {{- $acknowledged := (.root.Values.upgrade | default dict).acknowledgeUnsupportedFrom | default "" -}}
  {{- $refused := list -}}
  {{- range (lookup "apiextensions.k8s.io/v1" "CustomResourceDefinition" "" "").items -}}
    {{- $labels := .metadata.labels | default dict -}}
    {{- if and (hasKey $labels "everest.percona.com/crd") (hasSuffix ".openeverest.io" .spec.group) -}}
      {{- $installed := get $labels "openeverest.io/version" | default (get $labels "everest.percona.com/version") -}}
      {{- if and $installed (ne $installed $release) (not (has $installed $upgradableFrom)) (ne $installed $acknowledged) -}}
        {{- $refused = append $refused $installed | uniq -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
  {{- if $refused -}}
    {{- $value := "upgrade.acknowledgeUnsupportedFrom" -}}
    {{- if contains "/charts/" .root.Template.BasePath -}}
      {{- $value = printf "everest-crds.%s" $value -}}
    {{- end -}}
    {{- $anyway := printf "To try the upgrade anyway, set %s=%s." $value (first $refused) -}}
    {{- if $upgradableFrom -}}
      {{- fail (printf "OpenEverest %s upgrades in place only from %s, and this cluster runs OpenEverest %s: upgrade to one of those releases first. %s" $release (join ", " $upgradableFrom) (join ", " $refused) $anyway) -}}
    {{- else -}}
      {{- fail (printf "OpenEverest %s needs a fresh install: it can't upgrade OpenEverest %s in place. Back up your databases, uninstall OpenEverest and its CRDs, then install %s. %s" $release (join ", " $refused) $release $anyway) -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- end -}}
