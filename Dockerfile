# 基于 Debian 的通用镜像，完美兼容 x86-64-v2（对齐官方 Python 3.14，如遇冷门插件不兼容可改回 3.12-slim）
FROM python:3.14-slim

# 1. 安装基础编译依赖、libpq（Postgres 驱动）以及 Node.js（供 MCP 的 npx 使用）
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    curl \
    libpq-dev \
    nodejs \
    npm \
    && rm -rf /var/lib/apt/lists/*

# 2. 复制 uv 和 uvx（构建加速 + 供 MCP 的 uvx 使用）
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

WORKDIR /app

# 3. 安装 Langflow 及数据库/队列驱动
RUN uv pip install --system --no-cache \
    langflow \
    psycopg2-binary \
    "psycopg[binary]" \
    redis

# 4. 对齐官方环境变量与端口
ENV LANGFLOW_AUTO_LOGIN=false
EXPOSE 7860

CMD ["langflow", "run", "--host", "0.0.0.0", "--port", "7860"]
