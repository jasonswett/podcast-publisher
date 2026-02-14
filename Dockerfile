FROM python:3.12-alpine

RUN apk add --no-cache ffmpeg curl bash

RUN pip install --no-cache-dir openai anthropic

WORKDIR /podcast

COPY publish.sh /podcast/publish.sh
COPY transcribe.py /podcast/transcribe.py
COPY summarize.py /podcast/summarize.py
RUN chmod +x /podcast/publish.sh

ENTRYPOINT ["/podcast/publish.sh"]
