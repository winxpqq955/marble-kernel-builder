#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_root}"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

expect_validation_success() {
  local bbr="$1"
  SOURCE_REPO=LineageOS/android_kernel_xiaomi_sm8450 \
  SOURCE_REF=lineage-24.0 \
  MANAGER=none \
  ENABLE_SUSFS=false \
  ENABLE_BBR="${bbr}" \
  BUILD_SCOPE=image-only \
  bash scripts/validate-inputs.sh >/dev/null || fail "validation rejected ENABLE_BBR=${bbr}"
}

for bbr in true false; do
  expect_validation_success "${bbr}"
done

if SOURCE_REPO=LineageOS/android_kernel_xiaomi_sm8450 \
   SOURCE_REF=lineage-24.0 \
   MANAGER=none \
   ENABLE_SUSFS=false \
   ENABLE_BBR=maybe \
   BUILD_SCOPE=image-only \
   bash scripts/validate-inputs.sh >/dev/null 2>&1; then
  fail "validation accepted invalid ENABLE_BBR=maybe"
fi

# Unset ENABLE_BBR must still pass (defaults to true)
unset ENABLE_BBR || true
SOURCE_REPO=LineageOS/android_kernel_xiaomi_sm8450 \
SOURCE_REF=lineage-24.0 \
MANAGER=none \
ENABLE_SUSFS=false \
BUILD_SCOPE=image-only \
bash scripts/validate-inputs.sh >/dev/null || fail "validation failed when ENABLE_BBR is unset"

# Verify build-kernel.sh applies and verifies TCP BBR + FQ defaults
required_build_patterns=(
  'ENABLE_BBR="${ENABLE_BBR:-true}"'
  '-e TCP_CONG_ADVANCED'
  '-e TCP_CONG_BBR'
  '-d DEFAULT_CUBIC'
  '-e DEFAULT_BBR'
  '-e NET_SCH_FQ'
  '-e NET_SCH_DEFAULT'
  '-d DEFAULT_PFIFO_FAST'
  '-d DEFAULT_FQ_CODEL'
  '-e DEFAULT_FQ'
  'CONFIG_DEFAULT_TCP_CONG="bbr"'
  'CONFIG_DEFAULT_NET_SCH="fq"'
)

for pattern in "${required_build_patterns[@]}"; do
  grep -Fq -- "${pattern}" scripts/build-kernel.sh || fail "build-kernel.sh missing BBR/FQ pattern: ${pattern}"
done

# Verify workflows expose enable_bbr (default true) and wire ENABLE_BBR
grep -Fq 'enable_bbr:' .github/workflows/build-matrix.yml || fail "build-matrix.yml missing enable_bbr input"
grep -Fq 'enable_bbr: ${{ inputs.enable_bbr }}' .github/workflows/build-matrix.yml || fail "build-matrix.yml does not pass enable_bbr to build-core"
grep -Fq 'enable_bbr:' .github/workflows/build-core.yml || fail "build-core.yml missing enable_bbr input"
grep -Fq 'ENABLE_BBR: ${{ inputs.enable_bbr }}' .github/workflows/build-core.yml || fail "build-core.yml does not wire ENABLE_BBR env"
grep -Fq 'echo "enable_bbr=${ENABLE_BBR:-true}"' .github/workflows/build-core.yml || fail "build-core.yml does not record enable_bbr in build-info.txt"

echo "BBR/FQ policy tests passed"
