# IBKRfish

A read-only Sailfish OS app for checking your Interactive Brokers portfolio. It talks to the
IBKR **Client Portal Gateway** running on the phone itself, so no cloud service, OAuth keys or
third-party server is involved.

> Not affiliated with or endorsed by Interactive Brokers. IBKRfish never places, modifies or
> cancels orders: it only calls read endpoints (accounts, summaries, positions, P&L, quotes,
> price history). The network layer enforces this: it sends `GET` requests and `POST` only to
> the session endpoints (`/iserver/auth/status`, `/iserver/account` to pick the account the
> gateway reports P&L for, `/iserver/reauthenticate`, `/tickle`, `/logout`); anything else is
> refused before it leaves the app.

| Portfolio | Position | Accounts |
|---|---|---|
| ![Portfolio](screenshots/portfolio.png) | ![Position](screenshots/position.png) | ![Accounts](screenshots/accounts.png) |

*The screenshots use the built-in demo mode: holdings are made up and prices are live.*

## Features

- Net liquidation, today's P&L, unrealized P&L and cash per account
- **All accounts** view: balances summed, same instrument across accounts merged into one row
  with a per-account breakdown
- Positions sorted by value, with today's change and unrealized P&L
- Candlestick chart with volume (1D / 1W / 1M / 1Y / 5Y) and touch crosshair, including pre-market
  and after-hours trading by default (pull-down menu switches to regular hours); CFDs fall back to
  the underlying's history
- Cover showing net liquidation and today's P&L
- Starts the gateway automatically and opens its login page when the session has expired
- Notices an expired session or a stopped gateway while running (keep-alive every minute) and
  reconnects; a failed refresh keeps the last positions on screen instead of emptying the list

## Requirements

- Sailfish OS 4.x/5.x (tested on Sailfish OS 5.2, aarch64)
- Java 17+ runtime (for example Eclipse Temurin JRE for aarch64), here in `~/.local/opt/jre`
- [IBKR Client Portal Gateway](https://www.interactivebrokers.com/en/trading/ib-api.php)
  unpacked in `~/.local/opt/ibkr-gateway`

## Gateway setup

```sh
# 1. unpack the gateway
mkdir -p ~/.local/opt/ibkr-gateway && cd ~/.local/opt/ibkr-gateway
unzip ~/Downloads/clientportal.gw.zip

# 2. only accept connections from the phone itself
patch -p1 < /path/to/harbour-ibkrfish/gateway/conf.yaml.patch

# 3. export the gateway's TLS certificate; IBKRfish pins exactly this certificate
~/.local/opt/jre/bin/keytool -exportcert -rfc -alias localhost -keystore root/vertx.jks \
    -storepass mywebapi -file gateway-cert.pem

# 4. systemd user service (IBKRfish starts it on demand)
mkdir -p ~/.config/systemd/user
cp /path/to/harbour-ibkrfish/gateway/ibkr-gateway.service ~/.config/systemd/user/
systemctl --user daemon-reload
```

IBKRfish runs `systemctl --user start ibkr-gateway.service` itself when nothing answers on
port 5000. To run the gateway by hand instead: `systemctl --user start ibkr-gateway`, or in the foreground with
`cd ~/.local/opt/ibkr-gateway && bin/run.sh root/conf.yaml`.

Then start IBKRfish. If the gateway is not logged in, the app offers to open
`https://localhost:5000` in the browser, where you log in with your IBKR credentials and 2FA.
Sessions expire about daily, so expect to log in again now and then.

**Security note:** the stock `vertx.jks` keystore ships with every copy of the gateway, so
its private key is not secret. That is acceptable here because the gateway only listens to
`127.0.0.1`. For extra safety you can generate your own keystore with `keytool -genkeypair`,
point `sslCert`/`sslPwd` in `conf.yaml` at it, and export that certificate in step 3.

## Configuration

There is nothing to configure in the app itself and no credentials are stored by it: you log
in to IBKR in the browser, and the session lives in the gateway. Files and settings used:

| What | Where |
|---|---|
| Pinned gateway certificate (public, required) | `~/.local/opt/ibkr-gateway/gateway-cert.pem` |
| Gateway address | `https://127.0.0.1:5000` (fixed) |
| Selected account, chart period, extended hours | dconf `/apps/harbour-ibkrfish/` (`account`, `chartPeriod`, `extendedHours`) |

TLS errors are ignored only for `127.0.0.1:5000` and only when the server presents exactly the
pinned certificate; without the file the app refuses to connect.

## Building

On the Sailfish SDK, or on the device with the Qt5/Sailfish development packages installed:

```sh
rpmbuild -bb rpm/harbour-ibkrfish.spec     # after placing the source tarball in ~/rpmbuild/SOURCES
```

or `qmake && make` for a quick local build.

## Tests

The parsing, aggregation and formatting logic lives in plain ES5 files (`qml/js/portfolio.js`,
`qml/js/format.js`) so it can be tested without Qt. The tests use Node.js 22+ (no npm packages):

```sh
node --test "tests/*.test.js"
```

`tests/readonly.test.js` also checks that the C++ `POST` allowlist and every `gateway.request`
in QML stay read-only, and that QML JavaScript stays ES5 (the device runs Qt 5.6).

A pre-commit hook runs the tests and blocks the commit when they fail, and a commit-msg hook
rejects messages that are not [Conventional Commits](https://www.conventionalcommits.org/).
Install both once per clone:

```sh
git config core.hooksPath .githooks
```

## CI and releases

`.github/workflows/ci.yml` runs the tests and lints the workflow files on every push and pull
request. Pushing a `v*` tag
(e.g. `v0.1.0`, matching `Version` in the spec) also builds the aarch64 and armv7hl RPMs with
the Sailfish OS Platform SDK and attaches them to a GitHub release. The RPM build can be started
by hand from the Actions tab too.

## Contributing

- Write commit messages and pull request titles as
  [Conventional Commits](https://www.conventionalcommits.org/):
  `<type>(<optional scope>): <summary>` with type `feat`, `fix`, `docs`, `test`, `refactor`,
  `perf`, `build`, `ci`, `chore` or `revert` (see `AGENTS.md`).
- Enable the local hooks with `git config core.hooksPath .githooks`: `pre-commit` runs the
  tests, `commit-msg` checks the message format.
- CI checks every push and pull request:
  - `CI` workflow: `actionlint` (workflow files) and `test` (unit tests);
  - `Commit lint` workflow: `commit-lint` (every non-merge commit, via commitlint with
    `@commitlint/config-conventional`) and, on pull requests, `pr-title` (the PR title).
- Third-party actions are pinned by full commit SHA; update the SHA and its `# vX.Y.Z` comment
  together.

## Debugging and demo mode

- `IBKRFISH_DEBUG=1 harbour-ibkrfish` logs every gateway request (path, status, size; never
  response bodies). Paths contain account IDs, so do not share these logs publicly.
- `IBKRFISH_DEMO=1` shows a made-up portfolio priced with live quotes; `IBKRFISH_DEMO=position`
  and `IBKRFISH_DEMO=accounts` open those pages directly. The gateway still has to be logged in
  for prices and charts.

## License

PolyForm Noncommercial 1.0.0: you may use, change and share this for any
noncommercial purpose - your own phone, research, teaching, a club or a charity.
You may not sell it, put it to commercial use, or sublicense it. Code taken
from elsewhere keeps its own license.

<https://polyformproject.org/licenses/noncommercial/1.0.0>
