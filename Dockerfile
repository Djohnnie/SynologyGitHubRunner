# Self-hosted GitHub Actions runner for a Synology NAS.
#
# Base: myoung34/github-runner, pinned to runner version + Ubuntu release.
# "resolute" is Ubuntu 26.04 LTS, the upstream default base. Dependabot bumps this tag.
#
# The base image already includes every tool our jobs need, so nothing is
# installed here: openssh-client, rsync, jq, curl, git, ca-certificates, plus
# the Docker CLI with buildx/compose plugins and the GitHub CLI.
# (See build/config.json and build/install_base.sh in myoung34/docker-github-actions-runner.)
FROM myoung34/github-runner:2.338.2-ubuntu-resolute

LABEL org.opencontainers.image.source="https://github.com/Djohnnie/SynologyGitHubRunner" \
      org.opencontainers.image.description="Self-hosted GitHub Actions runner for a Synology NAS (based on myoung34/github-runner)" \
      org.opencontainers.image.licenses="AGPL-3.0-only"

# Apply pending Ubuntu security updates. The pinned upstream tag is not rebuilt
# once published, so this is what makes the weekly scheduled build worthwhile
# (the workflow disables the layer cache for scheduled runs).
# The base image runs as root and drops to the runner user in its entrypoint,
# so we keep its USER, ENTRYPOINT and CMD untouched.
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/*
