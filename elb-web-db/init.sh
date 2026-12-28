#!/usr/bin/env bash
# 명령이 실패하거나 정의되지 않은 변수를 사용하면 초기화를 중단합니다.
set -euo pipefail
# 어느 위치에서 실행해도 이 스크립트가 있는 elb-web-db 폴더를 기준으로 경로를 찾습니다.
cd "$(dirname "$0")"

# backend 블록은 변수나 data를 쓸 수 없으므로 init 시점에 전달합니다.
bucket=$(terraform -chdir=global/s3 output -raw s3_bucket_id)
table=$(terraform -chdir=global/s3 output -raw dynamodb_table_name)
web=stage/services/webserver-cluster
# 두 폴더에 같은 버킷과 테이블을 전달합니다. 각 main.tf의 key가 상태 파일을 구분합니다.
for dir in stage/data-stores/mysql "$web"; do
  terraform -chdir="$dir" init -backend-config="bucket=$bucket" -backend-config="dynamodb_table=$table"
done
# init에 전달한 설정은 var로 자동 전달되지 않습니다.
# 웹의 plan과 apply에서 읽을 수 있도록 두 값을 자동 로드되는 JSON 변수 파일로 저장합니다.
terraform -chdir=global/s3 output -json web_inputs > "$web/backend.auto.tfvars.json"
