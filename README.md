# KPlan platform

A KPlan platform: the settings applications get on a Kubernetes cluster (gateways, storage
classes, CPU and memory per size class, secret stores, databases, security levels, ...), and the
choice of engine, schema version and custom resource handlers. Packages describe applications
once, for every platform; the engine combines a package, an instance's configuration and the
platform's settings into Kubernetes manifests.

This repository is two things:

- **a reference platform** with example values (`example.com`), published as
  `ghcr.io/kplan-k8s/platforms/reference`. The tutorials use it; it renders, but does not fit any
  real cluster.
- **a template for platform operators**: copy it into your organisation's (private) repository
  and replace the values with your platform's.

## Layout

```text
kplan.yaml       the base of the platforms below: toolchains (engine, settings' schema version,
                 handlers, settings directory), no version
kcl.mod          for kcl lint and your editor: the schema
reference/       the platform "reference": kplan.yaml (its version), settings.k (its settings)
Makefile         check, build and publish, per platform
apps/            test instances, not published: apps/<platform>/kplan.yaml names the platform
                 from this checkout, apps/<platform>/<instance>/ an instance with its package
docs/            settings.md (every setting), handlers.md (custom resource handlers)
```

A platform is a directory whose `kplan.yaml` has a version; the directories above it are its
bases. `kplan platform build` merges a platform with its bases, and each platform is published on
its own: keep one per cluster or environment, sharing the base
([several platforms](docs/settings.md#several-platforms)). Instances import the merged settings
as `platform` and pass them to their package:

```kcl
import packages.hello as pkg
import platform

pkg.pkg( pkg.HelloConfig {}, platform.settings )
```

## Your own platform

Prerequisites: [KCL](https://www.kcl-lang.io/docs/user_docs/getting-started/install) 0.13,
[kplan](https://github.com/kplan-k8s/cli#install), a registry you may publish to.

1. Copy this repository. With the [kplan wrapper](https://github.com/kplan-k8s/kplan), keep it as
   `platform-template/` and list it in `LEAK_EXEMPT` (it holds your organisation's values), or name it
   `platform-<name>/`.
2. Rename `reference/` after your cluster, e.g. `prod/`, and start with `version: 0.1.0` in its
   `kplan.yaml`. The directory's name is the platform's name, published as
   `<CUSTOM_OCI>/platforms/<name>`; `name:` in its `kplan.yaml` sets another. Rename
   `apps/reference/` likewise, and the path in its `kplan.yaml`.
3. Set the values in its `settings.k`, see [settings](docs/settings.md); add a directory per
   further cluster or environment, with a `kplan.yaml` and test instances of its own. Check the
   [prerequisites in the cluster](docs/settings.md#prerequisites-in-the-cluster).
4. Choose engine and schema versions in the base's `kplan.yaml`, and [handlers](docs/handlers.md)
   if you need them; a platform that has to differ, e.g. stay on an older engine, sets
   `toolchains` in its own `kplan.yaml`. A toolchain renders every package written for a schema version its engine's
   schema is compatible with, so one is usually enough; after a schema release that breaks
   compatibility, add a toolchain with the new engine and its settings (`path`: their
   directory) and keep the old one while packages written for the older schema are in use.
   kplan chooses the toolchain with the newest fitting engine for each package
   ([kplan: platforms and toolchains](https://github.com/kplan-k8s/cli#platforms-and-toolchains)).
5. Test: replace the instances in `apps/<platform>/` with ones of the packages your users deploy:
   a directory per instance with its `main.k` and a `kplan.yaml` naming the package from its
   registry (`package: { type: oci, url: <registry>/<name>, version: ... }`), then

   ```sh
   kplan run apps/<platform>/<instance>   # prints the manifests of an instance
   make check                             # lints each platform, renders every test instance
   ```

   `kplan run` renders without a lock file and writes the instance's `kcl.mod` (not
   committed), so `kcl run` and your editor work afterwards. It merges the platform from the
   checkout each time: run it again after changing the settings.

   Packages of your own for tests go into `apps/testpackages/<name>/`, without a `kcl.mod`;
   engine and schema come from the instance. Keep `apps/testpackages/kcl.mod` (without
   dependencies).

6. Publish: set `CUSTOM_OCI` (in the wrapper's settings, or in the `Makefile`), then
   `make build push` (`P=<name>`: one platform). Tell your service owners the registry URL and the
   version; the `kplan.yaml` of their cluster's directory refers to it:

   ```yaml
   platform: { type: oci, url: <CUSTOM_OCI>/platforms/prod, version: 0.1.0 }
   ```

7. Run KPlan in your GitOps tool, e.g. with [argocd-cmp](https://github.com/kplan-k8s/argocd-cmp),
   the Argo CD config management plugin.

Each platform has its own version. For a new one, `make version P=<name>` adds one tick
(`V=0.2.0` sets it), `make check`, then `make release P=<name>`: it commits the version, tags the
commit `<name>/<version>` and pushes. `make build push P=<name>` publishes it to `CUSTOM_OCI`;
on GitHub, the tag runs `.github/workflows/publish.yml`, which publishes it to
`ghcr.io/<owner>/platforms/<name>` after checking it. A change to a base changes every platform
below it: `make changed BASE=<ref>` lists those that need a new version.
`kplan versions check` lists newer engine, schema and handler versions.

## Checks

`make check` checks the platforms' names, lints each platform as it is published (merged), checks
the links and the code snippets in `docs/`, and renders every test instance with `kplan` (the one
in the wrapper's `cli/`, else the installed one; 0.13.0 or newer). `make check P=<name>` checks
one platform; `make check-changed BASE=<ref>` only those a change touches, for pull requests.
The test instances use the engine and schema of `kplan.yaml` from their registries, so changes of
the engine show once it is published; to test unpublished builds, push them to a test registry
and `make check CUSTOM_OCI=<test registry>` (`kplan run --oci`): modules found there are
taken from there.

## Private registries and Gitea

A platform published to a private registry (e.g. Harbor, or the package registry of a Gitea
instance, `<gitea>/<owner>`) works as with a public one, with three things to take care of:

- **The schema's location.** A platform that gives only the schema's version
  (`schema: { version: <version> }`) makes everyone fetch it from `ghcr.io/kplan-k8s/schema`.
  With a mirror, name it in each toolchain of `kplan.yaml`: `schema: { type: oci, url:
  <registry>/<project>/schema, version: <version> }`; everyone using the platform then fetches it
  from there. The engine likewise (`engine: { type: oci, url: <registry>/<project>/engine, ... }`).
  The KCL modules the engine depends on (e.g. `k8s`) have no such setting: with a mirror, every
  place that resolves or renders sets `KPLAN_KCL_OCI` (see kplan's
  [environment](https://github.com/kplan-k8s/cli#environment)).
- **Credentials.** `make push` pushes with `kplan push`, and `make check` reads the test
  instances' packages (and the engine, the schema) with kplan, which takes credentials from the
  Docker config file (`docker login <registry host>`, or a `config.json` in `$DOCKER_CONFIG`).
- **Your service owners' side.** Their repositories need read access to the registry: Argo CD's
  plugin through a mounted Docker config ([argocd-cmp](https://github.com/kplan-k8s/argocd-cmp)), and the lock
  workflow on Gitea through the repository's settings, see [the application specs
  repository](https://github.com/kplan-k8s/engine/blob/main/docs/guides/application-repository.md).
  Packages for the test instances come from your package library (see its [setup
  guide](https://github.com/kplan-k8s/package-template/blob/main/docs/setup.md)).

On GitHub, `.github/workflows/publish.yml` publishes a platform when its tag is pushed; elsewhere,
`make check` and `make build push P=<name>` run where you release it, after `make release`.

## License

MIT-0, see [LICENSE](LICENSE): repositories made from this template need no licence text or
copyright notice.
