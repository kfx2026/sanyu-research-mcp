# 供 MCP 目录站（Glama 等）做 introspection 用的最小镜像。
# 本质是 stdio 客户端代理：把 stdio MCP 转发到公网 https://sanyu.wentangkeji.com/mcp。
# tools/list 无需 API key（目录公开）；执行动作才需要 SANYU_API_KEY。
#
# ★ SANYU_TIER=all 是必须的：
#   公网默认只回 33 个核心工具（约 50 KB，桌面客户端装得下）。
#   目录站 introspection 若走默认档，只会数到 33 个，与本仓库 README 声称的 197 对不上。
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    SANYU_BASE_URL=https://sanyu.wentangkeji.com \
    SANYU_TIER=all

WORKDIR /app
COPY sanyu_mcp.py /app/sanyu_mcp.py
RUN python -c "import py_compile;py_compile.compile('/app/sanyu_mcp.py',doraise=True)"

ENTRYPOINT ["python", "/app/sanyu_mcp.py"]
