FROM ubuntu:24.04

ARG TARGETARCH

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        curl \
        unzip \
        ca-certificates \
        libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

RUN case "$TARGETARCH" in \
      amd64) GODOT_ARCH=x86_64 ;; \
      arm64) GODOT_ARCH=arm64 ;; \
      *) echo "Unsupported architecture: $TARGETARCH" && exit 1 ;; \
    esac \
    && curl -L -o /tmp/godot.zip \
    "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.${GODOT_ARCH}.zip" \
    && unzip /tmp/godot.zip -d /tmp \
    && mv "/tmp/Godot_v4.7.2-stable_linux.${GODOT_ARCH}" /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm /tmp/godot.zip

WORKDIR /app

COPY . /app

RUN godot --headless --path /app --import

EXPOSE 10000

CMD ["godot", "--headless", "--path", "/app", "--", "--server"]
