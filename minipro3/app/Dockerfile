# 검증한 linux/amd64 베이스를 고정하고 빌드마다 Alpine 보안 업데이트를 받습니다.
FROM public.ecr.aws/docker/library/nginx:alpine@sha256:fce2b71d84902b403d4049ba71a7d04131a6f22e9d3229bca6bbd9e9bb367b3e
# 기존 ECS 포트 80을 유지하며 일반 사용자에게 낮은 포트 바인딩만 허용합니다.
RUN apk --no-cache upgrade \
    && apk add --no-cache --virtual .cap-tools libcap-utils \
    && setcap cap_net_bind_service=+ep /usr/sbin/nginx \
    && apk del .cap-tools
COPY nginx.conf /etc/nginx/nginx.conf
COPY index.html /usr/share/nginx/html/index.html
USER 101:101
EXPOSE 80
ENTRYPOINT ["/usr/sbin/nginx"]
CMD ["-g", "daemon off;"]
