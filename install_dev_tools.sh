#!/usr/bin/env bash
set -euo pipefail

# Supported distributions: Ubuntu and Debian.
if [[ ! -r /etc/os-release ]]; then
    echo 'Cannot identify Linux distribution.' >&2
    exit 1
fi
source /etc/os-release
if [[ "$ID" != ubuntu && "$ID" != debian ]]; then
    echo 'This script supports Ubuntu and Debian.' >&2
    exit 1
fi

if (( EUID == 0 )); then
    SUDO=()
else
    SUDO=(sudo)
fi

APT_UPDATED=false
install_packages() {
    if [[ "$APT_UPDATED" == false ]]; then
        "${SUDO[@]}" apt-get update
        APT_UPDATED=true
    fi
    "${SUDO[@]}" apt-get install -y "$@"
}

# Docker
if command -v docker >/dev/null 2>&1; then
    echo 'Docker is already installed.'
else
    install_packages docker.io
fi
docker --version

# Docker Compose (prefer the modern plugin if available).
if docker compose version >/dev/null 2>&1; then
    echo 'Docker Compose is already installed.'
    docker compose version
elif command -v docker-compose >/dev/null 2>&1; then
    echo 'Docker Compose is already installed.'
    docker-compose --version
else
    if [[ "$APT_UPDATED" == false ]]; then
        "${SUDO[@]}" apt-get update
        APT_UPDATED=true
    fi
    if apt-cache show docker-compose-plugin >/dev/null 2>&1; then
        install_packages docker-compose-plugin
    elif apt-cache show docker-compose-v2 >/dev/null 2>&1; then
        install_packages docker-compose-v2
    else
        install_packages docker-compose
    fi
    if docker compose version >/dev/null 2>&1; then
        docker compose version
    else
        docker-compose --version
    fi
fi

# Python 3.9 or newer.
python_is_supported() {
    command -v python3 >/dev/null 2>&1 && \
        python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)'
}
if python_is_supported; then
    echo 'Python 3.9+ is already installed.'
else
    install_packages python3
fi
if ! python_is_supported; then
    echo 'Python 3.9+ is not available. Use a newer Ubuntu/Debian release.' >&2
    exit 1
fi
python3 --version

# Django: use pip in a virtual environment to protect system Python.
VENV="$HOME/.venvs/dev-tools"
if python3 -c 'import django' >/dev/null 2>&1; then
    echo 'Django is already installed in system Python.'
    python3 -m django --version
else
    if [[ ! -x "$VENV/bin/python" ]] || ! "$VENV/bin/python" -m pip --version >/dev/null 2>&1; then
        install_packages python3-venv
        python3 -m venv "$VENV"
    fi
    if "$VENV/bin/python" -c 'import django' >/dev/null 2>&1; then
        echo 'Django is already installed in the virtual environment.'
    else
        "$VENV/bin/python" -m pip install Django
    fi
    "$VENV/bin/python" -m django --version
    echo "To activate Django: source \"$VENV/bin/activate\""
fi

echo 'All development tools are installed.'
