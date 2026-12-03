# ================= 阶段一：构建环境（不进入最终镜像） =================
FROM python:3.14-slim AS builder

ARG LANGFLOW_VERSION

# 编译依赖仅在此阶段安装
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/bin/uv

WORKDIR /app

# 创建独立虚拟环境，方便复制到最终镜像
RUN uv venv /app/.venv
ENV PATH="/app/.venv/bin:$PATH"

# 安装 Langflow 及数据库/Redis 驱动（不留缓存）
RUN if [ -n "$LANGFLOW_VERSION" ]; then \
      uv pip install --no-cache "langflow==${LANGFLOW_VERSION}" psycopg2-binary "psycopg[binary]" redis; \
    else \
      uv pip install --no-cache langflow psycopg2-binary "psycopg[binary]" redis; \
    fi

# 清理虚拟环境内的测试文件与字节码缓存，进一步压缩体积
RUN find /app/.venv -type d -name "__pycache__" -exec rm -rf {} + \
    && find /app/.venv -type d -name "tests" -exec rm -rf {} +

# ================= 阶段二：最终精简运行镜像 =================
FROM python:3.14-slim

# 仅安装 Postgres 运行时动态库（比 build-essential + libpq-dev 小几百 MB）
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpq5 \
    && rm -rf /var/lib/apt/lists/*

# 直接从官方 node 镜像提取二进制文件，避免 apt 安装 npm 拖入大量依赖
COPY --from=node:22-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:22-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# 复制 uv / uvx（供 MCP 节点使用）
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

WORKDIR /app

# 仅复制编译好的虚拟环境
COPY --from=builder /app/.venv /app/.venv

ENV PATH="/app/.venv/bin:$PATH" \
    LANGFLOW_AUTO_LOGIN=false

EXPOSE 7860

CMD ["langflow", "run", "--host", "0.0.0.0", "--port", "7860"]
