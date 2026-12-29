#!/usr/bin/env bash
# AWS 자격 증명 없이 보안 검사 성공, 실패, 대기 및 시간 초과를 검증합니다.
set -eu
cd "$(dirname "$0")/.."
export AWS_REGION=ap-northeast-2
export digest="sha256:$(printf '%064d' 1)"
export counter=$(mktemp)
trap 'rm -f "$counter"' EXIT
sleep() { :; }
aws() {
  case "$scenario" in
    error) echo AccessDenied >&2; return 1 ;;
    timeout) echo IN_PROGRESS; return ;;
    wait)
      if [[ ! -s "$counter" ]]; then
        echo 1 > "$counter"
        echo ScanNotFoundException >&2
        return 1
      fi ;;
    unsupported) echo UNSUPPORTED_IMAGE; return ;;
    malformed) echo COMPLETE; return ;;
  esac
  printf 'COMPLETE\t%s\t2026-12-29T15:00:00+09:00\t%s\t%s\n' "$digest" "$critical" "$high"
}
export -f aws sleep
for scenario in clean wait critical high unsupported malformed error timeout; do
  export scenario critical=0 high=0
  if [[ "$scenario" == critical ]]; then critical=1; fi
  if [[ "$scenario" == high ]]; then high=1; fi
  if result=$(bash scripts/check-image.sh myrepo test 2>/dev/null); then
    [[ "$scenario" == clean || "$scenario" == wait ]]
    [[ "$result" == "$digest" ]]
  else
    [[ "$scenario" != clean && "$scenario" != wait && -z "$result" ]]
  fi
  echo "PASS $scenario"
done
