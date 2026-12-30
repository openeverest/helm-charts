# OpenEverest Helm Charts

> [!IMPORTANT]
> **This repository holds the Helm chart for OpenEverest v1 only.** The chart lives on the [`v1.x`](https://github.com/openeverest/helm-charts/tree/v1.x) branch. `main` holds no chart, only this repository's tooling.
>
> The chart for OpenEverest v2 lives in [openeverest/openeverest](https://github.com/openeverest/openeverest/tree/main/charts/openeverest). From 2.0.0 on, it is published to `oci://ghcr.io/openeverest/charts` and to the Helm repository `https://openeverest.io/openeverest`, not here.

This repository contains the official Helm charts for [OpenEverest](https://openeverest.io/) v1, the open-source cloud-native database platform. After v2 GA, v1 receives bug and security fixes for 6 months — see [RELEASE.md](https://github.com/openeverest/openeverest/blob/main/RELEASE.md).

## The published repository

`https://openeverest.github.io/helm-charts/` serves the v1 charts (`openeverest`, `everest-crds`, `everest-db-namespace`) and keeps the OpenEverest v2 previews it already has (2.0.0-dev.1 to 2.0.0-dev.4, 2.0.0-alpha.1 and 2.0.0-alpha.2). It gets no new v2 release: the release workflow refuses any version that isn't 1.x, and the Index Guard workflow fails if the index ever lists another chart at 2.x or later.

OpenEverest 2 isn't reached with `helm upgrade` from a v1 release: v1 installs move to v2 only through the v1-to-v2 migration. Every v2 entry in this index is a pre-release, so `helm upgrade` without `--devel` stays on 1.x.

For the v1 install and upgrade guides, see the [OpenEverest v1 documentation](https://openeverest.io/docs/current/).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Changes to the v1 chart target `v1.x`. Changes to the v2 chart go to [openeverest/openeverest](https://github.com/openeverest/openeverest).

## License

These Helm charts are licensed under the Apache License 2.0. See the [LICENSE](LICENSE) file for details.
