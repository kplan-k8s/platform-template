# A test instance: the `hello` package on the platform's `prod` settings.
import packages.hello as pkg
import platform.prod

pkg.pkg( pkg.HelloConfig {
    greeting = "Grüezi"
}, prod.settings )
