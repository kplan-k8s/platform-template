# Settings of the platform "reference": one platform per cluster or environment, each in a
# directory of its own (prod/, lab/, ...) with its settings.k. Replace the example.com values with
# your platform's; docs/settings.md explains each setting. Instances `import platform` and pass
# `platform.settings` to their package; the file's name does not matter.
import schema

settings = schema.PlatformSettings {
    defaultNamespace = "apps"
    stage = "prod"
    persistence = { objects = "fast-rwo", database = "fast-rwo", logs = "" }
    storageClass = "standard"
    vendorLabel = "example.com"
    commonLabels = { "example.com/managed-by" = "kplan" }
    commonAnnotations = {}
    revisionHistoryLimit = 3
    timezone = "Europe/Zurich"
    security = {
        level = "baseline"
        namespaces = { "monitoring|kube-.*" = "privileged" }
    }
    networking = {
        ingress = {
            prod = { name = "gw", namespace = "gateway", section = "https", domain = "apps.example.com" }
            eval = { name = "gw-eval", namespace = "gateway", section = "", domain = "eval.example.com" }
        }
        rangeHosts = "10.0.0.0/16"
        rangeServices = "10.96.0.0/12"
    }
    # InstanceConfig.probeTiming: "relaxed" and "slow" for applications that log every probe,
    # "fast" to detect failures early; the profiles take what they don't set from "normal"
    probes = {
        normal = { interval = 10, livenessInterval = 30, timeout = 2, failures = 3, startupFailures = 60, delay = 0 }
        fast = { interval = 5, livenessInterval = 10, failures = 2 }
        relaxed = { interval = 30, livenessInterval = 120 }
        slow = { interval = 60, livenessInterval = 300 }
    }
    sizingCPU = {
        economic = { request = "50m", limit = "500m" }
        normal = { request = "100m", limit = "1" }
        fast = { request = "250m", limit = "2" }
        power = { request = "1", limit = "4" }
    }
    sizingRAM = {
        tiny = { request = "64Mi", limit = "64Mi" }
        small = { request = "128Mi", limit = "128Mi" }
        medium = { request = "256Mi", limit = "256Mi" }
        large = { request = "512Mi", limit = "512Mi" }
        xlarge = { request = "1Gi", limit = "1Gi" }
    }
    secretProviders = { vault = { refreshInterval = "15m" } }
    email = { server = { server = "smtp.example.com", port = 587 } }
    ldapServer = { server = "ldap.example.com" }
    # several servers of one type: a list, each with the `extensions` it provides, e.g.
    #   postgresql = [{ server = "pg.db.svc", port = 5432 }, { server = "pgvector.db.svc", port = 5432, extensions = ["vector"] }]
    databases = {
        postgresql = { server = "pg.db.svc", port = 5432 }
        mariadb = { server = "maria.db.svc", port = 3306 }
    }
    redis = { repository = "redis", tag = "7.2" }
    memcached = { repository = "memcached", tag = "1.6" }
    nettool = { repository = "nicolaka/netshoot", tag = "latest" }
    # issuer: as the identity provider forms it, e.g. Authentik (the trailing slash is part of it):
    #   authentication = { issuer = "https://auth.example.com/application/o/{applicationId}/", scopes = [...] }
    # endpoints, for a login at the gateway (handler airlock_microgateway), e.g. Authentik:
    #   endpoints = { authorization = "https://auth.example.com/application/o/authorize/"
    #                 token = "https://auth.example.com/application/o/token/"
    #                 jwks = "https://auth.example.com/application/o/{applicationId}/jwks/" }
    authentication = { issuer = "https://sso.example.com/realms/{applicationId}", scopes = ["openid", "profile"] }
    # TLS certificates for Certificate data items (protocols the gateway does not terminate), from
    # a cert-manager issuer:
    # certificates = { name = "letsencrypt", kind = "ClusterIssuer" }
    # Custom resource handlers listed in kplan.yaml, with their settings (docs/handlers.md):
    # customResources = handlers.customResources( {
    #     monitoring.settings.selectorLabels = { release = "kube-prometheus" }
    # } )
}
