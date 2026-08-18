# T3 Code AI 开发容器

这是一个长期运行的 Linux 开发容器：T3 Code 在容器内提供 Web UI，并在同一个容器内启动 Codex、Claude Code 或 OpenCode。这样 T3 Code 看到的 `PATH`、项目目录、认证状态和资源限制都是同一个环境。

容器内预装：

- `mise`：管理 Node.js 和项目工具
- `git` / `git-lfs`
- `t3`：T3 Code headless server
- `codex`：OpenAI Codex CLI
- `claude`：Claude Code
- `opencode`：OpenCode

## 启动

需要 Docker Desktop 或 Docker Engine + Compose v2。

```bash
cp .env.example .env
bash scripts/build-image.sh
docker compose up -d
docker compose logs -f dev
```

T3 Code 会在 `3773` 端口启动。服务器日志会打印 pairing 信息；在浏览器中使用配对链接连接 T3 Code。登录 provider 时，要在这个容器里执行，而不是在浏览器所在的电脑上执行：

```bash
docker compose exec dev codex login
docker compose exec dev claude auth login
docker compose exec dev opencode auth login
```

如果需要进入容器调试：

```bash
docker compose exec dev zsh -l
```

当前目录默认挂载到 `/workspace`。需要让 T3 Code 操作别的项目时：

```bash
PROJECT_DIR=/path/to/your/project bash scripts/build-image.sh
PROJECT_DIR=/path/to/your/project docker compose up -d
```

## 远程访问

默认端口只绑定到宿主机 `127.0.0.1`，适合先通过 SSH tunnel 或 Tailscale 使用：

```bash
ssh -L 3773:127.0.0.1:3773 user@server
```

然后在本地打开配对链接。若确实要让局域网或反向代理访问，把 `.env` 中的配置改为：

```dotenv
T3_BIND_ADDRESS=0.0.0.0
```

更推荐使用 Tailscale 或 HTTPS 反向代理，不要把未经保护的端口直接暴露到公网。pairing URL/token 等同于密码；不再使用的设备应在 T3 Code 中撤销，或通过 `t3 auth` 管理。T3 Code 官方文档也建议优先使用可信的私有网络，并提醒不要把 pairing credential 泄露到日志、截图或历史记录中。

## 资源限制

`.env.example` 默认配置：

```dotenv
CPU_LIMIT=4
MEMORY_LIMIT=8g
PIDS_LIMIT=512
SHM_SIZE=1g
```

这些限制由 Compose 应用到运行中的容器：CPU 核数、内存上限、进程数和共享内存。`memswap_limit` 与 `MEMORY_LIMIT` 相同，表示达到内存上限时不额外使用 swap。调整后重启服务：

```bash
docker compose up -d
docker stats
```

这限制的是整个开发容器，包括 T3 server、provider CLI、项目构建和测试进程；它不会改变云端模型的 token 或订阅额度。

## 认证与持久化

以下 named volumes 会保留在 Docker 中，重启或重建容器后仍然存在：

- `t3_state` → T3 Code 状态
- `codex_config` → Codex 登录和配置
- `claude_config` → Claude Code 登录和配置
- `opencode_config` → OpenCode 登录和配置
- `mise_*` → mise 工具、配置和缓存

换一台电脑时，代码模板可以直接复用，但 Docker named volumes 不会自动跨电脑迁移；在新电脑上需要重新登录 provider。也可以在 `.env` 中设置 `OPENAI_API_KEY` 和 `ANTHROPIC_API_KEY`，但不要提交真实的 `.env`。

## 更新工具

推荐使用构建脚本。它会先通过当前环境的 npm 查询四个 npm 包的最新稳定版本，再把具体版本传给 Docker build：

```bash
bash scripts/build-image.sh
```

因此不会把 npm 的 `latest` 标签直接写入 Docker 层缓存。版本没有变化时复用缓存；某个 CLI 版本发生变化时，会从对应 CLI 层开始重建，但不会重装前面的 mise 或 Node 层。

脚本默认复用本地的 Debian 基础镜像；需要主动刷新基础镜像时设置 `PULL_BASE_IMAGE=1`。如果 Docker Desktop 的代理配置过期，可设置 `CLEAR_BUILD_PROXY=1`；如果某个 Debian 镜像节点不稳定，可在 `.env` 中切换 `DEBIAN_MIRROR`。npm 下载源由 `NPM_REGISTRY` 控制。

Node.js 版本仍由 mise 管理，默认使用 Node.js 24。可以在 `.env` 中切换：

```dotenv
NODE_VERSION=24
T3_VERSION=
CODEX_VERSION=
CLAUDE_CODE_VERSION=
OPENCODE_VERSION=
```

留空时脚本查询 npm 的 `latest` tag；如果要固定版本，填入精确版本号。

不建议直接运行 `docker compose build` 来更新 CLI，因为 Docker 可能复用 `latest` 对应的旧层；更新请运行脚本。若要完全绕过缓存，仍可手动执行：

```bash
docker compose build --no-cache
docker compose up -d
```

项目级工具写入 `mise.toml`，进入容器后运行 `mise install`。这个模板把 `/workspace` 配置为 mise trusted path，以便启动时不被提示打断；mise 配置可以执行 hooks 和环境命令，只应在信任的代码仓库中使用。
