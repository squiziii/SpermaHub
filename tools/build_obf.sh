#!/usr/bin/env bash
# Пересобрать leet_obf.lua из leet_gui.lua настоящим обфускатором Prometheus.
# Установка: curl -fsSL https://raw.githubusercontent.com/prometheus-lua/Prometheus/master/install.sh | sh
set -euo pipefail
cd "$(dirname "$0")/.."
prometheus-lua --config tools/prometheus.cfg.lua --LuaU --out leet_obf.lua leet_gui.lua
