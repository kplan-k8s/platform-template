# Makefile for a custom KPlan module repository: a platform, handler or engine.
# From the KPlan engine's docs/templates/Makefile.module (see docs/guides/module-makefile.md).
# Targets of the kplan wrapper: check, build, push. For a platform, `make check` also checks the
# docs and renders the test instances in apps/ (section "Platform" at the end).

# Local settings of the kplan wrapper, if any; public defaults otherwise.
KPLAN_SETTINGS ?= $(firstword $(wildcard ../kplan-settings.mk ../../kplan-settings.mk))
-include $(patsubst %kplan-settings.mk,%kplan-local.mk,$(KPLAN_SETTINGS)) $(KPLAN_SETTINGS)
# OCI base `make push` publishes this module to: $(CUSTOM_OCI)/$(MODULE). Outside the wrapper,
# set it here, e.g. CUSTOM_OCI ?= registry.example.com/kplan (Harbor: <host>/<project>, Gitea's package
# registry: <host>/<owner>)
CUSTOM_OCI ?=

KCL      ?= kcl
BUILDDIR ?= build
# name of the module, from kcl.mod; its version, from kplan.yaml (make version and make release
# set kcl.mod's to it)
MODULE   ?= $(shell sed -n 's/^name *= *"\(.*\)"/\1/p' kcl.mod)
VERSION  ?= $(shell sed -n 's/^version: *//p' kplan.yaml)
# Directories published with the module: all at the top, except apps/ (the test instances),
# build/ and those holding a file DO_NOT_PUBLISH, e.g. settings not yet adapted to the schema
# version; its first line says why. Platform: not docs/ and scripts/ either.
DIRS     := $(filter-out apps build docs scripts,$(patsubst %/,%,$(wildcard */)))
HELD     := $(foreach d,$(DIRS),$(if $(wildcard $(d)/DO_NOT_PUBLISH),$(d)))
PUBDIRS  := $(filter-out $(HELD),$(DIRS))
# files and directories published with the module
FILES    ?= kcl.mod $(wildcard kplan.yaml *.k) $(PUBDIRS)

.PHONY: help check held build push clean version release

help:
	@echo "  check   lint the module, run its tests (*_test.k), check docs/ and render the test instances in apps/"
	@echo "  build   copy the files to publish to $(BUILDDIR)/ (not apps/, nor directories with DO_NOT_PUBLISH)"
	@echo "  push    push $(BUILDDIR)/ to oci://$(or $(CUSTOM_OCI),<CUSTOM_OCI>)/$(MODULE) (version $(VERSION))"
	@echo "  version raise the version in kplan.yaml by one tick (V=x.y.z: set it)"
	@echo "  release set kcl.mod to the version of kplan.yaml, commit, tag the commit and push; then make build push"

# Lints and tests what is published; held back directories are left out.
check: held
	@$(SCHEMA_CHECK)
	$(KCL) lint .
	@for d in $(PUBDIRS); do echo "$(KCL) lint $$d"; $(KCL) lint "$$d" || exit 1; done
	@if ls *_test.k >/dev/null 2>&1; then echo "$(KCL) test ."; $(KCL) test .; fi
	@for d in $(PUBDIRS); do \
		if [ -n "$$(find "$$d" -name '*_test.k' | head -n 1)" ]; then echo "$(KCL) test ./$$d/..."; $(KCL) test "./$$d/..." || exit 1; fi; \
	done

held:
	@for d in $(HELD); do \
		reason=$$(head -n 1 "$$d/DO_NOT_PUBLISH"); echo "not published: $$d$${reason:+: $$reason} (DO_NOT_PUBLISH)"; \
	done

# The published kcl.mod keeps its dependencies as they are: kplan writes the kcl.mod files
# of the modules it renders with, from the kplan.yaml files.
build: held
	rm -rf $(BUILDDIR)
	mkdir -p $(BUILDDIR)
	cp -R $(FILES) $(BUILDDIR)/
	touch $(BUILDDIR)/kcl.mod.lock
	@echo "Built $(MODULE) $(VERSION)"

# Pushes with kcl mod push: log in to the registry first, `kcl registry login <registry host>`.
push:
	@test -f $(BUILDDIR)/kcl.mod || { echo "nothing to push: run 'make build' first"; exit 1; }
	@test -n '$(CUSTOM_OCI)' || { echo "CUSTOM_OCI is not set: where to push $(MODULE)"; exit 1; }
	cd $(BUILDDIR) && $(KCL) mod push oci://$(CUSTOM_OCI)/$(MODULE)
	@echo "Pushed $(MODULE) $(VERSION) to oci://$(CUSTOM_OCI)/$(MODULE)"

clean:
	rm -rf $(BUILDDIR)

# kplan.yaml has the version; kcl.mod, published with it, gets the same.
SET_KCL_MOD_VERSION = sed -i.bak "s/^version *=.*/version = \"$(1)\"/" kcl.mod && rm kcl.mod.bak

# kcl.mod's schema dependency (for kcl lint and editors; kplan writes its own) follows kplan.yaml:
# the first schema version there, a handler's or a platform's first toolchain's. A dependency
# without a tag, e.g. a path, is left alone.
SCHEMA_SED = -e 's/^ *schema: *{ *version: *\([^ ,}]*\).*/\1/p' -e '/^ *schema: *$$/,/version:/s/^ *version: *//p'
SYNC_KCL_MOD_SCHEMA = s=$$(sed -n $(SCHEMA_SED) kplan.yaml | head -n 1); \
	if [ -n "$$s" ] && grep -q '^schema *= *{.*tag *=' kcl.mod; then \
		sed -i.bak "s/^\(schema *= *{.*tag *= *\"\)[^\"]*\"/\1$$s\"/" kcl.mod && rm kcl.mod.bak; fi
SCHEMA_CHECK = s=$$(sed -n $(SCHEMA_SED) kplan.yaml | head -n 1); \
	m=$$(sed -n 's/^schema *= *{.*tag *= *"\([^"]*\)".*/\1/p' kcl.mod); \
	[ -z "$$m" ] || [ "$$m" = "$$s" ] || { echo "kcl.mod names schema $$m, kplan.yaml $$s: 'make version' sets it, or edit kcl.mod"; exit 1; }

version:
	@old='$(VERSION)'; new='$(V)'; new=$${new:-$${old%.*}.$$(($${old##*.} + 1))}; \
	sed -i.bak "s/^version:.*/version: $$new/" kplan.yaml && rm kplan.yaml.bak; \
	$(call SET_KCL_MOD_VERSION,$$new); \
	$(SYNC_KCL_MOD_SCHEMA); \
	echo "New version: $$new"

release:
	@test -z "$$(git tag -l '$(VERSION)')" || { echo "tag $(VERSION) exists: raise the version with 'make version' first"; exit 1; }
	@$(call SET_KCL_MOD_VERSION,$(VERSION))
	@$(SYNC_KCL_MOD_SCHEMA)
	git diff --quiet HEAD -- kplan.yaml kcl.mod || git commit -m "New version: $(VERSION)" -- kplan.yaml kcl.mod
	git tag -a -m $(VERSION) $(VERSION)
	git push --follow-tags
	@echo "Released $(MODULE) $(VERSION); publish it with: make build push"

# --- Platform ------------------------------------------------------------------------------------

# kplan: the one built in the kplan wrapper's cli/, else the installed one.
KPLAN_CLI ?= $(firstword $(wildcard $(dir $(KPLAN_SETTINGS))cli/bin/kplan) kplan)
# the oldest kplan the targets work with
KPLAN_CLI_MIN := 0.12.0
# test instances: the directories in apps/ with a main.k
INSTANCES := $(patsubst %/main.k,%,$(wildcard apps/*/main.k))

.PHONY: docs-check instances kplan-version

check: docs-check instances

docs-check:
	python3 scripts/check_docs.py

# Renders every test instance with kplan run: from its spec, the platform from this checkout
# (a lock file is optional); oci modules from CUSTOM_OCI first, if set, e.g. unpublished engine
# builds pushed there.
instances: kplan-version
	@for d in $(INSTANCES); do \
		echo "$(KPLAN_CLI) run $$d"; $(KPLAN_CLI) run "$$d" $(if $(CUSTOM_OCI),--oci '$(CUSTOM_OCI)') >/dev/null || exit 1; \
	done

# Fails if kplan is older than KPLAN_CLI_MIN; development builds (no release number) pass.
kplan-version:
	@v=$$($(KPLAN_CLI) --version 2>/dev/null | sed -n 's/^kplan version v\{0,1\}\([0-9][0-9.]*\)$$/\1/p'); \
	[ -z "$$v" ] || printf '%s\n%s\n' '$(KPLAN_CLI_MIN)' "$$v" | sort -V -C || \
		{ echo "kplan $$v is too old: $(KPLAN_CLI_MIN) or newer is needed"; exit 1; }
