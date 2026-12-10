#!/bin/sh
# Publishes site/ to gamut.escaleira.dev: ships the sources to shockvalue (over Tailscale)
# and rebuilds the container there. Runs from the post-commit hook; safe to run by hand.
set -eu
cd "$(dirname "$0")/.."
ssh_sv() {
  ssh -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=10 \
    -i "$HOME/.ssh/id_ed25519_shockvalue" escaleirex@100.88.226.13 "$@"
}
COPYFILE_DISABLE=1 tar --exclude=node_modules --exclude=.next --exclude=.impeccable \
  --exclude=tsconfig.tsbuildinfo --exclude=Dockerfile --exclude=docker-compose.yml \
  --exclude=.dockerignore -czf - . | ssh_sv 'cd ~/srv/gamut-site && tar xzf -'
ssh_sv 'cd ~/srv/gamut-site && docker compose up -d --build 2>&1 | tail -3'
echo "deployed: https://gamut.escaleira.dev"
