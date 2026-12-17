VERSION ?= 0.0.0
# The core release these CRDs belong to. templates/check-crd.yaml in the parent
# chart compares it with the chart's appVersion on upgrade.
VERSION_LABEL := openeverest.io/version
.PHONY: release
release:
	@if [ -z "$(VERSION)" ]; then \
		echo "Error: VERSION is not set."; \
		exit 1; \
	fi
	@for crd in templates/*.yaml; do \
		yq eval '.metadata.labels["$(VERSION_LABEL)"] = "$(VERSION)"' $$crd -i; \
	done

OPENEVEREST_REPO_URL ?= https://github.com/openeverest/openeverest
CRD_DIR ?= config/crd
# The openeverest branch, tag or commit to sync the CRDs from. main carries v2.
OPENEVEREST_CRD_VERSION ?= main
CRD_SUBCHART_DIR ?= $(PWD)
.PHONY: crds-gen
crds-gen:
	@# Start empty, so that a CRD openeverest no longer builds is dropped, not
	@# shipped stale.
	@rm -f templates/*.yaml
	@crd_tmp_file="crd.tmp.yaml"; \
	docker run --rm \
		-v "$(CRD_SUBCHART_DIR)":/workspace \
		-w /workspace \
		registry.k8s.io/kustomize/kustomize:v5.7.0 \
		build $(OPENEVEREST_REPO_URL)/$(CRD_DIR)?ref=$(OPENEVEREST_CRD_VERSION) > $(CRD_SUBCHART_DIR)/$$crd_tmp_file --output templates;

	@bash $(CRD_SUBCHART_DIR)/scripts/labels.sh templates "everest.percona.com/crd=true,$(VERSION_LABEL)=$(VERSION)";
	@bash $(CRD_SUBCHART_DIR)/scripts/acknowledged-extensions.sh templates
