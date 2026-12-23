#!/usr/bin/env bash
# Exercise the harness without running Flutter, waiting or making requests.
set -euo pipefail
runner=$(dirname "$0")/run_flutter_tests.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH" trial="$tmp"
cat > "$tmp/flutter" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$trial/calls"
case "$scenario" in
  success) exit 0 ;;
  recovered) if [[ -s "$trial/delays" ]]; then exit 0; fi ;;
  assertion) echo '00:03 +1: Some tests failed.' ;;
  interrupted) exit 130 ;;
esac
echo "error: downloading 'https://github.com/opencv/${archive}/archive/refs/tags/4.13.0.tar.gz' failed"
echo "The requested URL returned error: $code"
echo "Building native assets failed. See the logs for more details."
exit 1
STUB
cat > "$tmp/sleep" <<'STUB'
#!/usr/bin/env bash
echo "$1" >> "$trial/delays"
STUB
chmod +x "$tmp/flutter" "$tmp/sleep"

check() {
  export scenario=$1 archive=${4:-opencv} code=${5:-429}
  : > "$tmp/delays"
  : > "$tmp/calls"
  result=0
  bash "$runner" test/contract > "$tmp/log" 2>&1 || result=$?
  if [[ $result != "$2" || $(paste -sd, "$tmp/delays") != "$3" ]] ||
     (( $(grep -Fxc 'test --no-pub -j 2 test/contract' "$tmp/calls") != 1 + $(wc -l < "$tmp/delays") )); then
    echo "Unexpected result for $scenario" >&2
    cat "$tmp/log" >&2
    exit 1
  fi
}
check success 0 ''
check recovered 0 60
check exhausted 1 60,120
check other_archive 1 '' unrelated
check other_status 1 '' opencv 404
check assertion 1 ''
check interrupted 130 ''
echo 'Flutter runner checks passed.'
