import QtQuick 2.0
import Nemo.Configuration 1.0

// Session + data for the local IBKR Client Portal Gateway. Read-only: no order endpoints.
// (POST /iserver/account only changes which account the gateway reports P&L for.)
Item {
    id: store

    // starting | login | competing | ready | error
    property string phase: "starting"
    property string message: ""
    property bool busy: false
    property date updated
    property bool hasUpdate: false

    property var accounts: []                  // real accounts from /portfolio/accounts
    property string selectedId: "All"          // "All" or an accountId
    readonly property var allAccount: ({ accountId: "All", isAll: true })
    readonly property var accountChoices: accounts.length > 1 ? [allAccount].concat(accounts) : accounts
    readonly property var account: {
        if (selectedId === "All" && accounts.length > 1)
            return allAccount
        for (var i = 0; i < accounts.length; ++i)
            if (accounts[i].accountId === selectedId)
                return accounts[i]
        return accounts.length ? accounts[0] : null
    }
    readonly property bool isAll: !!account && !!account.isAll

    property var summaries: ({})   // accountId -> { netliq, cash, currency }
    property var pnl: ({})         // gateway keys -> { dpl, upl, nl, ... }; only the server-selected account
    property var positions: []     // for "All": merged by conid, with parts[] per account
    property var quotes: ({})      // conid -> { last, chgPct }

    readonly property bool demo: gateway.demo !== ""
    property var demoRaw: []

    property int startAttempts: 0
    property bool serviceRequested: false
    readonly property bool appActive: Qt.application.state === Qt.ApplicationActive

    ConfigurationValue {
        id: savedAccount
        key: "/apps/harbour-ibkrfish/account"
        defaultValue: "All"
    }

    function accountTitle(a) {
        if (!a)
            return ""
        if (a.isAll)
            return qsTr("All accounts")
        return a.accountAlias || a.displayName || a.accountId
    }
    function accountTitleById(id) {
        for (var i = 0; i < accounts.length; ++i)
            if (accounts[i].accountId === id)
                return accountTitle(accounts[i])
        return id
    }

    function summaryFor(a) {
        if (!a)
            return undefined
        if (!a.isAll)
            return summaries[a.accountId]
        // sum of all accounts, only when every summary is in and the base currencies match
        var total = { netliq: 0, cash: 0, currency: "" }
        for (var i = 0; i < accounts.length; ++i) {
            var s = summaries[accounts[i].accountId]
            if (!s || isNaN(s.netliq) || (total.currency && s.currency !== total.currency))
                return undefined
            total.currency = s.currency
            total.netliq += s.netliq
            total.cash += isNaN(s.cash) ? 0 : s.cash
        }
        return total
    }

    function pnlFor(a) {
        if (!a)
            return undefined
        // keys: "U1234567." (model segment usually empty) or "ACP_All." when "All" is selected
        var ids = a.isAll ? ["ACP_All", "All"] : [a.accountId]
        for (var k in pnl)
            for (var i = 0; i < ids.length; ++i)
                if (k === ids[i] || k.indexOf(ids[i] + ".") === 0)
                    return pnl[k]
        return undefined
    }

    function num(v) {
        // snapshot fields may be strings, possibly prefixed (C = closed, H = halted)
        if (v === undefined || v === null)
            return NaN
        return parseFloat(String(v).replace(/^[A-Za-z]+/, "").replace(/,/g, ""))
    }

    function start() {
        if (demo) {
            startDemo()
            return
        }
        if (!gateway.certificateLoaded) {
            phase = "error"
            message = qsTr("Gateway certificate missing (~/.local/opt/ibkr-gateway/gateway-cert.pem)")
            return
        }
        gateway.request("POST", "/iserver/auth/status", function(status, data, err) {
            if (status === 0) {
                // nothing listening yet: start the gateway service once, then keep polling
                if (!serviceRequested) {
                    serviceRequested = true
                    gateway.startService()
                }
                if (++startAttempts > 40) {
                    phase = "error"
                    message = qsTr("The gateway did not start.") + (err ? "\n" + err : "")
                    return
                }
                phase = "starting"
                retryTimer.restart()
                return
            }
            startAttempts = 0
            if (status === 200 && data && data.authenticated) {
                if (phase !== "ready")
                    loadAccounts()
                return
            }
            if (status === 200 && data && data.competing) {
                phase = "competing"
                return
            }
            if (status === 401 || status === 200) {
                phase = "login"
                return
            }
            phase = "error"
            message = qsTr("Gateway error %1").arg(status)
        })
    }

    function loadAccounts() {
        busy = true
        gateway.request("GET", "/portfolio/accounts", function(status, data) {
            if (status !== 200 || !data || data.length === undefined) {
                busy = false
                phase = status === 401 ? "login" : "error"
                message = qsTr("Could not load accounts (%1)").arg(status)
                return
            }
            var list = []
            for (var i = 0; i < data.length; ++i)
                list.push(data[i])
            accounts = list
            selectedId = savedAccount.value || "All"
            // /iserver/accounts must be called before the pnl and market data endpoints
            gateway.request("GET", "/iserver/accounts", function() {
                switchServerAccount(function() {
                    busy = false
                    phase = "ready"
                    refresh()
                })
            })
        })
    }

    function selectAccount(id) {
        if (id === account.accountId)
            return
        if (demo) {
            selectedId = id
            showDemo()
            return
        }
        selectedId = id
        savedAccount.value = id
        positions = []
        quotes = ({})
        pnl = ({})
        pnlRetry.attempts = 0
        quoteRetry.attempts = 0
        busy = true
        switchServerAccount(function() {
            busy = false
            refresh()
        })
    }

    // pnl/partitioned only reports the account selected on the gateway ("All" = combined)
    function switchServerAccount(next) {
        if (!account) {
            next()
            return
        }
        gateway.request("POST", "/iserver/account", function() { next() }, { acctId: account.accountId })
    }

    function sessionLost() {
        if (phase === "ready") {
            phase = "starting"
            start()
        }
    }

    function refresh() {
        if (phase !== "ready" || busy || !account || demo)
            return
        busy = true
        var pending = accounts.length + 2
        var done = function() {
            if (--pending === 0) {
                busy = false
                updated = new Date()
                hasUpdate = true
                if (gateway.debug)
                    debugTimer.restart()
            }
        }
        accounts.forEach(function(a) {
            gateway.request("GET", "/portfolio/" + a.accountId + "/summary", function(status, data) {
                if (status === 401)
                    sessionLost()
                else if (status === 200 && data)
                    setSummary(a.accountId, data)
                done()
            })
        })
        loadPnl(done)

        var forId = account.accountId
        var ids = isAll ? accounts.map(function(a) { return a.accountId }) : [forId]
        var all = []
        var next = function(i) {
            if (i >= ids.length) {
                if (account && account.accountId === forId) {
                    positions = isAll ? mergePositions(all) : sortPositions(all)
                    loadQuotes()
                }
                done()
                return
            }
            loadPositions(ids[i], 0, all, function() { next(i + 1) })
        }
        next(0)
    }

    function setSummary(id, d) {
        var amt = function(k) { return d[k] && !d[k].isNull ? d[k].amount : NaN }
        var copy = {}
        for (var k in summaries)
            copy[k] = summaries[k]
        copy[id] = {
            netliq: amt("netliquidation"),
            cash: amt("totalcashvalue"),
            currency: d.netliquidation ? d.netliquidation.currency : ""
        }
        summaries = copy
    }

    function loadPnl(done) {
        gateway.request("GET", "/iserver/account/pnl/partitioned", function(status, data) {
            if (status === 200 && data && data.upnl)
                pnl = data.upnl
            // right after login or an account switch the gateway answers with nothing or a
            // partial row; retry a few times until the selected account's numbers are there
            var row = pnlFor(account)
            var complete = !!row && typeof row.dpl === "number"
            if (!complete && !pnlRetry.running && pnlRetry.attempts < 3) {
                pnlRetry.attempts++
                pnlRetry.start()
            }
            if (done)
                done()
        })
    }

    // appends non-zero positions of one account to acc, following pages
    function loadPositions(id, page, acc, finished) {
        gateway.request("GET", "/portfolio/" + id + "/positions/" + page, function(status, data) {
            if (status === 401) {
                sessionLost()
                finished()
                return
            }
            var n = (status === 200 && data && data.length) ? data.length : 0
            for (var i = 0; i < n; ++i)
                if (data[i].position !== 0)
                    acc.push(data[i])
            var pageSize = n > 0 && data[0].pageSize ? data[0].pageSize : 100
            if (n >= pageSize && page < 20)
                loadPositions(id, page + 1, acc, finished)
            else
                finished()
        })
    }

    function sortPositions(list) {
        return list.sort(function(a, b) {
            return Math.abs(b.baseMktValue || b.mktValue || 0) - Math.abs(a.baseMktValue || a.mktValue || 0)
        })
    }

    // one row per instrument; sums quantity, value and P&L, weights average cost/price
    function mergePositions(list) {
        var byConid = {}
        var order = []
        var sumKeys = ["position", "mktValue", "unrealizedPnl", "realizedPnl",
                       "baseMktValue", "baseUnrealizedPnl", "baseRealizedPnl"]
        for (var i = 0; i < list.length; ++i) {
            var p = list[i]
            var m = byConid[p.conid]
            if (!m) {
                m = {}
                for (var k in p)
                    m[k] = p[k]
                m.costTotal = 0
                m.priceTotal = 0
                m.parts = []
                for (var s = 0; s < sumKeys.length; ++s)
                    m[sumKeys[s]] = 0
                byConid[p.conid] = m
                order.push(m)
            }
            for (var t = 0; t < sumKeys.length; ++t)
                m[sumKeys[t]] += p[sumKeys[t]] || 0
            m.costTotal += p.position * p.avgCost
            m.priceTotal += p.position * p.avgPrice
            m.parts.push({ acctId: p.acctId, position: p.position, mktValue: p.mktValue,
                           unrealizedPnl: p.unrealizedPnl, avgPrice: p.avgPrice })
        }
        for (var j = 0; j < order.length; ++j) {
            var o = order[j]
            o.avgCost = o.position !== 0 ? o.costTotal / o.position : NaN
            o.avgPrice = o.position !== 0 ? o.priceTotal / o.position : NaN
            o.acctId = "All"
        }
        return sortPositions(order)
    }

    // day change per position (fields 31 last, 83 change %); first snapshot call only subscribes
    function loadQuotes() {
        var ids = []
        for (var i = 0; i < positions.length && ids.length < 100; ++i)
            ids.push(positions[i].conid)
        if (!ids.length)
            return
        gateway.request("GET", "/iserver/marketdata/snapshot?conids=" + ids.join(",") + "&fields=31,83",
                        function(status, data) {
            if (status !== 200 || !data || data.length === undefined)
                return
            var copy = {}
            for (var k in quotes)
                copy[k] = quotes[k]
            var missing = false
            for (var j = 0; j < data.length; ++j) {
                var q = data[j]
                var chg = num(q["83"])
                if (isNaN(chg))
                    missing = true
                else
                    copy[q.conid] = { last: num(q["31"]), chgPct: chg }
            }
            quotes = copy
            if (missing && !quoteRetry.running && quoteRetry.attempts < 2) {
                quoteRetry.attempts++
                quoteRetry.start()
            }
        })
    }

    // candles for the position chart: callback(bars | null, error); bars = [{t,o,h,l,c,v}]
    // extended = include pre-market and after-hours bars
    function loadHistory(conid, period, bar, extended, callback) {
        gateway.request("GET", "/iserver/marketdata/history?conid=" + conid + "&period=" + period
                        + "&bar=" + bar + "&outsideRth=" + (extended ? "true" : "false"), function(status, data) {
            if (status === 200 && data && data.data)
                callback(data.data, "")
            else
                callback(null, status === 0 ? qsTr("No connection") : qsTr("No chart data (%1)").arg(status))
        })
    }

    function reauthenticate() {
        gateway.request("POST", "/iserver/reauthenticate", function() {
            phase = "starting"
            retryTimer.restart()
        })
    }

    function logout() {
        gateway.request("POST", "/logout", function() {
            accounts = []
            positions = []
            summaries = ({})
            pnl = ({})
            quotes = ({})
            hasUpdate = false
            phase = "login"
        })
    }

    // ---- demo mode: made-up holdings, live public prices (for screenshots) ----

    readonly property var demoHoldings: [
        // account, conid, ticker, name, quantity, avg price as share of last, fallback price, sector
        ["DEMO1", 756733, "SPY", "SPDR S&P 500 ETF Trust", 40, 0.78, 600, "ETF"],
        ["DEMO1", 265598, "AAPL", "Apple Inc", 60, 0.70, 230, "Technology"],
        ["DEMO1", 272093, "MSFT", "Microsoft Corp", 25, 0.85, 480, "Technology"],
        ["DEMO1", 8894, "KO", "Coca-Cola Co", 120, 0.95, 70, "Consumer, Non-cyclical"],
        ["DEMO1", 117902840, "ASML", "ASML Holding NV", 8, 1.08, 900, "Technology"],
        ["DEMO2", 4815747, "NVDA", "NVIDIA Corp", 50, 0.62, 180, "Technology"],
        ["DEMO2", 265598, "AAPL", "Apple Inc", 20, 0.92, 230, "Technology"]
    ]

    function startDemo() {
        accounts = [
            { accountId: "DEMO1", accountAlias: qsTr("Long-term"), type: "INDIVIDUAL", currency: "USD" },
            { accountId: "DEMO2", accountAlias: qsTr("Trading"), type: "INDIVIDUAL", currency: "USD" }
        ]
        selectedId = "All"
        // /iserver/accounts first (market data needs it), then two snapshots: the first only subscribes
        gateway.request("GET", "/iserver/accounts", function() {
            demoSnapshot(function() { demoSnapTimer.start() })
        })
    }

    function demoSnapshot(next) {
        var ids = []
        demoHoldings.forEach(function(h) { if (ids.indexOf(h[1]) < 0) ids.push(h[1]) })
        gateway.request("GET", "/iserver/marketdata/snapshot?conids=" + ids.join(",") + "&fields=31,83",
                        function(status, data) { next(status === 200 ? data : null) })
    }

    function buildDemo(snap) {
        var live = {}
        for (var i = 0; snap && i < snap.length; ++i)
            live[snap[i].conid] = { last: num(snap[i]["31"]), chgPct: num(snap[i]["83"]) }
        var raw = [], q = {}, sums = {}, dpl = 0, upl = 0, per = {}
        demoHoldings.forEach(function(h) {
            var l = live[h[1]] || {}
            var last = isNaN(l.last) ? h[6] : l.last
            var chg = isNaN(l.chgPct) ? 0 : l.chgPct
            var avg = Math.round(last * h[5] * 100) / 100
            var value = h[4] * last
            var p = {
                acctId: h[0], conid: h[1], ticker: h[2], contractDesc: h[2], name: h[3], fullName: h[3],
                assetClass: "STK", position: h[4], mktPrice: last, mktValue: value, currency: "USD",
                avgPrice: avg, avgCost: avg, unrealizedPnl: value - h[4] * avg, realizedPnl: 0,
                baseMktValue: value, baseUnrealizedPnl: value - h[4] * avg, baseRealizedPnl: 0,
                listingExchange: h[1] === 756733 ? "ARCA" : h[1] === 8894 ? "NYSE" : "NASDAQ",
                sector: h[7], undConid: 0
            }
            raw.push(p)
            q[h[1]] = { last: last, chgPct: chg }
            sums[h[0]] = (sums[h[0]] || 0) + value
            var d = value - value / (1 + chg / 100)
            dpl += d
            per[h[0]] = per[h[0]] || { dpl: 0, upl: 0 }
            per[h[0]].dpl += d
            per[h[0]].upl += p.unrealizedPnl
            upl += p.unrealizedPnl
        })
        var cash = { DEMO1: 4250, DEMO2: 1830 }
        var s = {}
        for (var id in cash)
            s[id] = { netliq: (sums[id] || 0) + cash[id], cash: cash[id], currency: "USD" }
        summaries = s
        quotes = q
        var rows = { "ACP_All.": { dpl: dpl, upl: upl } }
        for (var a in per)
            rows[a + "."] = per[a]
        pnl = rows
        demoRaw = raw
        showDemo()
        phase = "ready"
        updated = new Date()
        hasUpdate = true
    }

    function showDemo() {
        var mine = isAll ? demoRaw : demoRaw.filter(function(p) { return p.acctId === account.accountId })
        // copies, so merging never mutates demoRaw
        positions = isAll ? mergePositions(mine) : sortPositions(mine.map(function(p) {
            var c = {}
            for (var k in p) c[k] = p[k]
            return c
        }))
    }

    Timer {
        id: demoSnapTimer
        interval: 2500
        onTriggered: store.demoSnapshot(function(data) { store.buildDemo(data) })
    }

    Timer { id: retryTimer; interval: 3000; onTriggered: store.start() }

    // waiting for the browser login to finish
    Timer {
        interval: 4000
        repeat: true
        running: (store.phase === "login" || store.phase === "competing") && store.appActive
        onTriggered: store.start()
    }

    // keep the brokerage session alive (it times out after a few idle minutes)
    Timer {
        interval: 60000
        repeat: true
        running: store.phase === "ready"
        onTriggered: gateway.request("POST", "/tickle", function(status) {
            if (status === 401)
                store.sessionLost()
        })
    }

    Timer {
        interval: store.appActive ? 30000 : 120000
        repeat: true
        running: store.phase === "ready"
        onTriggered: store.refresh()
    }

    Timer {
        id: pnlRetry
        property int attempts: 0
        interval: 2500
        onTriggered: store.loadPnl(null)
    }

    Timer {
        id: quoteRetry
        property int attempts: 0
        interval: 2000
        onTriggered: store.loadQuotes()
    }

    // debug summary after pnl/quote retries settle: counts only, no amounts or ids
    Timer {
        id: debugTimer
        interval: 6000
        onTriggered: {
            var nq = 0
            for (var k in store.quotes) nq++
            var ns = 0
            for (var a in store.summaries) ns++
            var merged = 0
            for (var i = 0; i < store.positions.length; ++i)
                if (store.positions[i].parts && store.positions[i].parts.length > 1) merged++
            console.log("ibkrfish state:", store.phase, "all", store.isAll, "accounts", store.accounts.length,
                        "summaries", ns, "summary ok", !!store.summaryFor(store.account),
                        "pnl found", !!store.pnlFor(store.account),
                        "positions", store.positions.length, "merged", merged, "quotes", nq)
        }
    }
}
