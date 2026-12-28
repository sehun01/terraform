#!/bin/bash
set -eu
# Amazon Linux 2023에서 Apache 웹 서버 패키지를 설치합니다.
dnf install -y httpd
# Terraform이 채운 DB 접속 정보는 웹 공개 폴더 밖에 저장합니다.
cat > /etc/web-db.env <<'CONFIG'
DB_HOST=${db_host}
DB_PORT=${db_port}
DB_NAME=${db_name}
CONFIG
# EC2가 부팅될 때 자신의 호스트 이름을 첫 페이지에 기록합니다.
echo "<h1>Web server: $(hostname)</h1>" > /var/www/html/index.html
# Apache를 즉시 시작하고 재부팅할 때도 자동 실행합니다.
systemctl enable --now httpd

# 웹 상태 검사와 별개로 MySQL TCP 연결 여부를 cloud-init 로그에 남깁니다.
source /etc/web-db.env
# 최대 5초 동안 DB 포트에 연결해 봅니다. MySQL 로그인이나 SQL 실행은 검사하지 않습니다.
if timeout 5 bash -c 'exec 3<>/dev/tcp/$1/$2' _ "$DB_HOST" "$DB_PORT"; then
  echo "MySQL TCP connection OK"
else
  echo "MySQL TCP connection failed" >&2
fi
