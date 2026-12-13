# Platform settings

A platform is described by one `schema.PlatformSettings` value per cluster or environment;
[`prod.k`](../prod.k) is a complete example. Packages never reference these values directly: the
engine applies them. The [schema reference](https://github.com/kplan-k8s/schema/blob/0.1.18/docs/reference.md)
lists every field with its type.

<!-- snippet: prod.k -->
```kcl
    networking = {
        ingress = {
            prod = { name = "gw", namespace = "gateway", section = "https", domain = "apps.example.com" }
            eval = { name = "gw-eval", namespace = "gateway", section = "", domain = "eval.example.com" }
        }
        rangeHosts = "10.0.0.0/16"
        rangeServices = "10.96.0.0/12"
    }
```

Platform settings are tightly coupled to the features the engine provides. This document
describes those of the [reference engine](https://github.com/kplan-k8s/engine); for other engines,
see their documentation.

## What each setting controls

| Setting | Effect on generated resources |
|---------|-------------------------------|
| `defaultNamespace` | namespace of all resources (unless overridden at render time) |
| `stage` | label `<vendorLabel>/environment`, gateway selection |
| `vendorLabel`, `commonLabels`, `commonAnnotations` | labels and annotations on every resource |
| `revisionHistoryLimit` | Deployments, StatefulSets, DaemonSets |
| `timezone` | `TZ` in every container |
| `networking.ingress` | Gateway per stage for HTTPRoutes and host names; the `eval` entry is the fallback for stages without an own entry. Rendering fails if neither exists and the application has ingress ports |
| `networking.keyLBAllocation`, `keyDNSAllocation` | annotation keys for load balancer pools and DNS names (e.g. for MetalLB / external-dns); empty disables them |
| `networking.rangeHosts`, `rangeServices` | resolve code `net-range` |
| `probes` | timing profiles instances choose with `probeTiming` (InstanceConfig): `normal` (the default) sets all values, `fast`, `relaxed` and `slow` override them attribute by attribute; a profile without an entry is `normal`. Startup probes use `normal`'s timeout, and its `startupFailures` as the default startup budget in seconds. Liveness probes run every `livenessInterval` seconds (default `interval`) |
| `sizingCPU`, `sizingRAM` | requests and limits per size class; packages only choose the class |
| `persistence` | storage class per access pattern; `storageClass` is the default |
| `secretProviders` | external-secrets `SecretStore` names; the **first** entry is the default |
| `databases` | host and port per database type, types not listed are rejected; a list of servers when they provide different `extensions` (e.g. `["vector"]`): packages get the first that provides all they need |
| `email`, `ldapServer`, `authentication` | values passed to applications that request these services |
| `authentication.issuer` | the issuer of an application exactly as the identity provider forms it, `{applicationId}` for its id: Authentik `"https://auth.example.com/application/o/{applicationId}/"` (with the slash), Keycloak `"https://sso.example.com/realms/{applicationId}"` (a realm per application) or `"https://sso.example.com/realms/apps"` (one realm). OIDC clients compare issuers exactly. Alternatively `issuerBase`, to which the id is appended |
| `authentication.endpoints` | authorization, token and JWKS URI of the identity provider, with `{applicationId}` where it forms them per application; only for a handler that logs users in at the gateway and reads no discovery document, e.g. [Airlock Microgateway](https://github.com/kplan-k8s/handler-airlock-microgateway) |
| `redis`, `memcached` | images of engine-deployed services; to stay "restricted", they run as the numeric users of the official images (999, 11211) |
| `nettool` | image of engine-managed service; NetTool runs as root (level "baseline") |
| `security.level` | most permissive Pod Security Standard level components may require: "restricted", "baseline" (default) or "privileged". Rendering fails for components above the limit |
| `security.namespaces` | limits per namespace, by regular expression matching the whole namespace name; the first matching entry replaces `security.level`, e.g. `{ "monitoring\|kube-.*" = "privileged" }` |
| `certificates` | issuer of TLS certificates for `Certificate` data items: `name` and `kind` ("ClusterIssuer", default, or "Issuer") of a cert-manager issuer. Without it, packages with certificates fail to render |
| `customResources` | [handlers](handlers.md) for kinds of custom resources; usually `handlers.customResources({...})` from the generated `handlers.k` |

To drop probe requests from application logs, filter the user agent `kube-probe/` in your log
collector.

## Several platforms

Keep one file per platform, e.g. `prod.k` and `test.k`, and let instances import the one they
target (`import platform.test`). Shared values can be factored out with KCL merging:

```kcl
import schema

_base = { timezone = "Europe/Zurich", vendorLabel = "example.com", ... }
settings = schema.PlatformSettings { **_base, stage = "eval", defaultNamespace = "apps-test", ... }
```

## Prerequisites in the cluster

The generated manifests assume:

- [Gateway API](https://gateway-api.sigs.k8s.io/) v1 CRDs and the Gateways named in `networking.ingress`
- [External Secrets Operator](https://external-secrets.io/) with `external-secrets.io/v1` and the
  `SecretStore`s named in `secretProviders`, in every target namespace
- the storage classes named in `persistence` and `storageClass`
- with `certificates`: [cert-manager](https://cert-manager.io/) and the issuer named there
- the database, mail, LDAP and OIDC services named in the settings
- target namespaces labelled for [Pod Security Admission](https://kubernetes.io/docs/concepts/security/pod-security-admission/)
  in line with `security`, e.g. `pod-security.kubernetes.io/enforce: baseline` on all namespaces
  except those listed in `security.namespaces` (the engine does not create namespaces; this also
  covers resources it does not render)
- for packages using `sessionAffinity = "ClientIP"` on `direct` ports: load balancers that pass
  the client's address on to the nodes; behind a proxying load balancer, all clients share one
  backend
