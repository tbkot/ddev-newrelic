[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![tests](https://github.com/tbkot/ddev-newrelic/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/tbkot/ddev-newrelic/actions/workflows/tests.yml?query=branch%3Amain)
[![last commit](https://img.shields.io/github/last-commit/tbkot/ddev-newrelic)](https://github.com/tbkot/ddev-newrelic/commits)
[![release](https://img.shields.io/github/v/release/tbkot/ddev-newrelic)](https://github.com/tbkot/ddev-newrelic/releases/latest)

# DDEV New Relic

- [Overview](#overview)
- [Installation](#installation)
- [Usage](#usage)
- [Troubleshooting](#troubleshooting)

## Overview

This add-on integrates New Relic into your [DDEV](https://ddev.com/) project.

## Installation

```bash
ddev add-on get tbkot/ddev-newrelic
ddev restart
```

After installation, make sure to commit the `.ddev` directory to version control.

## Usage

- Create a [New Relic](https://newrelic.com) account. A free account is limited in data ingestion;
  see [New Relic pricing](https://newrelic.com/pricing).
- From the New Relic's control panel, get the Licence key from your Account -> API Keys.<br>
  Use the "Create a key" button and select `Ingest - Licence` as Key type.
- Configure DDEV with the credentials,
  `ddev config global --web-environment-add="NEWRELIC_LICENSE_KEY=<licence_key>,NEWRELIC_APPNAME=<appname>"`.
  The `NEWRELIC_APPNAME` could be any alphanumeric string; New Relic will create a corresponding entity that can be
  found in the UI.<br>
  It’s easiest to do this globally, but you can do the same thing at the project level using
  `ddev config --web-environment-add`. Or create any `.env` file in `.ddev` directory with the corresponding variables.
- `ddev start`
- `ddev newrelic on` to enable, `ddev newrelic off` to disable, `ddev newrelic status` to see status

### Pinning the agent version

The latest agent is installed by default. To pin a version, create `.ddev/docker-compose.newrelic-version.yaml`:

```yaml
services:
  web:
    build:
      args:
        NEWRELIC_AGENT_VERSION: "12.14.0.44"
```

Then run `ddev restart`.

Use the full four-part version number. Available versions are listed in the
[New Relic PHP agent archive](https://download.newrelic.com/php_agent/archive/).

A wrong value makes the web image build fail, so the project does not start. Look for one of these messages in the
build output:

| Message | Cause | Fix |
|---|---|---|
| `Invalid NEWRELIC_AGENT_VERSION '<value>'. Expected format: 12.14.0.44` | The value is not a four-part version number. | Correct the value. |
| `New Relic agent download failed (NEWRELIC_AGENT_VERSION='<value>', empty means latest).` | The version does not exist (404), or the download server is not reachable. | Check that the version is in the archive, and check your network connection. |

After the fix, run `ddev restart` again. To return to the latest version, delete
`.ddev/docker-compose.newrelic-version.yaml`.

## Troubleshooting

`NEWRELIC_LICENSE_KEY and NEWRELIC_APPNAME environment variables must be set`: check that both variables are set, and
that there is no space after the comma in `--web-environment-add`. Then run `ddev restart`.

The license key must be an `Ingest - Licence` key, not a `User` key.

To see the configured values, run this after `ddev newrelic on`:

```bash
ddev exec "php -i | grep -E 'newrelic.license|newrelic.appname'"
```

To check the connection to New Relic, read the daemon log. `response code: 401` means that the license key is wrong.

```bash
ddev exec cat /var/log/newrelic/newrelic-daemon.log
```

For errors from the PHP agent, read the agent log:

```bash
ddev exec cat /var/log/newrelic/php_agent.log
```

## Credits

**Contributed and maintained by [@tbkot](https://github.com/tbkot)**
