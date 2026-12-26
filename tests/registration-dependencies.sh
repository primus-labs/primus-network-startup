#!/bin/bash
# Offline CLI regression suite by vlsss12. The subject can only see stub commands.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp run.sh "$tmp/"
cd "$tmp"
mkdir bin
printf 'SYNTHETIC_ONLY=1\n' > .env
cat > bin/docker <<'MOCK'
#!/bin/bash
set -eu
if [[ $1 == compose && $2 == version ]]; then
  [[ $MODE == plugin ]] && exit 0
  printf 'plugin unavailable\n' >> calls
  exit 1
fi
if [[ ${0##*/} == docker-compose ]]; then
  set -- compose "$@"
fi
printf '%s\n' "$*" >> calls
if [[ $* == "$FAIL_AT" ]]; then exit "$FAIL_RC"; fi
exit 0
MOCK
chmod +x bin/docker

cases=0
failed=0
mode=none
check() {
  local action=$1 expected=$2 trace=$3 fail_at=${4:-} message=${5:-} rc=0
  cases=$((cases + 1))
  : > calls
  env -i HOME="$PWD" PATH="$PWD/bin" MODE="$mode" FAIL_AT="$fail_at" FAIL_RC="$expected" \
    /bin/bash ./run.sh "$action" > output 2>&1 || rc=$?
  if [[ $rc != "$expected" || $(<calls) != "$trace" || $(<output) != *"$message"* ]] ||
     { [[ $rc != 0 ]] && grep -qx 'Done\.' output; }; then
    printf 'FAIL %s %s (expected %s, got %s)\n' "$mode" "$action" "$expected" "$rc"
    cat calls output
    failed=$((failed + 1))
  fi
}

image=primuslabs/attestor-tools:0.1.0
pull="pull $image"
for action in register unregister; do
  method=registerNode
  if [[ $action == unregister ]]; then method=unRegisterNode; fi
  run="run --rm --env-file .env $image node src/nodeMgt.js $method"
  both="$pull"$'\n'"$run"
  mode=none
  check "$action" 0 "$both"
  mode=plugin
  mv .env fixture
  check "$action" 1 '' '' 'Please copy env_files/'
  mv fixture .env
  check "$action" 17 "$pull" "$pull"
  check "$action" 29 "$both" "$run"
  mv bin/docker stub
  check "$action" 1 '' '' 'Docker is not installed'
  mv stub bin/docker
done

mode=none
for action in start update down clean logs; do
  check "$action" 1 'plugin unavailable' '' 'Docker Compose is not installed'
done

config='compose config --quiet'
fetch='compose pull'
up='compose up -d --remove-orphans'
for mode in plugin standalone; do
  if [[ $mode == standalone ]]; then cp bin/docker bin/docker-compose; fi
  for action in start update; do
    check "$action" 23 "$config" "$config"
    trace=$config
    if [[ $action == update ]]; then
      trace+=$'\n'"$fetch"
      check update 130 "$trace" "$fetch"
    fi
    trace+=$'\n'"$up"
    check "$action" 130 "$trace" "$up"
    # A manual retry and a repeated invocation must revalidate without cleanup.
    check "$action" 0 "$trace" '' 'Done.'
    check "$action" 0 "$trace" '' 'Done.'
  done
  check down 0 'compose down'
  check clean 0 'compose down -v'
  check down 19 'compose down' 'compose down'
  check clean 19 'compose down -v' 'compose down -v'
  check logs 0 'compose logs -f'
done
printf '%d cases, %d failures\n' "$cases" "$failed"
[[ $failed == 0 ]]
