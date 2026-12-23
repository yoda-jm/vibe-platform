FROM node:22-bookworm-slim

# node-pty a besoin d'un toolchain de compilation ; git sert à la gestion de projets
RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 make g++ git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Le CLI officiel Claude Code (= ce qui parle réellement à Anthropic)
# + l'UI web qui ne fait que le piloter.
RUN npm install -g @anthropic-ai/claude-code @cloudcli-ai/cloudcli

# CloudCLI lance le binaire "claude" ; on lui dit où il est et où est la config.
ENV CLAUDE_CLI_PATH=claude \
    CLAUDE_CONFIG_DIR=/root/.claude \
    SERVER_PORT=3001 \
    HOST=0.0.0.0

WORKDIR /workspace
EXPOSE 3001

CMD ["cloudcli", "start"]
