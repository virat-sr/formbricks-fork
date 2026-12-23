#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/ci-network.sh"

if [[ "${CI:-}" != true ]]; then
  echo 'This installer configures apt on disposable CI runners; use playwright install locally.' >&2
  exit 1
fi
if (( $# == 0 )); then echo 'Specify the required Playwright browsers.' >&2; exit 1; fi

ci_configure_apt
# Reserve time inside the caller's existing 420s budget for an independent mirror and browser
# download.
if ! timeout --kill-after=5s 120s pnpm exec playwright install-deps "$@"; then
  echo '::warning::Playwright OS dependency install failed; retrying against the fallback Ubuntu mirror.'
  # The timeout above does not reach the apt chain Playwright started through sudo, so stop it and
  # wait for the dpkg locks before touching dpkg again (ENG-7557).
  ci_stop_stray_apt
  ci_wait_for_dpkg_lock 30
  # A timeout during package configuration can leave dpkg interrupted even after its lock is released.
  timeout --kill-after=5s 30s sudo dpkg --configure -a
  ci_use_fallback_apt_mirror
  # Run apt-get update first to fetch fresh package lists from the fallback mirror,
  # which speeds up the subsequent install-deps by avoiding stale cache issues.
  timeout --kill-after=5s 60s sudo apt-get update -o APT::Update::Error-Mode=any
  timeout --kill-after=5s 120s pnpm exec playwright install-deps "$@"
fi
exec pnpm exec playwright install "$@"
