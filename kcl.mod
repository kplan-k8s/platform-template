# For kcl lint (make check) and editors only: kplan platform build writes the kcl.mod each
# platform is published with, at its version. The schema follows the base's kplan.yaml.
[package]
name = "platform"
edition = "v0.13.1"
version = "0.0.0"
description = "KPlan platforms: settings for applications on Kubernetes clusters"

[dependencies]
schema = { oci = "oci://ghcr.io/kplan-k8s/schema", tag = "0.1.18" }
