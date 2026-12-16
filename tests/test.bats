#!/usr/bin/env bats

# Bats is a testing framework for Bash
# Documentation https://bats-core.readthedocs.io/en/stable/
# Bats libraries documentation https://github.com/ztombol/bats-docs

# For local tests, install bats-core, bats-assert, bats-file, bats-support
# And run this in the add-on root directory:
#   bats ./tests/test.bats
# To exclude release tests:
#   bats ./tests/test.bats --filter-tags '!release'
# For debugging:
#   bats ./tests/test.bats --show-output-of-passing-tests --verbose-run --print-output-on-failure

setup() {
  set -eu -o pipefail

  # Override this variable for your add-on:
  export GITHUB_REPO=tbkot/ddev-newrelic

  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME="test-$(basename "${GITHUB_REPO}")"
  mkdir -p ~/tmp
  export TESTDIR=$(mktemp -d ~/tmp/${PROJNAME}.XXXXXX)
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true
  cd "${TESTDIR}"
  run ddev config --project-name="${PROJNAME}" --project-tld=ddev.site
  assert_success
  run ddev config --web-environment-add="NEWRELIC_LICENSE_KEY=0000000000000000000000000000000000000000,NEWRELIC_APPNAME=${PROJNAME}"
  assert_success
  run ddev start -y
  assert_success
}

health_checks() {
  # Do something useful here that verifies the add-on

  # You can check for specific information in headers:
  # run curl -sfI https://${PROJNAME}.ddev.site
  # assert_output --partial "HTTP/2 200"
  # assert_output --partial "test_header"

  # Or check if some command gives expected output:
  DDEV_DEBUG=true run ddev launch
  assert_success
  assert_output --partial "FULLURL https://${PROJNAME}.ddev.site"

  run ddev newrelic status
  assert_success
  assert_output --partial "New Relic PHP extension disabled"

  run ddev newrelic on
  assert_success
  refute_output --partial "command not found"

  run ddev newrelic status
  assert_success
  assert_output --partial "New Relic PHP extension enabled"
  assert_output --partial "New Relic daemon running"

  run ddev exec 'php -r "1;" && test -s /var/log/newrelic/php_agent.log'
  assert_success

  run ddev newrelic off
  assert_success

  run ddev newrelic status
  assert_success
  assert_output --partial "New Relic PHP extension disabled"
  assert_output --partial "New Relic daemon not running"

  run ddev newrelic
  assert_success
  assert_output --partial "Usage:"

  run ddev newrelic bogus
  assert_failure
}

set_agent_version() {
  printf 'services:\n  web:\n    build:\n      args:\n        NEWRELIC_AGENT_VERSION: "%s"\n' "$1" > .ddev/docker-compose.newrelic-version.yaml
}

teardown() {
  set -eu -o pipefail
  ddev delete -Oy ${PROJNAME} >/dev/null 2>&1
  # Persist TESTDIR if running inside GitHub Actions. Useful for uploading test result artifacts
  # See example at https://github.com/ddev/github-action-add-on-test#preserving-artifacts
  if [ -n "${GITHUB_ENV:-}" ]; then
    [ -e "${GITHUB_ENV:-}" ] && echo "TESTDIR=${HOME}/tmp/${PROJNAME}" >> "${GITHUB_ENV}"
  else
    [ "${TESTDIR}" != "" ] && rm -rf "${TESTDIR}"
  fi
}

@test "install from directory" {
  set -eu -o pipefail
  echo "# ddev add-on get ${DIR} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

@test "agent version pin" {
  set -eu -o pipefail
  run ddev add-on get "${DIR}"
  assert_success

  # Wrong format
  set_agent_version "12.14"
  run ddev restart -y
  assert_failure
  assert_output --partial "Invalid NEWRELIC_AGENT_VERSION '12.14'"

  # Correct format, version does not exist
  set_agent_version "99.0.0.0"
  run ddev restart -y
  assert_failure
  assert_output --partial "New Relic agent download failed"

  set_agent_version "12.14.0.44"
  run ddev restart -y
  assert_success
  run ddev exec 'php -d extension=newrelic.so -r "echo phpversion(\"newrelic\");"'
  assert_success
  assert_output --partial "12.14.0.44"
}

@test "default app name and presets" {
  set -eu -o pipefail
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success

  run ddev exec 'unset NEWRELIC_APPNAME; /mnt/ddev_config/commands/web/newrelic on && php -i | grep "^newrelic.appname"'
  assert_success
  assert_output --partial "newrelic.appname => ${PROJNAME}"

  run ddev newrelic preset wordpress
  assert_success
  run ddev exec 'php -i | grep -E "^newrelic\.(framework|transaction_tracer\.threshold) "'
  assert_output --partial "newrelic.framework => wordpress"
  assert_output --partial "newrelic.transaction_tracer.threshold => 0"

  # The preset is kept after a restart, and no old settings stay after a change
  run ddev restart -y
  assert_success
  run ddev newrelic on
  assert_success
  run ddev newrelic status
  assert_output --partial "Preset: wordpress"

  run ddev newrelic preset none
  assert_success
  run ddev exec 'php -i | grep "^newrelic.transaction_tracer.threshold "'
  assert_output --partial "apdex_f"

  run ddev newrelic preset bogus
  assert_failure

  # Detection from the project type
  run ddev config --project-type=drupal11
  assert_success
  run ddev restart -y
  assert_success
  run ddev newrelic preset
  assert_output --partial "Preset set to 'drupal'"
}

@test "status shows connection result" {
  set -eu -o pipefail
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
  run ddev newrelic on
  assert_success

  # The dummy license key is rejected
  run ddev exec 'php -r "1;" && sleep 10'
  assert_success
  run ddev newrelic status
  assert_output --partial "Connection: failed, license key rejected (401)"

  # A successful connection cannot be made without a real key, so add its log line
  run ddev exec "echo \"Info: app '${PROJNAME}' connected with run id 'test'\" | sudo tee -a /var/log/newrelic/newrelic-daemon.log"
  assert_success
  run ddev newrelic status
  assert_output --partial "Connection: OK"

  run ddev exec "echo \"Warning: app '${PROJNAME}' connect attempt returned timeout\" | sudo tee -a /var/log/newrelic/newrelic-daemon.log"
  assert_success
  run ddev newrelic status
  assert_output --partial "Connection: failed, timeout"

  # Results from before a daemon restart are ignored
  run ddev newrelic off
  assert_success
  run ddev newrelic on
  assert_success
  run ddev newrelic status
  refute_output --partial "Connection: failed, timeout"
}

# bats test_tags=release
@test "install from release" {
  set -eu -o pipefail
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${GITHUB_REPO}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}
