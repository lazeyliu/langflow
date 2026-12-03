# syntax=docker/dockerfile:1

# ================= 阶段一：构建环境 =================
FROM python:3.14-slim AS builder

ARG LANGFLOW_VERSION
ENV DEBIAN_FRONTEND=noninteractive \
    UV_LINK_MODE=copy

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/bin/uv

WORKDIR /app

RUN uv venv /app/.venv
ENV PATH="/app/.venv/bin:$PATH"

# 使用 BuildKit 缓存挂载加速二次构建，且缓存不进入最终镜像
RUN --mount=type=cache,target=/root/.cache/uv \
    if [ -n "$LANGFLOW_VERSION" ]; then \
      uv pip install "langflow==${LANGFLOW_VERSION}" psycopg2-binary "psycopg[binary]" redis; \
    else \
      uv pip install langflow psycopg2-binary "psycopg[binary]" redis; \
    fi

# 仅清理字节码缓存，避免误删部分库运行时依赖的 tests 目录
RUN find /app/.venv -type d -name "__pycache__" -exec rm -rf {} + \
    && find /app/.venv -type f -name "*.pyc" -delete

# ================= 阶段二：最终精简运行镜像 =================
FROM python:3.14-slim

ENV DEBIAN_FRONTEND=noninteractive

# 补齐运行时基础库
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpq5 \
    ca-certificates \
    curl \
    && rm -rf /var/lib/apt/lists/*

# 提取 Node.js 与 npm/npx（供 MCP 使用）
COPY --from=node:22-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:22-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# 提取 uv / uvx（供 MCP 使用）
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

RUN mkdir -p /app/data /app/langflow/config
WORKDIR /app

COPY --from=builder /app/.venv /app/.venv

# 对齐官方环境变量 + 容器日志/字节码优化
ENV PATH="/app/.venv/bin:/opt/app-root/bin:/opt/app-root/src/bin:/opt/app-root/src/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    HOME="/app/data" \
    BASH_ENV="" \
    ENV="" \
    LANGFLOW_AUTO_LOGIN=false \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

# 构建期自检
RUN /app/.venv/bin/python -c "import langflow, lxml.etree, psycopg2, psycopg, redis; print('Runtime check OK')"

EXPOSE 7860

# 针对 J4025 启动耗时，预留 60 秒启动宽限期
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -fsS http://localhost:7860/health || exit 1

CMD ["langflow", "run", "--host", "0.0.0.0", "--port", "7860"]
