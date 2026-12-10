#!/usr/bin/env bash
# Build (and optionally push) THE Zephyr dev image. Every machine runs exactly
# this image, pulled from Docker Hub; nobody builds their own. See README "One image".
#
#   scripts/build-image.sh            build and tag locally
#   scripts/build-image.sh --push     build, then push to Docker Hub (needs
#                                     `docker login` as glmoritz)
#
# Behind a network that resets GitHub downloads (the lab LAN), set https_proxy
# and http_proxy to an HTTP proxy the build containers can reach; Docker keeps
# these build-args out of the layer cache, so a proxied build reuses it.
#
# Bump IMAGE_TAG whenever Dockerfile.moritz, zephyr-patches/ or
# zephyr-constraints.txt change, and update the same tag in
# .devcontainer/devcontainer.json and compose.yml.
set -euo pipefail

IMAGE_REPO="glmoritz/zephyr-dev"
# <zephyr version>-<zephyr commit>-r<image revision>
IMAGE_TAG="4.6.0-dev-41dcb539-r2"

cd "$(dirname "$0")/.."
mkdir -p sdk-cache

DOCKER_BUILDKIT=1 docker build \
    -f Dockerfile.moritz \
    ${GITHUB_TOKEN:+--build-arg GITHUB_TOKEN="$GITHUB_TOKEN"} \
    ${https_proxy:+--build-arg https_proxy="$https_proxy"} \
    ${http_proxy:+--build-arg http_proxy="$http_proxy"} \
    ${no_proxy:+--build-arg no_proxy="$no_proxy"} \
    --label "org.opencontainers.image.source=https://github.com/glmoritz/zephyr_container" \
    --label "org.opencontainers.image.revision=$(git rev-parse HEAD)" \
    -t "${IMAGE_REPO}:${IMAGE_TAG}" \
    .

if [[ "${1:-}" == "--push" ]]; then
    docker push "${IMAGE_REPO}:${IMAGE_TAG}"
    docker image inspect --format '{{index .RepoDigests 0}}' "${IMAGE_REPO}:${IMAGE_TAG}"
fi
