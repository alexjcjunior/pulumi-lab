FROM nginx/nginx-unprivileged:stable-alpine@sha256:b21a4fb0c5ab736b3f6f6f268d1b99880a1e5b3d45bab58791280ec317aaa25d

USER root
RUN apk add --no-cache --upgrade \
    'busybox>=1.37.0-r35' \
    'busybox-binsh>=1.37.0-r35' \
    'ssl_client>=1.37.0-r35'

USER 101:101
EXPOSE 8080
