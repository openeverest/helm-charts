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

{{/*
everest-crds.extensionCheck fails the render when the cluster runs extensions
that the OpenEverest release of this chart no longer supports, unless they are
acknowledged. It takes the same dict as everest-crds.upgradeCheck, and names
every such extension in one message (see everest-crds.extensions).
*/}}
{{- define "everest-crds.extensionCheck" -}}
{{- $report := include "everest-crds.extensions" . | fromJson -}}
{{- with $report.refused -}}
  {{- $value := "acknowledgedExtensions" -}}
  {{- if contains "/charts/" $.root.Template.BasePath -}}
    {{- $value = printf "everest-crds.%s" $value -}}
  {{- end -}}
  {{- fail (printf "OpenEverest %s supports extensions built for OpenEverest %s or later, and this cluster runs extensions built for an older one: %s. Upgrade them to releases built for OpenEverest %s or later first. To upgrade OpenEverest anyway, add %s to %s." $.release $report.minimum (join ", " .) $report.minimum (join ", " $report.acknowledge) $value) -}}
{{- end -}}
{{- end -}}

{{/*
everest-crds.extensionNotes renders, for NOTES.txt, the extensions
everest-crds.extensionCheck couldn't check. It takes the same dict.
*/}}
{{- define "everest-crds.extensionNotes" -}}
{{- $report := include "everest-crds.extensions" . | fromJson -}}
{{- with $report.unchecked -}}
OpenEverest {{ $.release }} supports extensions built for OpenEverest {{ $report.minimum }} or later. These couldn't be checked:
{{- range . }}
  - {{ . }}.
{{- end }}
Upgrade any of them that was built for an older OpenEverest.
{{- end -}}
{{- end -}}

{{/*
everest-crds.extensions returns, as JSON, what everest-crds.extensionCheck and
everest-crds.extensionNotes report about the extensions in the cluster, given
the dict of everest-crds.upgradeCheck. It reads two of the annotations, which
annotate-chart records for a release (UPGRADE_CHECK=true):

  openeverest.io/min-contract-version  the oldest contract version the release
                                       serves: it supports extensions built
                                       for that OpenEverest or later. Without
                                       it nothing is checked;
  openeverest.io/contract-version      the contract version the release
                                       serves, the lower bound of an
                                       acknowledgement.

Only an upgrade is checked, when the cluster has core CRDs (see
everest-crds.upgradeCheck). The extensions are the Providers and
MonitoringClasses in the cluster, looked up only when it has their CRDs;
Plugins don't record the OpenEverest they were built for yet. Each one's
stamp, the contract version it was built against, is its
openeverest.io/contract-version annotation, which its chart writes, or for a
Provider without one, status.contractVersion, which the provider build that
last started writes.

It returns:

  minimum      the minimum;
  refused      "<Kind> <name> (<stamp>)" for every extension whose stamp is
               below the minimum by SemVer 2.0.0 precedence, unless it is
               acknowledged on this release. Like OpenEverest, it honours the
               entry for the extension's name in acknowledgedExtensions, and
               the openeverest.io/compatibility-acknowledged annotation its
               chart writes, while everest-crds.contract.acknowledgementHolds
               for the release;
  acknowledge  the acknowledgedExtensions entries that let them through;
  unchecked    the extensions without a stamp, or with one that isn't a SemVer
               2.0.0 version, which aren't refused.
*/}}
{{- define "everest-crds.extensions" -}}
{{- $annotations := .annotations | default dict -}}
{{- $minimum := index $annotations "openeverest.io/min-contract-version" | default "" | toString -}}
{{- $contract := index $annotations "openeverest.io/contract-version" | default "" | toString -}}
{{- $release := .release | default "" | toString -}}
{{- $refused := list -}}
{{- $acknowledge := list -}}
{{- $unchecked := list -}}
{{- $crds := list -}}
{{- if include "everest-crds.contract.valid" $minimum -}}
  {{- range (lookup "apiextensions.k8s.io/v1" "CustomResourceDefinition" "" "").items -}}
    {{- if and (hasKey (.metadata.labels | default dict) "everest.percona.com/crd") (hasSuffix ".openeverest.io" .spec.group) -}}
      {{- $crds = append $crds .metadata.name -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- if $crds -}}
  {{- $acks := include "everest-crds.contract.acknowledgedExtensions" (include "everest-crds.acknowledgedExtensions" .root) | fromJson -}}
  {{- $extensions := list -}}
  {{- if has "providers.core.openeverest.io" $crds -}}
    {{- range (lookup "core.openeverest.io/v1alpha1" "Provider" "" "").items -}}
      {{- $stamp := dig "metadata" "annotations" "openeverest.io/contract-version" "" . | default (dig "status" "contractVersion" "" .) -}}
      {{- $extensions = append $extensions (dict "kind" "Provider" "object" . "stamp" $stamp) -}}
    {{- end -}}
  {{- end -}}
  {{- if has "monitoringclasses.monitoring.openeverest.io" $crds -}}
    {{- range (lookup "monitoring.openeverest.io/v1alpha1" "MonitoringClass" "" "").items -}}
      {{- $extensions = append $extensions (dict "kind" "MonitoringClass" "object" . "stamp" (dig "metadata" "annotations" "openeverest.io/contract-version" "" .)) -}}
    {{- end -}}
  {{- end -}}
  {{- range $extensions -}}
    {{- $name := dig "metadata" "name" "" .object | toString -}}
    {{- $stamp := .stamp | toString -}}
    {{- if not $stamp -}}
      {{- $unchecked = append $unchecked (printf "%s %s does not declare the OpenEverest it was built for" .kind $name) -}}
    {{- else if not (include "everest-crds.contract.valid" $stamp) -}}
      {{- $unchecked = append $unchecked (printf "%s %s declares an invalid OpenEverest version %q" .kind $name $stamp) -}}
    {{- else if eq ((semver $stamp).Compare (semver $minimum)) -1 -}}
      {{- $own := dig "metadata" "annotations" "openeverest.io/compatibility-acknowledged" "" .object -}}
      {{- $listed := get $acks $name | default "" -}}
      {{- if not (or (include "everest-crds.contract.acknowledgementHolds" (dict "ack" $own "contractVersion" $contract "coreVersion" $release)) (include "everest-crds.contract.acknowledgementHolds" (dict "ack" $listed "contractVersion" $contract "coreVersion" $release))) -}}
        {{- $refused = append $refused (printf "%s %s (%s)" .kind $name $stamp) -}}
        {{- $acknowledge = append $acknowledge (printf "%s@%s" $name $release) | uniq -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- dict "minimum" $minimum "refused" $refused "acknowledge" $acknowledge "unchecked" $unchecked | toJson -}}
{{- end -}}

{{/*
everest-crds.acknowledgedExtensions returns acknowledgedExtensions, in the
values of the root context it is given, comma-separated as written: the
<name>@<release> entries of the extensions the user chose to run on an
OpenEverest that no longer supports them.
*/}}
{{- define "everest-crds.acknowledgedExtensions" -}}
{{- join "," (.Values.acknowledgedExtensions | default list) -}}
{{- end -}}

{{/*
everest-crds.acknowledgedExtensionsAnnotation renders acknowledgedExtensions,
comma-separated, as the value of the openeverest.io/acknowledged-extensions
annotation on every CRD of this chart, escaped for the double-quoted string
scripts/acknowledged-extensions.sh puts it in. Providers when they start, and
provider charts when they render, read it there and honour each entry while it
holds, as everest-crds.extensions does; a list that doesn't parse acknowledges
nothing.
*/}}
{{- define "everest-crds.acknowledgedExtensionsAnnotation" -}}
{{- include "everest-crds.acknowledgedExtensions" . | toJson | trimPrefix "\"" | trimSuffix "\"" -}}
{{- end -}}

{{/*
everest-crds.contract.acknowledgementHolds returns "true" when an
acknowledgement naming the OpenEverest release ack holds on an OpenEverest
that serves contractVersion and is the release coreVersion: while
contractVersion <= ack <= coreVersion, by SemVer 2.0.0 precedence, and never
when a value is not a SemVer 2.0.0 version. It lasts as long as the contract
the user accepted, through the patch releases that keep it, and an
acknowledgement of a later release does nothing until that release is
installed. A copy of openeverest.contract.acknowledgementHolds in
provider-sdk's chart files, as OpenEverest's contract.AcknowledgementHolds.
*/}}
{{- define "everest-crds.contract.acknowledgementHolds" -}}
{{- $ack := .ack | default "" | toString -}}
{{- $contract := .contractVersion | default "" | toString -}}
{{- $core := .coreVersion | default "" | toString -}}
{{- if and (include "everest-crds.contract.valid" $ack) (include "everest-crds.contract.valid" $contract) (include "everest-crds.contract.valid" $core) -}}
{{- if and (le ((semver $contract).Compare (semver $ack)) 0) (le ((semver $ack).Compare (semver $core)) 0) -}}
true
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
everest-crds.contract.acknowledgedExtensions parses comma-separated
<name>@<release> entries and returns, as JSON, the release each name is
acknowledged on. Spaces around entries, names and releases are ignored. An
entry without a name, a release that is not a SemVer 2.0.0 version or a name
listed twice makes the whole list acknowledge nothing: nobody should guess
which part of it the admin meant. A copy of
openeverest.contract.acknowledgedExtensions in provider-sdk's chart files, as
OpenEverest's contract.ParseAcknowledgedExtensions.
*/}}
{{- define "everest-crds.contract.acknowledgedExtensions" -}}
{{- $acks := dict -}}
{{- $ok := true -}}
{{- $v := . | default "" | toString -}}
{{- if trim $v -}}
  {{- range splitList "," $v -}}
    {{- $parts := splitList "@" . -}}
    {{- $name := trim (first $parts) -}}
    {{- $release := trim (join "@" (rest $parts)) -}}
    {{- if or (lt (len $parts) 2) (not $name) (not (include "everest-crds.contract.valid" $release)) (hasKey $acks $name) -}}
      {{- $ok = false -}}
    {{- else -}}
      {{- $_ := set $acks $name $release -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- if $ok -}}
{{- $acks | toJson -}}
{{- else -}}
{}
{{- end -}}
{{- end -}}

{{/*
everest-crds.contract.valid returns "true" when its argument is a SemVer 2.0.0
version: MAJOR.MINOR.PATCH, optional pre-release and build metadata, no "v"
prefix, no short forms, no leading zeros. Helm's semver accepts all of those,
so only versions this accepts are passed to it. A copy of
openeverest.contract.valid in provider-sdk's chart files.
*/}}
{{- define "everest-crds.contract.valid" -}}
{{- if and (kindIs "string" .) (regexMatch "^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)(-(0|[1-9][0-9]*|[0-9]*[a-zA-Z-][0-9a-zA-Z-]*)([.](0|[1-9][0-9]*|[0-9]*[a-zA-Z-][0-9a-zA-Z-]*))*)?([+][0-9a-zA-Z-]+([.][0-9a-zA-Z-]+)*)?$" .) -}}
true
{{- end -}}
{{- end -}}
