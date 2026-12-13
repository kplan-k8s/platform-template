# KPlan platform

A KPlan platform: the settings applications get on a Kubernetes cluster (gateways, storage
classes, CPU and memory per size class, secret stores, databases, security levels, ...), and the
choice of engine, schema version and custom resource handlers. Packages describe applications
once, for every platform; the engine combines a package, an instance's configuration and the
platform's settings into Kubernetes manifests.

This repository is two things:

- **a reference platform** with example values (`example.com`), published as
  `ghcr.io/kplan-k8s/platform`. The tutorials use it; it renders, but does not fit any real
  cluster.
- **a template for platform operators**: copy it into your organisation's (private) repository
  and replace the values with your platform's.

## Layout

```text
kplan.yaml       the platform manifest: version and toolchains (engine, settings' schema version,
                 handlers, settings directory)
kcl.mod          the KCL module: name, version, the schema for your editor and `make check`
prod.k           the settings `prod`; one file per cluster or environment
Makefile         check, build and publish
apps/            test instances, not published: the platform from this checkout (apps/kplan.yaml),
                 an instance per directory with its package (kplan.yaml)
docs/            settings.md (every setting), handlers.md (custom resource handlers)
```

Instances import the settings as `platform.<file>` and pass them to their package:

```kcl
import packages.hello as pkg
import platform.prod

pkg.pkg( pkg.HelloConfig {}, prod.settings )
```

## Your own platform

Prerequisites: [KCL](https://www.kcl-lang.io/docs/user_docs/getting-started/install) 0.13,
[kplan](https://github.com/kplan-k8s/cli#install), a registry you may publish to.

1. Copy this repository. With the [kplan wrapper](https://github.com/kplan-k8s/kplan), keep it as
   `platform-template/` and list it in `LEAK_EXEMPT` (it holds your organisation's values), or name it
   `platform-<name>/`.
2. Name it in `kcl.mod` (`name`; the module is published as `<CUSTOM_OCI>/<name>`), and start
   with version `0.1.0` in `kcl.mod` and `kplan.yaml`.
3. Set the values in `prod.k`, see [settings](docs/settings.md); add a file per further cluster or
   environment. Check the [prerequisites in the cluster](docs/settings.md#prerequisites-in-the-cluster).
4. Choose engine and schema versions in `kplan.yaml`, and [handlers](docs/handlers.md) if you
   need them. A toolchain renders every package written for a schema version its engine's
   schema is compatible with, so one is usually enough; after a schema release that breaks
   compatibility, add a toolchain with the new engine and its settings (`path`: their
   directory) and keep the old one while packages written for the older schema are in use.
   kplan chooses the toolchain with the newest fitting engine for each package
   ([kplan: platforms and toolchains](https://github.com/kplan-k8s/cli#platforms-and-toolchains)).
5. Test: replace the instances in `apps/` with ones of the packages your users deploy: a
   directory per instance with its `main.k` and a `kplan.yaml` naming the package from its
   registry (`package: { type: oci, url: <registry>/<name>, version: ... }`), then

   ```sh
   kplan run apps/<instance>   # prints the manifests of an instance
   make check                      # lints the settings, renders every apps/*/main.k
   ```

   `kplan run` renders without a lock file and writes the instance's `kcl.mod` (not
   committed), so `kcl run` and your editor work afterwards. It copies the platform from the
   checkout each time: run it again after changing the settings.

   Packages of your own for tests go into `apps/testpackages/<name>/`, without a `kcl.mod`;
   engine and schema come from the instance. Keep `apps/testpackages/kcl.mod` (without
   dependencies).

6. Publish: set `CUSTOM_OCI` (in the wrapper's settings, or in the `Makefile`), then
   `make build push`. Tell your service owners the registry URL, the version and the names of the
   settings (`prod`); their `kplan.yaml` refers to it:

   ```yaml
   platform: { type: oci, url: <CUSTOM_OCI>/platform, version: 0.1.0 }
   ```

7. Run KPlan in your GitOps tool, e.g. with [argocd-cmp](https://github.com/kplan-k8s/argocd-cmp),
   the Argo CD config management plugin.

For a new version, raise `version` in `kplan.yaml` (`make version` adds one tick,
`make version V=0.2.0` sets it), `make check`, then `make release`: it sets `kcl.mod` to the same
version, commits both, tags the commit and pushes. `make build push` publishes it to
`CUSTOM_OCI`; on GitHub, the tag runs `.github/workflows/publish.yml`, which publishes it to
`ghcr.io/<owner>/<name>` after `make check`.
`kplan versions check` lists newer engine, schema and handler versions.

## Checks

`make check` lints the settings, checks the links and the code snippets in `docs/`, and renders
every test instance with `kplan` (the one in the wrapper's `cli/`, else the installed one).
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
- **Credentials.** `make push` pushes with `kcl mod push`: log in first with
  `kcl registry login <registry host>`. `make check` reads the test instances' packages (and the
  engine, the schema) with kplan, which takes credentials from the Docker config file
  (`docker login <registry host>`, or a `config.json` in `$DOCKER_CONFIG`).
- **Your service owners' side.** Their repositories need read access to the registry: Argo CD's
  plugin through a mounted Docker config ([argocd-cmp](https://github.com/kplan-k8s/argocd-cmp)), and the lock
  workflow on Gitea through the repository's settings, see [the application specs
  repository](https://github.com/kplan-k8s/engine/blob/main/docs/guides/application-repository.md).
  Packages for the test instances come from your package library (see its [setup
  guide](https://github.com/kplan-k8s/package-template/blob/main/docs/setup.md)).

The platform has no workflows of its own: `make check` and `make build push` run where you
release it, after `make release`.

## License

MIT-0, see [LICENSE](LICENSE): repositories made from this template need no licence text or
copyright notice.
