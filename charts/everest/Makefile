HELM ?= helm
GO ?= go

# values to override
IMAGE_PREFIX ?= ghcr.io/openeverest
EVEREST_SERVER_IMAGE_NAME ?= openeverest
TELEMETRY ?= true
VERSION ?= 2.0.0-dev.2
CHART_VERSION ?= $(VERSION)
GH_PAGES_WORKTREE ?= /tmp/helm-gh-pages

.PHONY: prepare-chart
prepare-chart:
	CHART_FILES="Chart.yaml ./charts/everest-crds/Chart.yaml"; \
	for chart in $$CHART_FILES; do \
		yq eval -i '.version = "${CHART_VERSION}"' $$chart; \
		yq eval -i '.appVersion = "${VERSION}"' $$chart; \
	done
	yq eval -i '.server.image.repository = "$(IMAGE_PREFIX)/$(EVEREST_SERVER_IMAGE_NAME)"' values.yaml
	yq eval -i '.telemetry.enabled = $(TELEMETRY)' values.yaml
	yq eval -i '(.dependencies[] | select(.name == "everest-crds")).version = "${CHART_VERSION}"' Chart.yaml
	$(MAKE) annotate-chart UPGRADE_CHECK=$(UPGRADE_CHECK)
	$(MAKE) deps
	

# UPGRADE_CHECK=true also records the annotations in the everest-crds chart,
# whose upgrade check (templates/check-upgrade.tpl) then refuses an in-place
# upgrade from a release openeverest.io/upgradable-from doesn't list, and one
# that would leave extensions below openeverest.io/min-contract-version. Only a
# release sets it: `make release` does, and the release workflow passes it to
# `make release-dev` for a pre-release. Feature builds, which also run
# release-dev, are left unchecked.
UPGRADE_CHECK ?= false

.PHONY: annotate-chart
annotate-chart: ## Record the core release and the compatibility window of its CRDs in Chart.yaml annotations; with UPGRADE_CHECK=true, in the everest-crds chart's too.
	CHART_FILE=Chart.yaml \
	CRD_DIR=charts/everest-crds/templates \
	VERSION=$(VERSION) \
	bash scripts/annotate-chart.sh
	@if [ "$(UPGRADE_CHECK)" = "true" ]; then \
		CHART_FILE=charts/everest-crds/Chart.yaml \
		CRD_DIR=charts/everest-crds/templates \
		VERSION=$(VERSION) \
		bash scripts/annotate-chart.sh; \
	fi

# The check lives in its own Go module outside this chart: the chart's module
# is imported by OpenEverest, so it must not depend on OpenEverest itself.
.PHONY: check-bundled-compat
check-bundled-compat: ## Refuse a chart whose locked OCI dependencies are outside the compatibility window in its Chart.yaml annotations.
	$(GO) run -C $(abspath $(CURDIR)/../../tools/bundled-compat-check) . -chart $(CURDIR)

.PHONY: release-crds
release-crds:
	VERSION=$(VERSION) \
	$(MAKE) release -C charts/everest-crds
	$(MAKE) link-crds


.PHONY: release
release: UPGRADE_CHECK = true
release: release-crds
release: prepare-chart

.PHONY: release-dev
release-dev: EVEREST_SERVER_IMAGE_NAME := openeverest-dev
release-dev: TELEMETRY=false
release-dev: release-crds
release-dev: prepare-chart

.PHONY: publish
publish: check-bundled-compat
	git worktree remove --force $(GH_PAGES_WORKTREE) 2>/dev/null || true
	git worktree add $(GH_PAGES_WORKTREE) gh-pages
	$(HELM) package . -d $(GH_PAGES_WORKTREE)
	$(HELM) package ./charts/everest-crds -d $(GH_PAGES_WORKTREE)
	$(HELM) repo index $(GH_PAGES_WORKTREE) --merge $(GH_PAGES_WORKTREE)/index.yaml
	cd $(GH_PAGES_WORKTREE) && git add -A && git commit -m "Release chart v$(CHART_VERSION) (app v$(VERSION))" && git push origin gh-pages
	git worktree remove --force $(GH_PAGES_WORKTREE)

.PHONY: release-and-publish
release-and-publish: release publish

.PHONY: add-repos
add-repos:
	$(HELM) version
	$(HELM) repo add prometheus-community https://prometheus-community.github.io/helm-charts
	$(HELM) repo add vm https://victoriametrics.github.io/helm-charts
	$(HELM) repo add percona https://percona.github.io/percona-helm-charts/

.PHONY: deps
deps: add-repos
	$(HELM) dependency update .
	$(HELM) dependency update ./charts/pmm3

# Like 'deps' but uses the lock file without updating repo indices — fast when .tgz files are cached.
.PHONY: deps-build
deps-build: add-repos
	$(HELM) dependency build .
	$(HELM) dependency build ./charts/pmm3

.PHONY: docs-gen
docs-gen:
	docker run --rm -v "$(PWD)/:/helm-docs" -u $(shell id -u) jnorwood/helm-docs:v1.14.2

.PHONY: test
test:
	$(HELM) template test . --namespace everest-system
	$(HELM) template test . --namespace everest-system -f test/test-values.yaml

HELM_UNITTEST_VERSION ?= v1.0.3
HELM_PLUGINS_DIR ?= $(abspath $(CURDIR)/../../bin/helm-plugins)

.PHONY: test-unit
test-unit: helm-unittest ## Run the helm-unittest suites under test/ at the repository root.
	HELM_PLUGINS=$(HELM_PLUGINS_DIR) $(HELM) unittest $(abspath $(CURDIR)/../../test/upgrade-check)

.PHONY: helm-unittest
helm-unittest: ## Install the helm-unittest plugin into bin/helm-plugins at the repository root.
	@HELM_PLUGINS=$(HELM_PLUGINS_DIR) $(HELM) plugin list | grep -q '^unittest' || \
		HELM_PLUGINS=$(HELM_PLUGINS_DIR) $(HELM) plugin install https://github.com/helm-unittest/helm-unittest --version $(HELM_UNITTEST_VERSION)

# crds/ holds copies of the CRD templates rather than links to them: Helm
# applies crds/ without rendering it, so the copies leave out the lines whose
# value is a template, such as the openeverest.io/acknowledged-extensions
# annotation (charts/everest-crds/scripts/acknowledged-extensions.sh). Any other
# template syntax fails the target. OpenEverest's dev tooling runs
# `make link-crds` on the chart it embeds, so the target keeps its name.
.PHONY: link-crds
link-crds: ## Copy the CRD templates into crds/, without the lines whose value is a template.
	@mkdir -p crds
	@# Drop the CRDs that crds-gen no longer writes, and the links earlier versions made.
	@find crds -maxdepth 1 -name '*.yaml' \( -type f -o -type l \) -delete
	@for crd in charts/everest-crds/templates/*.yaml; do \
		grep -v '^ *[^ ]*: "{{.*}}"$$' "$$crd" > "crds/$$(basename "$$crd")" || exit 1; \
		echo "Copied $$crd → crds/"; \
	done
	@if grep -l '{{' crds/*.yaml; then \
		echo "error: the files above in crds/ carry template syntax, which Helm would apply unrendered" >&2; \
		exit 1; \
	fi

OPENEVEREST_REPO_URL ?= https://github.com/openeverest/openeverest
CRD_DIR ?= config/crd
# The openeverest branch, tag or commit that crds-gen, controller-manifests-gen
# and backupstorageclasses-gen sync from. main carries v2.
OPENEVEREST_CRD_VERSION ?= main
.PHONY: crds-gen
crds-gen:
	OPENEVEREST_REPO_URL=$(OPENEVEREST_REPO_URL) \
	CRD_DIR=$(CRD_DIR) \
	OPENEVEREST_CRD_VERSION=$(OPENEVEREST_CRD_VERSION) \
	VERSION=$(VERSION) \
	CRD_SUBCHART_DIR=$(PWD)/charts/everest-crds \
	$(MAKE) -C charts/everest-crds crds-gen

.PHONY: controller-manifests-gen
controller-manifests-gen: ## Sync controller RBAC manifests from the openeverest repo into Helm templates.
	OPENEVEREST_REPO_URL=$(OPENEVEREST_REPO_URL) \
	OPENEVEREST_VERSION=$(OPENEVEREST_CRD_VERSION) \
	OUTPUT_DIR=$(PWD)/templates/everest-controller \
	bash $(PWD)/scripts/sync-controller-rbac.sh

.PHONY: backupstorageclasses-gen
backupstorageclasses-gen: ## Sync the built-in BackupStorageClasses from the openeverest repo into Helm templates.
	OPENEVEREST_REPO_URL=$(OPENEVEREST_REPO_URL) \
	OPENEVEREST_VERSION=$(OPENEVEREST_CRD_VERSION) \
	OUTPUT_DIR=$(PWD)/templates/backupstorageclasses \
	bash $(PWD)/scripts/sync-backupstorageclasses.sh

.PHONY: prepare-pr
prepare-pr:
	$(MAKE) deps
	$(MAKE) docs-gen
	CRD_DIR=$(CRD_DIR) $(MAKE) crds-gen link-crds
	$(MAKE) controller-manifests-gen
	$(MAKE) backupstorageclasses-gen
