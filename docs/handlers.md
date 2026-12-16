# Custom resource handlers

A handler teaches the engine a kind of custom resource, e.g. ServiceMonitors of the Prometheus
operator: it provides the schema packages write the resource in, validates it and renders it.
Kinds without a handler are rendered generically (`spec` as given, metadata from the engine).
Writing handlers is described in the engine's
[custom resource handlers](https://github.com/kplan-k8s/engine/blob/main/docs/guides/custom-resource-handlers.md)
guide; this page is about installing them in a platform.

Handlers run with the same rights as the engine: install only handlers you trust.

Available handlers:

| Handler | Kinds |
|---|---|
| [Airlock Microgateway](https://github.com/kplan-k8s/handler-airlock-microgateway) | `GatewayAuthentication`: a login at the gateway for instances that set `requireLogin` |

## Listing handlers

List the handlers in a toolchain of `kplan.yaml`, with sources like the engine (`type` `oci`
(default), `git` or `path`):

```yaml
spec:
  toolchains:
    - engine: { type: oci, url: ghcr.io/kplan-k8s/engine, version: 0.1.25 }
      schema: { version: 0.1.18 }
      path: .
      handlers:
        monitoring: { type: oci, url: registry.example.com/kplan/handlers/monitoring, version: 0.1.0 }
```

The name (`monitoring`) is imported in KCL: letters, digits and `_`. `kplan resolve` downloads
the handlers, checks each against the platform and writes them to the lock file. It fails if:

- the toolchain's engine does not render the handler's schema version (as for packages);
- the engine does not support the handler's handler API;
- two handlers provide a schema of the same name.

## Configuring them

From the handlers in the lock, kplan generates `handlers.k` in the toolchain's settings
module (its `path`), with a
function `customResources` taking the settings of each handler. The platform settings call it:

```kcl
import schema
import .handlers

settings = schema.PlatformSettings {
    ...
    customResources = handlers.customResources( {
        monitoring.settings.selectorLabels = { release = "kube-prometheus" }
    } )
}
```

Each handler documents its settings. `kinds` restricts a handler to some of its kinds, e.g. when
two handlers support the same kind (`monitoring.kinds = ["monitoring.coreos.com/v1/ServiceMonitor"]`);
rendering fails if several handlers claim a kind.

`render` and `kplan run` generate `handlers.k` in their workspace every time; do not commit
it. For `make check` (which lints the settings) and your editor, write it into the checkout,
with a lock file of a test instance (not committed):

```sh
kplan resolve apps/reference/hello/kplan.yaml --platform reference   # a test instance of the platform
```

Packages use the handlers' schemas from the generated module `crs`; rendering fails if a package
uses the schema of a handler for a kind the platform has no handler for. The error lists the
handlers the package names in `metadata.customResourceHandlers`: these are the ones to install.
