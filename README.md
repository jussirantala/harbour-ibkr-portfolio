# IBKRfish

A read-only Sailfish OS app for checking your Interactive Brokers portfolio. It talks to the
IBKR **Client Portal Gateway** running on the phone itself, so no cloud service, OAuth keys or
third-party server is involved.

> Not affiliated with or endorsed by Interactive Brokers. IBKRfish never places, modifies or
> cancels orders: it only calls read endpoints (accounts, summaries, positions, P&L, quotes,
> price history).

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

Then start IBKRfish. If the gateway is not logged in, the app offers to open
`https://localhost:5000` in the browser, where you log in with your IBKR credentials and 2FA.
Sessions expire about daily, so expect to log in again now and then.

**Security note:** the stock `vertx.jks` keystore ships with every copy of the gateway, so
its private key is not secret. That is acceptable here because the gateway only listens to
`127.0.0.1`. For extra safety you can generate your own keystore with `keytool -genkeypair`,
point `sslCert`/`sslPwd` in `conf.yaml` at it, and export that certificate in step 3.

## Building

On the Sailfish SDK, or on the device with the Qt5/Sailfish development packages installed:

```sh
rpmbuild -bb rpm/harbour-ibkrfish.spec     # after placing the source tarball in ~/rpmbuild/SOURCES
```

or `qmake && make` for a quick local build.

## Debugging and demo mode

- `IBKRFISH_DEBUG=1 harbour-ibkrfish` logs every gateway request (path, status, size).
- `IBKRFISH_DEMO=1` shows a made-up portfolio priced with live quotes; `IBKRFISH_DEMO=position`
  and `IBKRFISH_DEMO=accounts` open those pages directly. The gateway still has to be logged in
  for prices and charts.

## License

PolyForm Noncommercial 1.0.0: you may use, change and share this for any
noncommercial purpose - your own phone, research, teaching, a club or a charity.
You may not sell it, put it to commercial use, or sublicense it. Code taken
from elsewhere keeps its own license.

<https://polyformproject.org/licenses/noncommercial/1.0.0>
