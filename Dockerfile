FROM debian:13-slim

ARG USERNAME=dev
ARG USER_UID=1000
ARG USER_GID=1000
ARG NODE_VERSION=24
ARG DEBIAN_MIRROR=deb.debian.org

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive

RUN sed -i "s|http://deb.debian.org|http://${DEBIAN_MIRROR}|g" /etc/apt/sources.list.d/debian.sources \
    && apt-get -o Acquire::Retries=10 update \
    && for attempt in 1 2 3 4 5; do \
        apt-get -o Acquire::Retries=10 install -y --no-install-recommends --fix-missing \
            bash-completion \
            build-essential \
            ca-certificates \
            curl \
            fd-find \
            file \
            git \
            git-lfs \
            jq \
            less \
            locales \
            openssh-client \
            procps \
            python3 \
            ripgrep \
            tree \
            unzip \
            zip \
            zsh \
        && break; \
        if [ "${attempt}" -eq 5 ]; then exit 1; fi; \
        sleep 5; \
    done \
    && locale-gen en_US.UTF-8 \
    && git lfs install --system \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd --uid "${USER_UID}" --gid "${USER_GID}" --create-home --shell /usr/bin/zsh "${USERNAME}"

# mise's Docker guidance recommends the installer for CI/Docker images. The
# binary is installed system-wide; managed runtimes and npm packages stay
# user-owned so provider CLIs can update themselves without sudo.
ENV MISE_INSTALL_PATH=/usr/local/bin/mise
RUN curl -fsSL --retry 10 --retry-all-errors --retry-delay 3 --retry-max-time 300 https://mise.run | sh \
    && mise --version

ENV MISE_DATA_DIR=/home/dev/.local/share/mise \
    MISE_CONFIG_DIR=/home/dev/.config/mise \
    MISE_CACHE_DIR=/home/dev/.cache/mise \
    MISE_STATE_DIR=/home/dev/.local/state/mise \
    MISE_TRUSTED_CONFIG_PATHS=/workspace \
    PATH=/home/dev/.local/bin:/home/dev/.local/share/mise/shims:${PATH}

COPY bashrc /tmp/bashrc
COPY zshrc /tmp/zshrc
COPY entrypoint.sh /usr/local/bin/ai-dev-entrypoint
COPY t3-serve.sh /usr/local/bin/t3-serve

USER ${USERNAME}

RUN mkdir -p \
        /home/dev/.cache/mise \
        /home/dev/.claude \
        /home/dev/.config/mise \
        /home/dev/.config/opencode \
        /home/dev/.codex \
        /home/dev/.local/bin \
        /home/dev/.local/state/mise \
        /home/dev/.local/share/mise \
        /home/dev/.npm \
        /home/dev/.ssh \
        /home/dev/.t3 \
    && cp /tmp/bashrc /home/dev/.bashrc \
    && cp /tmp/zshrc /home/dev/.zshrc \
    && git config --global --add safe.directory /workspace

# Keep the mise and Node layers independent from provider CLI versions. A CLI
# update should not cause the managed runtime to be installed again.
RUN mise use --global "node@${NODE_VERSION}" \
    && mise exec -- npm config set prefix /home/dev/.local \
    && mise exec -- node --version \
    && mise exec -- npm --version

# These ARGs are intentionally declared after the Node layer. The build script
# supplies concrete versions queried from npm, so changing a package cannot
# invalidate the preceding mise or Node layers.
ARG NPM_REGISTRY=https://registry.npmmirror.com
RUN mise exec -- npm config set registry "${NPM_REGISTRY}" \
    && mise exec -- npm config set fetch-retries 5 \
    && mise exec -- npm config set fetch-retry-factor 2 \
    && mise exec -- npm config set fetch-retry-mintimeout 20000 \
    && mise exec -- npm config set fetch-retry-maxtimeout 120000 \
    && mise exec -- npm config set fetch-timeout 120000 \
    && mise exec -- npm config set allow-scripts "node-pty,msgpackr-extract,@anthropic-ai/claude-code,opencode-ai"

ARG T3_VERSION=latest
RUN mise exec -- npm install --global --no-audit --no-fund "t3@${T3_VERSION}"

ARG CODEX_VERSION=latest
RUN mise exec -- npm install --global --no-audit --no-fund "@openai/codex@${CODEX_VERSION}"

ARG CLAUDE_CODE_VERSION=latest
RUN mise exec -- npm install --global --no-audit --no-fund "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}"

ARG OPENCODE_VERSION=latest
RUN mise exec -- npm install --global --no-audit --no-fund "opencode-ai@${OPENCODE_VERSION}"

USER root

RUN chmod +x /usr/local/bin/ai-dev-entrypoint /usr/local/bin/t3-serve

USER ${USERNAME}

RUN \
    git --version \
    && mise --version \
    && t3 --version \
    && codex --version \
    && claude --version \
    && opencode --version

WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/ai-dev-entrypoint"]
CMD ["t3-serve"]
