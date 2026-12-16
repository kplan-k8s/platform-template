# A test instance: the `hello` package on the platform "reference".
import packages.hello as pkg
import platform

pkg.pkg( pkg.HelloConfig {
    greeting = "Grüezi"
}, platform.settings )
