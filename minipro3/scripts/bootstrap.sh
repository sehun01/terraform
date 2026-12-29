#!/usr/bin/env bash
# Linux에서 Terraform이 최초 배포에 사용할 이미지를 준비합니다.
set -euo pipefail
export AWS_PAGER=""
: "${IMAGE_URI:?Terraform IMAGE_URI 필요}" "${AWS_REGION:?AWS_REGION 필요}"
registry=${IMAGE_URI%%/*}
repository=${IMAGE_URI#*/}
repository=${repository%:bootstrap}
check_image="$(dirname "$0")/check-image.sh"
app="$(cd "$(dirname "$0")/../app" && pwd)"

# 이전 실행에서 이미 업로드했다면 건너뜁니다.
existing=$(aws ecr list-images --repository-name "$repository" --region "$AWS_REGION" \
  --query "imageIds[?imageTag=='bootstrap'].imageTag" --output text)
if [[ "$existing" == "bootstrap" ]]; then
  echo "기존 이미지 사용 $IMAGE_URI"
  bash "$check_image" "$repository" bootstrap
  exit 0
fi

if docker info >/dev/null 2>&1; then
  engine=docker
elif podman info >/dev/null 2>&1; then
  engine=podman
else
  echo "실행 가능한 컨테이너 엔진이 없습니다. docker info 또는 podman info를 확인하세요." >&2
  exit 1
fi

echo "초기 이미지 빌드 ($engine)"
export BUILDX_NO_DEFAULT_ATTESTATIONS=1
"$engine" build --no-cache --platform linux/amd64 -t "$IMAGE_URI" "$app"
work=$(mktemp -d)
cleanup() {
  if [[ -n "${container:-}" ]]; then
    "$engine" rm -f "$container" >/dev/null || true
  fi
  rm -f "$work/page" "$work/config.json"
  rmdir "$work" || true
}
container=""
trap cleanup EXIT
container=$("$engine" run -d -p 127.0.0.1::80 "$IMAGE_URI")
address=$("$engine" port "$container" 80/tcp)

# Nginx가 준비될 때까지 기다린 후 응답 코드와 페이지 내용을 검사합니다.
for attempt in {1..15}; do
  status=$(curl --noproxy '*' -s -o "$work/page" -w '%{http_code}' --max-time 3 "http://$address/") || status=000
  if [[ "$status" == 200 ]]; then break; fi
  sleep 1
done
if [[ "$status" != 200 ]] || ! grep -Fq 'Deployment Success' "$work/page"; then
  echo "초기 컨테이너 HTTP 검사 실패 ($status)" >&2
  exit 1
fi

# 기존 자격 증명 파일을 변경하지 않고 임시 디렉터리에만 로그인합니다.
if [[ "$engine" == docker ]]; then
  export DOCKER_CONFIG="$work"
else
  export REGISTRY_AUTH_FILE="$work/config.json"
fi
aws ecr get-login-password --region "$AWS_REGION" |
  "$engine" login --username AWS --password-stdin "$registry"
"$engine" push "$IMAGE_URI"
bash "$check_image" "$repository" bootstrap
