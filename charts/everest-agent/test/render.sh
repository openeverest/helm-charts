#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
helm="${HELM:-helm}"
rendered="$(mktemp)"
errors="$(mktemp)"
trap 'rm -f "$rendered" "$errors"' EXIT

args=(test . --namespace everest-system --include-crds
  --set core.agent.endpoint=https://agent.example.com
  --set core.plugin-hub.everestAPIURL=https://everest.example.com)

"$helm" template "${args[@]}" > "$rendered"
grep -q '^kind: CustomResourceDefinition$' "$rendered"
grep -q '^  name: everest-controller$' "$rendered"
grep -q '^      app.kubernetes.io/name: everest-agent$' "$rendered"
grep -q '^  name: test-plugin-hub$' "$rendered"
grep -q '^  name: test-core-agent-auth$' "$rendered"
grep -q '^  name: test-core-agent-tls$' "$rendered"
grep -q '^  token: ' "$rendered"
grep -q '^  ca.crt: ' "$rendered"
grep -q 'system:serviceaccount:everest-system:test-core-agent' "$rendered"
if grep -Eq '^  name: (everest-server|everest-accounts|everest-jwt|everest-settings|everest-admin)$' "$rendered"; then
  echo "Spoke unexpectedly includes hub-only resources" >&2
  exit 1
fi

"$helm" template "${args[@]}" \
  --set core.plugins.hub.enabled=false \
  --set core.plugin-hub.everestAPIURL= \
  --set core.agent.auth.existingSecret=custom-auth \
  --set core.agent.tls.existingSecret=custom-tls > "$rendered"
grep -q 'name: custom-auth' "$rendered"
grep -q 'secretName: custom-tls' "$rendered"
if grep -Eq '^  token: |^  name: test-plugin-hub$|^  name: test-core-agent-(auth|tls)$' "$rendered"; then
  echo "Existing Secrets or disabled Plugin Hub were ignored" >&2
  exit 1
fi

for invalid in \
  core.agent.endpoint=http://agent.example.com \
  core.controller.enabled=false \
  core.server.enabled=true \
  core.plugin-hub.everestAPIURL=; do
  if "$helm" template "${args[@]}" --set "$invalid" > /dev/null 2> "$errors"; then
    echo "Expected invalid configuration to fail: $invalid" >&2
    exit 1
  fi
  grep -Eq 'requires|must be' "$errors"
done

echo "Spoke render checks passed"
