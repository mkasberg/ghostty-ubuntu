#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
installer="$repo_root/install.sh"
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

test_script="$tmpdir/install-detection.sh"
sed "s|source /etc/os-release|source \"\${OS_RELEASE}\"|" "$installer" |
  awk '/^if \[\[ "\$SUFFIX" == \*_24\.04 \]\]; then/ { exit } { print }' \
  >"$test_script"
cat >>"$test_script" <<'SCRIPT'
printf '%s\n' "$SUFFIX"
SCRIPT

expected_source="source \"\${OS_RELEASE}\""
if ! grep -qF "$expected_source" "$test_script"; then
  echo 'FAIL: could not substitute the test os-release file into the installer copy' >&2
  exit 1
fi
if grep -q 'api.github.com' "$test_script"; then
  echo 'FAIL: installer detection test copy includes network installation logic' >&2
  exit 1
fi

arch=$(dpkg --print-architecture)

assert_detection() {
  local name=$1
  local os_release=$2
  local expected=$3
  local output suffix

  output=$(OS_RELEASE="$os_release" bash "$test_script")
  suffix=$(printf '%s\n' "$output" | tail -n 1)

  if [[ "$suffix" != "$expected" ]]; then
    printf 'FAIL: %s: expected %s, got %s\n' "$name" "$expected" "$suffix" >&2
    exit 1
  fi
  printf 'PASS: %s\n' "$name"
}

assert_detection_fails() {
  local name=$1
  local os_release=$2
  local expected_error=$3
  local output

  if output=$(OS_RELEASE="$os_release" bash "$test_script" 2>&1); then
    printf 'FAIL: %s: expected detection to fail\n' "$name" >&2
    exit 1
  fi

  if ! grep -qF "$expected_error" <<<"$output"; then
    printf 'FAIL: %s: expected error %s, got:\n%s\n' "$name" "$expected_error" "$output" >&2
    exit 1
  fi
  printf 'PASS: %s\n' "$name"
}

cat >"$tmpdir/devuan-7-os-release" <<'OS_RELEASE'
PRETTY_NAME="Devuan GNU/Linux 7 (freia/ceres)"
NAME="Devuan GNU/Linux"
VERSION_ID="7"
VERSION="7 (freia/ceres)"
VERSION_CODENAME="freia ceres"
ID=devuan
ID_LIKE=debian
HOME_URL="https://www.devuan.org/"
SUPPORT_URL="https://devuan.org/os/community"
BUG_REPORT_URL="https://bugs.devuan.org/"
OS_RELEASE

cat >"$tmpdir/devuan-6-os-release" <<'OS_RELEASE'
ID=devuan
VERSION_ID="6"
VERSION_CODENAME=excalibur
OS_RELEASE

cat >"$tmpdir/devuan-5-os-release" <<'OS_RELEASE'
ID=devuan
VERSION_ID="5"
VERSION_CODENAME=daedalus
OS_RELEASE

cat >"$tmpdir/debian-os-release" <<'OS_RELEASE'
ID=debian
VERSION_ID="13"
VERSION_CODENAME=trixie
OS_RELEASE

cat >"$tmpdir/kali-os-release" <<'OS_RELEASE'
ID=kali
VERSION_ID="2025.3"
OS_RELEASE

cat >"$tmpdir/sparky-os-release" <<'OS_RELEASE'
ID=sparky
VERSION_ID="8"
OS_RELEASE

assert_detection "Devuan 7 uses Debian forky" "$tmpdir/devuan-7-os-release" "${arch}_forky"
assert_detection "Devuan 6 uses Debian trixie" "$tmpdir/devuan-6-os-release" "${arch}_trixie"
assert_detection_fails "Devuan 5 is unsupported" "$tmpdir/devuan-5-os-release" \
  "This installer is not compatible with Devuan GNU/Linux 5"
assert_detection "Debian trixie still works" "$tmpdir/debian-os-release" "${arch}_trixie"
assert_detection "Kali 2025 still uses Debian trixie" "$tmpdir/kali-os-release" "${arch}_trixie"
assert_detection "Sparky 8 still uses Debian trixie" "$tmpdir/sparky-os-release" "${arch}_trixie"
