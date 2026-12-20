FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends wkhtmltopdf fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/*
ENV QT_QPA_PLATFORM=offscreen
WORKDIR /work
ENTRYPOINT ["wkhtmltopdf"]
