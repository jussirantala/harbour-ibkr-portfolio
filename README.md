# IBKR Portfolio

Read-only Sailfish OS app for checking your Interactive Brokers portfolio through the IBKR Client
Portal Gateway running on the phone. No cloud service, OAuth keys or third-party server.

| Portfolio | Position | Accounts |
|---|---|---|
| ![Portfolio](screenshots/portfolio.png) | ![Position](screenshots/position.png) | ![Accounts](screenshots/accounts.png) |

The screenshots use demo mode: holdings are made up, prices are live.

**Disclaimer:** not affiliated with or endorsed by Interactive Brokers. IBKR Portfolio never places,
modifies or cancels orders. It only calls read endpoints (accounts, summaries, positions, P&L,
quotes, price history). The network layer sends `GET` requests, and `POST` only to the session
endpoints `/iserver/auth/status`, `/iserver/account` (selects the account the gateway reports P&L
for), `/iserver/reauthenticate`, `/tickle` and `/logout`. Anything else is refused before it
leaves the app.

## Features

- Net liquidation, today's P&L, unrealized P&L and cash per account.
- All-accounts view: balances summed, the same instrument merged into one row with a per-account
  breakdown.
- Positions sorted by value, with today's change and unrealized P&L.
- Candlestick chart with volume (1D / 1W / 1M / 1Y / 5Y) and touch crosshair. Includes pre-market
  and after-hours by default (pull-down menu switches to regular hours). CFDs fall back to the
  underlying's history.
- Cover showing net liquidation and today's P&L.
- Starts the gateway automatically and opens its login page when the session has expired.
- Keep-alive every minute detects an expired session or stopped gateway and reconnects. A failed
  refresh keeps the last positions on screen.
- Optional background keep-alive (`ibkr-tickle.timer`) keeps the gateway session alive while the
  app is closed, so you do not have to log in again every time you open it.

## Requirements

| Component | Details |
|---|---|
| Sailfish OS | 4.x or 5.x (tested on 5.2, aarch64) |
| Java | 17+ runtime, e.g. Eclipse Temurin JRE for aarch64, in `~/.local/opt/jre` |
| Gateway | [IBKR Client Portal Gateway](https://www.interactivebrokers.com/en/trading/ib-api.php) unpacked in `~/.local/opt/ibkr-gateway` |

## Install

### App

Releases from v0.2.0 on attach aarch64, armv7hl and i486 RPMs (see CI and releases). To build yourself, use the
Sailfish SDK, or the device with the Qt5/Sailfish development packages:

```sh
rpmbuild -bb rpm/harbour-ibkr-portfolio.spec   # source tarball must be in ~/rpmbuild/SOURCES
```

or `qmake && make` for a quick build.

The app was called `harbour-ibkrfish` in v0.1.0. This package obsoletes it, so installing it
replaces the old app. Saved settings (account, chart period, extended hours) start from the
defaults, because the dconf path changed from `/apps/harbour-ibkrfish/`, and the debug and demo
environment variables are now `IBKR_PORTFOLIO_DEBUG` and `IBKR_PORTFOLIO_DEMO`.

The app is distributed through GitHub releases only, not the Harbour store: it starts a systemd
user service and runs without the Harbour sandbox (`Sandboxing=Disabled`).

### Gateway

```sh
# 1. Unpack the gateway
mkdir -p ~/.local/opt/ibkr-gateway && cd ~/.local/opt/ibkr-gateway
unzip ~/Downloads/clientportal.gw.zip

# 2. Accept connections only from the phone itself
patch -p1 < /path/to/harbour-ibkr-portfolio/gateway/conf.yaml.patch

# 3. Export the gateway's TLS certificate (IBKR Portfolio pins exactly this certificate)
~/.local/opt/jre/bin/keytool -exportcert -rfc -alias localhost -keystore root/vertx.jks \
    -storepass mywebapi -file gateway-cert.pem

# 4. Install the systemd user service
mkdir -p ~/.config/systemd/user
cp /path/to/harbour-ibkr-portfolio/gateway/ibkr-gateway.service ~/.config/systemd/user/
systemctl --user daemon-reload

# 5. Optional: keep the session alive while IBKR Portfolio is closed
install -m 755 /path/to/harbour-ibkr-portfolio/gateway/ibkr-tickle ~/.local/bin/
cp /path/to/harbour-ibkr-portfolio/gateway/ibkr-tickle.service \
   /path/to/harbour-ibkr-portfolio/gateway/ibkr-tickle.timer ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now ibkr-tickle.timer
```

The background keep-alive (step 5) sends `POST /tickle` to the gateway once a minute. It never
starts the gateway and never logs in: it only keeps an existing session alive. After three failed
tickles in a row (logged out, for example because you logged in to IBKR on another device) it
pauses, and resumes the next time IBKR Portfolio is running. IBKR still ends sessions about once a day
and whenever the same user logs in elsewhere.

Security note: the stock `vertx.jks` keystore ships with every copy of the gateway, so its private
key is not secret. That is acceptable because the gateway listens only on `127.0.0.1`. For extra
safety, generate your own keystore with `keytool -genkeypair`, point `sslCert`/`sslPwd` in
`conf.yaml` at it, and export that certificate in step 3.

## Usage

Start IBKR Portfolio. If nothing answers on port 5000, it runs
`systemctl --user start ibkr-gateway.service` itself. If the gateway is not logged in, the app
offers to open `https://localhost:5000` in the browser, where you log in with your IBKR
credentials and 2FA. Sessions expire about daily.

To run the gateway by hand: `systemctl --user start ibkr-gateway`, or in the foreground:

```sh
cd ~/.local/opt/ibkr-gateway && bin/run.sh root/conf.yaml
```

## Configuration

Nothing to configure in the app, and it stores no credentials: you log in to IBKR in the browser
and the session lives in the gateway.

| What | Where |
|---|---|
| Pinned gateway certificate (public, required) | `~/.local/opt/ibkr-gateway/gateway-cert.pem` |
| Gateway address | `https://127.0.0.1:5000` (fixed) |
| Selected account, chart period, extended hours | dconf `/apps/harbour-ibkr-portfolio/` (`account`, `chartPeriod`, `extendedHours`) |

TLS errors are ignored only for `127.0.0.1:5000`, and only when the server presents exactly the
pinned certificate. Without the certificate file the app refuses to connect.

## Debugging and demo mode

| Environment variable | Effect |
|---|---|
| `IBKR_PORTFOLIO_DEBUG=1` | Logs every gateway request (path, status, size; never response bodies). Paths contain account IDs: do not share the logs. |
| `IBKR_PORTFOLIO_DEMO=1` | Made-up portfolio priced with live quotes. |
| `IBKR_PORTFOLIO_DEMO=position` / `accounts` | Opens that page directly. |

The gateway must still be logged in for demo prices and charts.

## Development

Parsing, aggregation and formatting logic is plain ES5 (`qml/js/portfolio.js`, `qml/js/format.js`),
so it is testable without Qt. Tests need Node.js 22+ and no npm packages:

```sh
node --test "tests/*.test.js"
```

`tests/readonly.test.js` also checks that the C++ `POST` allowlist and every `gateway.request` in
QML stay read-only, and that QML JavaScript stays ES5 (the device runs Qt 5.6).

### CI and releases

| Workflow | Jobs | Runs on |
|---|---|---|
| `CI` | `actionlint` (workflow files), `test` (unit tests) | Every push and pull request |
| `CI` | Builds aarch64, armv7hl and i486 RPMs with the Sailfish OS Platform SDK and attaches them to a GitHub release | A `v*` tag (e.g. `v0.2.0`, matching `Version` in the spec), or manually from the Actions tab |
| `Commit lint` | `commit-lint` (every non-merge commit, via commitlint with `@commitlint/config-conventional`), `pr-title` (PR title) | Pushes to `main` and pull requests; `pr-title` on pull requests |

Third-party actions are pinned by full commit SHA. Update the SHA and its `# vX.Y.Z` comment
together.

## Contributing

Write commit messages and pull request titles as
[Conventional Commits](https://www.conventionalcommits.org/):
`<type>(<optional scope>): <summary>`, with type `feat`, `fix`, `docs`, `test`, `refactor`,
`perf`, `build`, `ci`, `chore` or `revert` (see `AGENTS.md`).

Enable the local hooks once per clone:

```sh
git config core.hooksPath .githooks
```

`pre-commit` runs the tests and blocks the commit on failure; `commit-msg` rejects messages that
are not Conventional Commits.

## License

[PolyForm Noncommercial 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0): you may
use, change and share this for any noncommercial purpose (your own phone, research, teaching, a
club or a charity). You may not sell it, put it to commercial use, or sublicense it. Code taken
from elsewhere keeps its own license.
