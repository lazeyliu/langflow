FROM python:3.14-slim

# 接收工作流传入的版本号，默认 latest（留空则装最新）
ARG LANGFLOW_VERSION

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    curl \
    libpq-dev \
    nodejs \
    npm \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

WORKDIR /app

# 如果传入了版本号就精确安装对应版本，否则安装最新
RUN if [ -n "$LANGFLOW_VERSION" ]; then \
      uv pip install --system --no-cache "langflow==${LANGFLOW_VERSION}" psycopg2-binary "psycopg[binary]" redis; \
    else \
      uv pip install --system --no-cache langflow psycopg2-binary "psycopg[binary]" redis; \
    fi

ENV LANGFLOW_AUTO_LOGIN=false
EXPOSE 7860

CMD ["langflow", "run", "--host", "0.0.0.0", "--port", "7860"]
