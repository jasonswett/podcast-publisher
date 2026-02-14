FROM alpine:3.19

RUN apk add --no-cache ffmpeg curl bash

WORKDIR /podcast

COPY publish.sh /podcast/publish.sh
RUN chmod +x /podcast/publish.sh

ENTRYPOINT ["/podcast/publish.sh"]
