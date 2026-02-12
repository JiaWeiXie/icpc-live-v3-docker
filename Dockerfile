FROM eclipse-temurin:17-jre

RUN apt-get update && apt-get install -y --no-install-recommends curl tini \
    && rm -rf /var/lib/apt/lists/*

RUN if ! id -u appuser >/dev/null 2>&1; then \
        groupadd --force --gid 1000 appuser && \
        useradd --non-unique --uid 1000 --gid appuser --shell /bin/bash --create-home appuser; \
    fi

WORKDIR /app

ARG LIVE_V3_VERSION=3.5.0
RUN curl -fSL \
    "https://github.com/icpc/live-v3/releases/download/v${LIVE_V3_VERSION}/live-v3-${LIVE_V3_VERSION}.jar" \
    -o /app/live-v3.jar

COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh && \
    mkdir -p /app/config && \
    chown -R appuser:appuser /app

USER appuser
EXPOSE 8080

ENTRYPOINT ["tini", "--", "/app/entrypoint.sh"]
CMD ["--config-directory=/app/config", "--no-auth", "-p", "8080"]
