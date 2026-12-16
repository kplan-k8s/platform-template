# Changelog

Decisions about the reference platform, with their reasons; newest first. Versions are those of
the platforms' `kplan.yaml` (before 0.2.0: of `kplan.yaml` and `kcl.mod`). Each version follows the
schema and engine it names; what those changed is in their changelogs.

## 2026-12-16

- Platforms from layered directories (engine `docs/concepts/platform-layers.md`): the root's
  `kplan.yaml` is a base (toolchains, no version), `reference/` the platform, published as
  `ghcr.io/kplan-k8s/platforms/reference` from 0.2.0. One repository can hold the platforms of
  several clusters, each with its own version and engine where needed, without copying shared
  settings; a cluster that must stay on an older engine sets its own `toolchains` and drops them
  again later, without a repository of its own.
- Instances `import platform` and use `platform.settings`: the settings file's name no longer
  matters, so the same `main.k` works on every cluster. The settings are `reference/settings.k`.
- The Makefile is the platform's own, no longer the engine's `Makefile.module`: `check`, `build`,
  `push`, `version` and `release` work per platform (`P=<name>`), tags are `<name>/<version>`,
  `changed` and `check-changed` follow changes through the bases (`kplan platform affected`).
  It needs kplan 0.13.0. `make push` pushes with `kplan push`, with the Docker config's
  credentials, as kplan fetches.
- Test instances are per platform, `apps/<platform>/<instance>/`.
- The workflow publishes a tag `<name>/<version>`, and can be started by hand with an existing tag.

## 2026-12-13

- The Makefile keeps the schema dependency of `kcl.mod` in step with `kplan.yaml` (`make version`,
  `make release`) and `make check` fails if they differ, from the engine's `Makefile.module`.
- The workflow `publish.yml` publishes a version tag to `ghcr.io/<owner>/<name>` after
  `make check`, with kcl and kplan from the cmp image, as deployments use them.
- The Makefile needs kplan 0.12.0, the renamed kplan-cli (`KPLAN_CLI` defaults to `kplan`).
- Licence: MIT-0, copyright "The KPlan authors": the platform is a template, copied into
  private repositories and changed beyond recognition, which should need no licence text or
  notice. The core is Apache-2.0, the package library MPL-2.0.

## 2026-12-12

- 0.1.19: engine 0.1.25 (schema 0.1.18); `kplan.yaml` lists toolchains (`apiVersion:
  kplan.io/v1alpha2`), one for now, with the settings in the platform's directory (`path: .`):
  packages no longer have to name the platform's schema version, kplan-cli chooses the toolchain
  for each (design in the engine repository, `docs/concepts/schema-compatibility.md`). Needs
  kplan-cli 0.11.0, also in the Argo CD plugin's image. The settings stay written for schema
  0.1.17, which the engine renders.

- 0.1.18: schema 0.1.17, engine 0.1.24: `certificates`, the cert-manager issuer of
  `Certificate` data items, commented out in the reference settings (the reference platform
  assumes no particular issuer). Existing settings stay valid.

- 0.1.17: schema 0.1.16, engine 0.1.23: `authentication.endpoints` for handlers that log users
  in at the gateway without the provider's discovery document; the first such handler is
  Airlock Microgateway's (repository handler-airlock-microgateway), listed in docs/handlers.md
  rather than installed: the reference platform assumes no particular gateway.
- 0.1.16: schema 0.1.15, engine 0.1.22: logins at the gateway for applications without one of
  their own (`requireLogin`). They need a handler for `GatewayAuthentication`; the reference
  platform installs none yet, so such instances stay public. Settings are unchanged.

## 2026-12-11

- 0.1.15: schema 0.1.14, engine 0.1.21: several database servers per type, each with the
  `extensions` it provides (e.g. one PostgreSQL with pgvector, one without), and the resolve code
  `component-url`. Existing settings stay valid.
- 0.1.14: schema 0.1.13, engine 0.1.20: volumes are writable for the components' group without
  `volumeGid`, no service link variables in pods, the scopes code `scopes_space`. Settings are
  unchanged.

## 2026-12-10

- 0.1.13: the reference settings name the issuer with `authentication.issuer` and
  `{applicationId}`, the form that also fits providers like Authentik; the comment shows
  Authentik's form.

## 2026-11-13

- The test package `hello` names its only image `app`, as the package template does, so that
  packages made from the template differ from it as little as possible.

## 2026-11-06

- Probe timing: readiness every 10 s, liveness every 30 s (`livenessInterval`): liveness probes
  only restart containers, so they can be rarer. Profiles "fast" (5 s / 10 s, 2 failures),
  "relaxed" (30 s / 120 s) and "slow" (60 s / 300 s) for instances to choose.

## 2026-10-30

- Private registries: a mirror of the schema and the engine is named in `kplan.yaml`, so that the
  location travels with the published platform and service owners need no settings of their own.

## 2026-10-29

- Test instances are rendered with `kplan-cli run`, without lock files; test packages live in
  `apps/testpackages/`, sharing a `kcl.mod` without dependencies, so that kcl does not take the
  platform's `kcl.mod` as their root.

## 2026-10-27

- Test instances laid out like a service owner's repository: `apps/kplan.yaml` names the
  platform, each instance its package in a `kplan.yaml` of its own.

## 2026-10-25

- First version: the settings `prod`, moved from the engine's examples, with the operator
  documentation (settings, handlers) moved from the engine's guides. A template for platform
  operators, published as a module, so that package libraries and tutorials can render against
  it.
