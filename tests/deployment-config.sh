#!/usr/bin/env bash
# Exercise run.sh with real Compose interpolation and no Docker daemon calls.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp run.sh docker-compose.yaml "$tmp/"
cd "$tmp"
if command -v docker-compose >/dev/null; then
  compose=$(command -v docker-compose)
else
  compose="$(command -v docker) compose"
fi
mkdir bin
cat > bin/docker-compose <<'SH'
#!/bin/bash
echo "$*" >> calls
if [[ $1 == config ]]; then
  $REAL_COMPOSE "$@"
elif [[ $1 == down || $1 == logs ]]; then
  $REAL_COMPOSE config --quiet
fi
SH
printf '#!/bin/bash\nexit 1\n' > bin/docker
chmod +x bin/*
cat > defaults <<'ENV'
PRIVATE_KEY=dummy
NETWORK_CHAINS=[]
IMAGE_TAG=test
REDIS_USERNAME=test
REDIS_PASSWORD=dummy
ATTESTOR_SERVICE_TOKEN=dummy
DSTACK_PROVIDER_TOKEN=dummy
ENV

failures=0
check() {
  local action=$1 key=$2 mode=$3 expected=$4 status=0
  set --
  if [[ $mode == override ]]; then
    cp defaults .env
    set -- "$key="
  else
    grep -v "^$key=" defaults > .env
    if [[ $mode == empty ]]; then echo "$key=" >> .env; fi
  fi
  : > calls
  env -i HOME="$HOME" PATH="$tmp/bin:$PATH" REAL_COMPOSE="$compose" \
    "$@" bash run.sh "$action" > output 2>&1 || status=$?
  if [[ $expected == reject ]]; then
    if [[ $status != 0 && $(cat calls) == 'config --quiet' ]] && grep -q "$key is required" output; then return; fi
  elif [[ $status == 0 ]] && grep -Fxq -- "$expected" calls; then
    return
  fi
  echo "FAIL $action $key $mode: $(tr '\n' ' ' < calls)"
  failures=$((failures + 1))
}

for action in start update; do
  check "$action" NONE complete 'up -d'
  check "$action" NETWORK_CHAINS override reject
  for key in PRIVATE_KEY NETWORK_CHAINS IMAGE_TAG REDIS_USERNAME REDIS_PASSWORD ATTESTOR_SERVICE_TOKEN DSTACK_PROVIDER_TOKEN; do
    check "$action" "$key" missing reject
    check "$action" "$key" empty reject
  done
done
check down PRIVATE_KEY missing down
check logs PRIVATE_KEY missing 'logs -f'
echo "$failures failed"
exit "$failures"
