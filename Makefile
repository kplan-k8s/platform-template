# Makefile for a KPlan platform repository: one or more platforms from layered directories.
# SPDX-License-Identifier: MIT-0 (copy and change it freely, no notice needed)
# A platform is a directory whose kplan.yaml has a version (reference/); the directories above it
# with a kplan.yaml and no version are its bases (this one). `kplan platform build` merges them;
# each platform is published on its own, as <registry>/platforms/<name>:<version>, and tagged
# <name>/<version>. Test instances: apps/<platform>/<instance>/. Targets of the kplan wrapper:
# check, build, push.

# Local settings of the kplan wrapper, if any; public defaults otherwise.
KPLAN_SETTINGS ?= $(firstword $(wildcard ../kplan-settings.mk ../../kplan-settings.mk))
-include $(patsubst %kplan-settings.mk,%kplan-local.mk,$(KPLAN_SETTINGS)) $(KPLAN_SETTINGS)
# OCI base of your KPlan modules, e.g. CUSTOM_OCI ?= registry.example.com/kplan (Harbor:
# <host>/<project>, Gitea's package registry: <host>/<owner>). Outside the wrapper, set it here.
CUSTOM_OCI ?=
# OCI base `make push` pushes platforms to: $(PLATFORM_OCI)/<name>
PLATFORM_OCI ?= $(if $(CUSTOM_OCI),$(patsubst %/,%,$(patsubst oci://%,%,$(CUSTOM_OCI)))/platforms)

KCL       ?= kcl
# kplan: the one built in the kplan wrapper's cli/, else the installed one.
KPLAN_CLI ?= $(firstword $(wildcard $(dir $(KPLAN_SETTINGS))cli/bin/kplan) kplan)
# the oldest kplan the targets work with (kplan platform)
KPLAN_CLI_MIN := 0.13.0
BUILDDIR  ?= build

# the platform to work on: P=<name> or P=<directory>; all without (check, build, push)
P ?=
# shell: the platforms, one "name version directory" per line, and those P selects
LIST     = $(KPLAN_CLI) platform list
SELECTED = $(LIST) | while read -r name version dir; do \
		[ -z '$(P)' ] || [ "$$name" = '$(P)' ] || [ "$$dir" = '$(patsubst %/,%,$(P))' ] || continue; \
		echo "$$name $$version $$dir"; done
# fails unless P names exactly one platform; sets name, version and dir
NEED_P   = test -n '$(P)' || { echo "P=<name> of a platform is missing: $$($(LIST) | cut -d' ' -f1 | tr '\n' ' ')"; exit 1; }; \
	set -- $$($(SELECTED)); \
	[ $$\# = 3 ] || { echo "P=$(P) is no platform: $$($(LIST) | cut -d' ' -f1 | tr '\n' ' ')"; exit 1; }; \
	name=$$1 version=$$2 dir=$$3

# fails if P names no platform
VALID_P  = [ -z '$(P)' ] || [ -n "$$($(SELECTED))" ] || { echo "P=$(P) is no platform: $$($(LIST) | cut -d' ' -f1 | tr '\n' ' ')"; exit 1; }

# test instances: apps/<platform>/<instance>/ with a main.k
INSTANCES := $(patsubst %/main.k,%,$(wildcard apps/*/*/main.k))

.PHONY: help check check-changed platforms lint instances docs-check build push publish \
	version release changed clean kplan-version

help:
	@echo "  check   [P=<name>]           check the platforms: names, kcl.mod, lint, docs, render their test instances in apps/"
	@echo "  check-changed BASE=<ref>     check only the platforms changed since BASE (all if a shared file changed): for pull requests"
	@echo "  build   [P=<name>]           merge each platform with its bases into $(BUILDDIR)/<name> (kplan platform build)"
	@echo "  push    [P=<name>]           push $(BUILDDIR)/<name> to $(or $(PLATFORM_OCI),<CUSTOM_OCI>/platforms)/<name>"
	@echo "  version P=<name> [V=x.y.z]   raise the platform's version by one tick, or set it"
	@echo "  release P=<name>             commit the version, tag it <name>/<version> and push: the workflow publishes it"
	@echo "  changed BASE=<ref>           list the platforms changed since BASE, also through their bases"
	@echo "platforms:"; $(LIST) | sed 's/^/  /'

check: kplan-version platforms lint docs-check instances

# Validates the platforms' names (kplan platform list) and that kcl.mod names the base's schema.
platforms: kplan-version
	@$(LIST) >/dev/null
	@$(SCHEMA_CHECK)

# Lints each platform as it is published: merged, with the dependencies of kcl.mod (the schema).
lint: kplan-version
	@$(VALID_P)
	@$(SELECTED) | while read -r name version dir; do \
		out='$(BUILDDIR)/.lint/'"$$name"; rm -rf "$$out"; \
		$(KPLAN_CLI) platform build "$$dir" "$$out" >/dev/null && cp kcl.mod "$$out/kcl.mod" && \
		echo "$(KCL) lint $$dir (merged)" && $(KCL) lint "$$out" || exit 1; \
	done

docs-check:
	python3 scripts/check_docs.py

# Renders the test instances with kplan run, from their spec (a lock file is optional): the
# platform from this checkout, merged; oci modules from CUSTOM_OCI first, if set, e.g.
# unpublished engine builds pushed there. With P, only that platform's (apps/<name>/).
instances: kplan-version
	@$(VALID_P)
	@names=$$($(SELECTED) | cut -d' ' -f1); \
	for i in $(INSTANCES); do \
		p=$${i#apps/}; p=$${p%%/*}; \
		if [ -n '$(P)' ] && ! printf '%s\n' $$names | grep -qx "$$p"; then continue; fi; \
		echo "$(KPLAN_CLI) run $$i"; $(KPLAN_CLI) run "$$i" $(if $(CUSTOM_OCI),--oci '$(CUSTOM_OCI)') >/dev/null || exit 1; \
	done

# For pull requests: checks only what a change since BASE (a git ref) touches. A file a
# platform's build takes (kplan platform affected), or in apps/<platform>/, checks that
# platform; documentation (*.md, docs/, LICENSE) nothing; any other file (kcl.mod, the
# Makefile, the workflows, apps/testpackages/, ...) checks all of them.
check-changed: kplan-version
	@test -n '$(BASE)' || { echo "BASE=<git ref> is missing"; exit 1; }
	@files=$$(git diff --name-only '$(BASE)...HEAD') || exit 1; \
	all=; names=; \
	for f in $$files; do \
		case "$$f" in \
			*.md|LICENSE|docs/*) continue;; \
			apps/testpackages/*) ;; \
			apps/*/*) p=$${f#apps/}; names="$$names $${p%%/*}"; continue;; \
		esac; \
		a=$$($(KPLAN_CLI) platform affected "$$f") || exit 1; \
		if [ -n "$$a" ]; then names="$$names $$a"; else echo "$$f: not part of a platform, checking all"; all=1; break; fi; \
	done; \
	known=$$($(LIST) | cut -d' ' -f1); \
	if [ -n "$$all" ]; then $(MAKE) --no-print-directory check; \
	else \
		$(MAKE) --no-print-directory platforms docs-check || exit 1; \
		for n in $$(printf '%s\n' $$names | sort -u); do \
			printf '%s\n' $$known | grep -qx "$$n" || continue; \
			echo "== $$n"; $(MAKE) --no-print-directory lint instances P="$$n" || exit 1; \
		done; \
	fi

# Merges each platform with its bases into $(BUILDDIR)/<name>, ready to push.
build: kplan-version
	@$(VALID_P)
	@$(SELECTED) | while read -r name version dir; do \
		rm -rf '$(BUILDDIR)/'"$$name" && $(KPLAN_CLI) platform build "$$dir" '$(BUILDDIR)/'"$$name" || exit 1; \
	done

# Pushes with kplan push (credentials from the Docker config file, as kplan fetches).
push: kplan-version
	@test -n '$(PLATFORM_OCI)' || { echo "CUSTOM_OCI (or PLATFORM_OCI) is not set: where to push the platforms"; exit 1; }
	@$(VALID_P)
	@$(SELECTED) | while read -r name version dir; do \
		test -f '$(BUILDDIR)/'"$$name/kplan.yaml" || { echo "$$name: nothing to push: run 'make build' first"; exit 1; }; \
		$(KPLAN_CLI) push '$(BUILDDIR)/'"$$name" '$(PLATFORM_OCI)/'"$$name" || exit 1; \
	done

# For the workflows: builds platform P and pushes it to REGISTRY/<name>.
publish: kplan-version
	@$(NEED_P); \
	test -n '$(REGISTRY)' || { echo "REGISTRY=<base> is missing: where to publish $$name"; exit 1; }; \
	rm -rf '$(BUILDDIR)/'"$$name" && $(KPLAN_CLI) platform build "$$dir" '$(BUILDDIR)/'"$$name" && \
	$(KPLAN_CLI) push '$(BUILDDIR)/'"$$name" '$(REGISTRY)/'"$$name"

# The platforms changed since BASE (a git ref), also through their bases: those that need a new
# version before the change is published with them.
changed: kplan-version
	@test -n '$(BASE)' || { echo "BASE=<git ref> is missing"; exit 1; }
	@git diff --name-only '$(BASE)...HEAD' | $(KPLAN_CLI) platform affected

clean:
	rm -rf $(BUILDDIR)

# kcl.mod (for kcl lint and editors; kplan writes the published one) names the schema the base's
# first toolchain names. A dependency without a tag, e.g. a path, is left alone.
SCHEMA_SED = -e 's/^ *schema: *{ *version: *\([^ ,}]*\).*/\1/p' -e '/^ *schema: *$$/,/version:/s/^ *version: *//p'
SYNC_KCL_MOD_SCHEMA = s=$$(sed -n $(SCHEMA_SED) kplan.yaml | head -n 1); \
	if [ -n "$$s" ] && grep -q '^schema *= *{.*tag *=' kcl.mod; then \
		sed -i.bak "s/^\(schema *= *{.*tag *= *\"\)[^\"]*\"/\1$$s\"/" kcl.mod && rm kcl.mod.bak; fi
SCHEMA_CHECK = s=$$(sed -n $(SCHEMA_SED) kplan.yaml | head -n 1); \
	m=$$(sed -n 's/^schema *= *{.*tag *= *"\([^"]*\)".*/\1/p' kcl.mod); \
	[ -z "$$m" ] || [ -z "$$s" ] || [ "$$m" = "$$s" ] || { echo "kcl.mod names schema $$m, kplan.yaml $$s: 'make version' sets it, or edit kcl.mod"; exit 1; }

# Raises the version of platform P by one tick (0.1.0 to 0.1.1), or sets it to V.
version: kplan-version
	@$(NEED_P); \
	new='$(V)'; new=$${new:-$${version%.*}.$$(($${version##*.} + 1))}; \
	sed -i.bak "s/^version:.*/version: $$new/" "$$dir/kplan.yaml" && rm "$$dir/kplan.yaml.bak"; \
	$(SYNC_KCL_MOD_SCHEMA); \
	echo "$$name: version $$new"

# Commits the version of platform P, tags the commit <name>/<version> and pushes both: the tag
# starts the workflow publishing the platform.
release: kplan-version
	@$(NEED_P); \
	if git rev-parse -q --verify "refs/tags/$$name/$$version" >/dev/null; then \
		echo "tag $$name/$$version exists: set a new version with 'make version P=$$name' first"; exit 1; fi; \
	$(SYNC_KCL_MOD_SCHEMA); \
	{ git diff --quiet HEAD -- "$$dir/kplan.yaml" kcl.mod || git commit -m "$$name $$version" -- "$$dir/kplan.yaml" kcl.mod; } && \
	git tag -a -m "$$name $$version" "$$name/$$version" && \
	git push --follow-tags && \
	echo "Released $$name $$version: the repository's workflow publishes it (or: make build push P=$$name)"

# Fails if kplan is older than KPLAN_CLI_MIN; development builds (no release number) pass.
kplan-version:
	@v=$$($(KPLAN_CLI) --version 2>/dev/null | sed -n 's/^kplan version v\{0,1\}\([0-9][0-9.]*\)$$/\1/p'); \
	[ -z "$$v" ] || printf '%s\n%s\n' '$(KPLAN_CLI_MIN)' "$$v" | sort -V -C || \
		{ echo "kplan $$v is too old: $(KPLAN_CLI_MIN) or newer is needed"; exit 1; }
