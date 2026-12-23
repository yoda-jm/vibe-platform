FROM node:22-bookworm-slim

# node-pty needs a build toolchain; git is used for project management
RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 make g++ git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# The official Claude Code CLI (what actually talks to Anthropic)
# + the web UI that only drives it.
RUN npm install -g @anthropic-ai/claude-code @cloudcli-ai/cloudcli

# CloudCLI runs the "claude" binary; tell it where the binary and its config are.
ENV CLAUDE_CLI_PATH=claude \
    CLAUDE_CONFIG_DIR=/root/.claude \
    SERVER_PORT=3001 \
    HOST=0.0.0.0

WORKDIR /workspace
EXPOSE 3001

CMD ["cloudcli", "start"]
