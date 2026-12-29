#!/usr/bin/env bash
# ECR 기본 스캔이 끝날 때까지 기다립니다. 표준 출력에는 통과한 이미지의 digest만 씁니다.
set -euo pipefail
repository=${1:?repository}
tag=${2:?tag}
query='[imageScanStatus.status, imageId.imageDigest, imageScanFindings.imageScanCompletedAt, imageScanFindings.findingSeverityCounts.CRITICAL || `0`, imageScanFindings.findingSeverityCounts.HIGH || `0`]'
for attempt in {1..36}; do
  if ! result=$(aws ecr describe-image-scan-findings --repository-name "$repository" \
    --image-id "imageTag=$tag" --region "${AWS_REGION:-$AWS_DEFAULT_REGION}" \
    --no-paginate --output text --query "$query" 2>&1); then
    # Push 직후 검사 기록이 아직 없을 때만 재시도합니다.
    case "$result" in
      *ScanNotFoundException*|*ImageNotFoundException*) sleep 5; continue ;;
      *) echo "$result" >&2; exit 1 ;;
    esac
  fi
  read -r status digest completed critical high <<< "$result"
  case "$status" in
    PENDING|IN_PROGRESS) sleep 5 ;;
    COMPLETE)
      echo "ECR $tag CRITICAL=$critical HIGH=$high" >&2
      if [[ "$completed" == None || -z "$completed" || ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ||
            "$critical" != 0 || "$high" != 0 ]]; then
        echo "검사 결과를 확인하세요. 배포를 중단합니다." >&2
        exit 1
      fi
      echo "$digest"
      exit 0 ;;
    *) echo "ECR 검사 실패 또는 미지원 상태: $status" >&2; exit 1 ;;
  esac
done
echo "ECR 검사 시간 초과" >&2
exit 1
