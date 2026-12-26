FROM node:22-bookworm-slim
ARG CODEX_VERSION=0.180.0
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates openssh-server python3 python3-venv git tini \
    && rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_* \
    && groupmod -n dev node && usermod -l dev -d /home/dev -m -s /bin/bash node \
    && mkdir -p /run/sshd /projects /hostkeys /keys \
    && chown dev:dev /projects && npm install -g "@openai/codex@${CODEX_VERSION}" \
    && codex --version
COPY sshd_config /etc/ssh/sshd_config
COPY entrypoint.sh /usr/local/bin/harbor-entry
RUN chmod 755 /usr/local/bin/harbor-entry
ENTRYPOINT ["/usr/bin/tini","--","/usr/local/bin/harbor-entry"]
