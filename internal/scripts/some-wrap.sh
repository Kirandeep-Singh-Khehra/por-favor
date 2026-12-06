#!/bin/bash

set -ex

echo "Running some-wrap.sh from por-favor internals"

: "${user:?user must be defined}"

images=("$@")

docker -H "unix:///var/run/user/$user/docker.sock" \
    image save "${images[@]}" |
docker -H "unix:///var/run/docker.sock" \
    image load

DOCKER_HOST=unix:///var/run/docker.sock \
    /var/lib/por-favor/.local/bin/some-cmd "${args[@]}"

