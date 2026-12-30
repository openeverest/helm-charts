HELM ?= helm

.PHONY: deps test
deps:
	$(HELM) dependency build ../everest
	$(HELM) dependency build .

test:
	HELM=$(HELM) bash test/render.sh
