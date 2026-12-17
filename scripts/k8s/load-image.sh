#!/usr/bin/env bash
# Copy a local docker image (default profile) into the k8s profile's containerd.
# Usage: scripts/k8s/load-image.sh myimage:tag   (default colima profile must be running)
# Use imagePullPolicy: IfNotPresent (or Never) in manifests for such images.
set -euo pipefail
docker save "$1" | colima ssh -p k8s -- sudo ctr -n k8s.io images import -
