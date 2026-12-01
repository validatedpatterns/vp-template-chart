# https://hub.docker.com/r/helmunittest/helm-unittest/tags/
HELM_UNITTEST_REPO ?= docker.io/helmunittest/helm-unittest
HELM_UNITTEST_IMAGE ?= $(HELM_UNITTEST_REPO):4.2.0-1.1.1
HELM_DOCS_IMAGE ?= docker.io/jnorwood/helm-docs:latest

# Resolve the tag with the latest helm version for a given major version,
# breaking ties on plugin version. Requires skopeo and jq.
define find_latest_tag
$(shell skopeo list-tags docker://$(HELM_UNITTEST_REPO) | \
  jq -r '.Tags[]' | \
  grep -E '^$(1)\.[0-9]+\.[0-9]+-[0-9]+\.[0-9]+\.[0-9]+$$' | \
  awk -F'[-.]' '{printf "%03d%03d%03d %03d%03d%03d %s\n", $$1,$$2,$$3, $$4,$$5,$$6, $$0}' | \
  sort | tail -1 | awk '{print $$3}')
endef

PWD=$(shell pwd)
MYNAME=$(shell id -n -u)
MYUID=$(shell id -u)
MYGID=$(shell id -g)
PODMAN_ARGS := --security-opt label=disable --net=host --rm --passwd-entry "$(MYNAME):x:$(MYUID):$(MYGID)::/apps:/bin/bash" --user $(MYUID):$(MYGID) --userns keep-id:uid=$(MYUID),gid=$(MYGID)
##@ Common Tasks

.PHONY: help
help: ## This help message
	@echo "Pattern: $(NAME)"
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^(\s|[a-zA-Z_0-9-])+:.*?##/ { printf "  \033[36m%-35s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

.PHONY: helm-lint
helm-lint: ## Runs helm lint against the chart
	helm lint .

.PHONY: helm-unittest
helm-unittest: ## Runs the helm unit tests with a single image
	podman run $(PODMAN_ARGS) -v $(PWD):/apps:rw $(HELM_UNITTEST_IMAGE) .

.PHONY: helm-unittest-all
helm-unittest-all: ## Runs the helm unit tests against helm-3, helm-4 and latest
	@for tag in $(call find_latest_tag,3) $(call find_latest_tag,4) latest; do \
		echo "=== Testing with $(HELM_UNITTEST_REPO):$${tag} ==="; \
		podman run $(PODMAN_ARGS) -v $(PWD):/apps:rw $(HELM_UNITTEST_REPO):$${tag} . ; \
	done

.PHONY: helm-docs
helm-docs: ## Generates README.md from values.yaml
	# First make sure all values.yaml entries are documented. This can only be enabled once
	# https://www.github.com/norwoodj/helm-docs/issues/228 is fixed
	# podman run $(PODMAN_ARGS) -v $(PWD):/helm-docs:rw $(HELM_DOCS_IMAGE) -x
	# Then render the README.md file
	podman run $(PODMAN_ARGS) -v $(PWD):/helm-docs:rw $(HELM_DOCS_IMAGE)

.PHONY: test
test: helm-lint helm-unittest-all ## Runs helm lint and unit tests

.PHONY: super-linter
super-linter: ## Runs super linter locally
	rm -rf .mypy_cache
	podman run -e RUN_LOCAL=true -e USE_FIND_ALGORITHM=true	\
					-e VALIDATE_BIOME_FORMAT=false \
					-v $(PWD):/tmp/lint:rw,z \
					-w /tmp/lint \
					ghcr.io/super-linter/super-linter:slim-v8
