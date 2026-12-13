# The root of the test packages for kcl, without dependencies, so that kcl does not take the
# platform's kcl.mod above as their root, e.g. with a kcl.mod of your own pointing at a test
# package. kplan run does not need it (it links the package from its cache).
[package]
name = "testpackages"
edition = "v0.13.1"
version = "0.0.1"
