#!/usr/bin/env bash
# Bump the app version (for manual deploys, e.g. drag & drop to Netlify Drop).
# Not needed when deploying via GitHub Actions or Netlify connected to GitHub – the version is stamped from the commit.
set -euo pipefail
cd "$(dirname "$0")/.."
V="$(date +%Y%m%d-%H%M%S)"
sed -i.bak "s/^const VERSION = .*/const VERSION = '${V}';/" web/sw.js && rm -f web/sw.js.bak
echo "App version set to: ${V}"
