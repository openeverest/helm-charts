# OpenEverest agent / spoke installation

One Helm release installs the agent, core CRDs, core controllers and, by default,
Plugin Hub on a spoke cluster. It does **not** install another hub API server or
main UI. The chart reuses the core chart as a dependency.

This is experimental and depends on the multi-cluster agent and plugin-proxy
changes in OpenEverest. Until a matching release exists, set explicit image
repositories and the same feature-build tag for the agent and core controllers.
The new agent image is published by the core feature-build workflow as
`ghcr.io/openeverest/openeverest-agent-dev`.

## Install

Build the local chart dependencies:

```sh
helm dependency build charts/everest
helm dependency build charts/everest-agent
```

With the spoke's kubeconfig selected:

```sh
helm install everest-agent ./charts/everest-agent \
  --namespace everest-system --create-namespace \
  --set core.agent.endpoint=https://agent.example.com \
  --set core.agent.image.repository=ghcr.io/openeverest/openeverest-agent-dev \
  --set core.agent.image.tag=<feature-build-tag> \
  --set core.controller.image.repository=ghcr.io/openeverest/openeverest-dev \
  --set core.controller.image.tag=<feature-build-tag> \
  --set core.plugin-hub.everestAPIURL=https://everest.example.com
```

The agent Service defaults to ClusterIP. Arrange private routing or a TLS
passthrough ingress to `core.agent.endpoint`; use
`--set core.agent.service.type=LoadBalancer` when appropriate. For a dynamically
assigned address, reserve an address or configure a DNS name before installation:
the endpoint is required to generate a matching TLS certificate. The hub needs
network access to this endpoint. Self-registration does not create an outbound
tunnel.

Disable Plugin Hub with `--set core.plugins.hub.enabled=false`; the hub URL is
then unnecessary. When enabled, its backend calls the **hub** API using the user's
credentials. The remote plugin proxy must be supported by that hub. Individual
plugin Services stay private.

The agent reuses the core server's Kubernetes permissions, not `cluster-admin`.
Plugin Hub's optional one-click installer has separate `cluster-admin` privileges,
as in the main chart; disable them with
`--set core.plugin-hub.installer.enabled=false` for browse-only use.

## Credentials and registration

By default the chart generates a bearer token, private CA and TLS certificate.
An online Helm upgrade preserves those Secrets with `lookup`; an offline render
does not. For GitOps or externally managed credentials, set:

```yaml
core:
  agent:
    auth:
      existingSecret: agent-auth
    tls:
      existingSecret: agent-tls
```

Create these Secrets in the release namespace. The auth Secret needs a `token`
key. The TLS Secret needs `tls.crt` and `tls.key`, and should also contain `ca.crt`
for a privately trusted certificate. Do not put credentials in command-line
values. Never disable TLS verification.

Use the commands printed by `helm get notes everest-agent -n everest-system` to
retrieve the token and CA. In the hub, open **Settings > Clusters > Register
cluster**, and enter a cluster name, agent endpoint, token and CA PEM.

Enrollment and automatic registration are not implemented yet.

## Lifecycle

- Install this release once per spoke. Do not install alongside a full core
  release on the same Kubernetes cluster: core cluster-scoped resources have
  fixed names.
- Use tested, matching core/controller/agent versions. Providers must be
  compatible with the installed CRDs, not only the hub version.
- Helm does not upgrade CRDs from a chart's `crds/` directory. Upgrade the core
  CRDs separately before upgrading the release, following the core chart's
  existing CRD upgrade process.
- Generated agent certificates expire after one year. Manage renewal externally
  through `existingSecret`, or plan a coordinated certificate/CA rotation.
  Changing the endpoint also requires a certificate with matching SANs.
- After changing authentication or TLS Secrets, restart the agent Deployment;
  update the hub registration when the token or CA changes.
- Unregister in the hub separately. Helm uninstall does not remove the hub's
  connection or delete CRDs, but does remove the spoke controllers and agent.
  Do not uninstall a spoke that is still managing instances.
