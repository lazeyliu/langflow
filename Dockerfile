# ================= 阶段一：构建环境 =================
FROM python:3.14-slim AS builder

ARG LANGFLOW_VERSION

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/bin/uv

WORKDIR /app

RUN uv venv /app/.venv
ENV PATH="/app/.venv/bin:$PATH"

RUN if [ -n "$LANGFLOW_VERSION" ]; then \
      uv pip install --no-cache "langflow==${LANGFLOW_VERSION}" psycopg2-binary "psycopg[binary]" redis; \
    else \
      uv pip install --no-cache langflow psycopg2-binary "psycopg[binary]" redis; \
    fi

# 清理缓存与测试文件，压缩体积
RUN find /app/.venv -type d -name "__pycache__" -exec rm -rf {} + \
    && find /app/.venv -type d -name "tests" -exec rm -rf {} +

# ================= 阶段二：最终精简运行镜像 =================
FROM python:3.14-slim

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

# 对齐官方镜像 Layer 47-48 环境变量
ENV PATH="/app/.venv/bin:/opt/app-root/bin:/opt/app-root/src/bin:/opt/app-root/src/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    HOME="/app/data" \
    BASH_ENV="" \
    ENV="" \
    LANGFLOW_AUTO_LOGIN=false

# 构建期自检
RUN /app/.venv/bin/python -c "import langflow, lxml.etree, psycopg2, psycopg, redis; print('Runtime check OK')"

EXPOSE 7860

CMD ["langflow", "run", "--host", "0.0.0.0", "--port", "7860"]
