// Pure parsing and aggregation of Client Portal Gateway responses (no Qt, no network),
// shared by Store.qml and tests/portfolio.test.js. ES5 only: the device runs Qt 5.6.

// snapshot fields may be strings, possibly prefixed (C = closed, H = halted)
function num(v) {
    if (v === undefined || v === null || v === "")
        return NaN
    if (typeof v === "number")
        return v
    return parseFloat(String(v).replace(/^[A-Za-z]+/, "").replace(/,/g, ""))
}

// /portfolio/{id}/summary -> { netliq, cash, currency }
function summaryFromApi(d) {
    var amt = function(k) {
        return d && d[k] && !d[k].isNull ? num(d[k].amount) : NaN
    }
    return {
        netliq: amt("netliquidation"),
        cash: amt("totalcashvalue"),
        currency: d && d.netliquidation && d.netliquidation.currency ? d.netliquidation.currency : ""
    }
}

// sum of all accounts, only when every summary is in and the base currencies match
function combinedSummary(accounts, summaries) {
    if (!accounts.length)
        return undefined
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

// /iserver/account/pnl/partitioned "upnl" keys: "U1234567." (model segment usually
// empty) or "ACP_All." when "All" is selected on the gateway
function pnlRow(upnl, account) {
    if (!account || !upnl)
        return undefined
    var ids = account.isAll ? ["ACP_All", "All"] : [account.accountId]
    for (var k in upnl)
        for (var i = 0; i < ids.length; ++i)
            if (k === ids[i] || k.indexOf(ids[i] + ".") === 0)
                return upnl[k]
    return undefined
}

// one page of /portfolio/{id}/positions/{page}: { list: non-zero positions, more: next page exists }
function positionsPage(data, page) {
    var n = data && typeof data.length === "number" && typeof data !== "string" ? data.length : 0
    var list = []
    for (var i = 0; i < n; ++i)
        if (data[i] && num(data[i].position) !== 0 && !isNaN(num(data[i].position)))
            list.push(data[i])
    var pageSize = n > 0 && data[0] && data[0].pageSize > 0 ? data[0].pageSize : 100
    return { list: list, more: n >= pageSize && page < 20 }
}

function marketValue(p) {
    var v = num(p.baseMktValue)
    if (isNaN(v) || v === 0)
        v = num(p.mktValue)
    return isNaN(v) ? 0 : Math.abs(v)
}

// largest position first (in-place, returns the list)
function sortPositions(list) {
    return list.sort(function(a, b) { return marketValue(b) - marketValue(a) })
}

// one row per instrument; sums quantity, value and P&L, weights average cost/price;
// parts[] keeps the per-account breakdown. Never mutates the input objects.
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
        for (var t = 0; t < sumKeys.length; ++t) {
            var v = num(p[sumKeys[t]])
            m[sumKeys[t]] += isNaN(v) ? 0 : v
        }
        // a missing average poisons the merged average instead of silently skewing it
        m.costTotal += num(p.position) * num(p.avgCost)
        m.priceTotal += num(p.position) * num(p.avgPrice)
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

// /iserver/marketdata/snapshot (fields 31 last, 83 change %) merged into previous quotes:
// { quotes: conid -> { last, chgPct }, missing: some rows had no change yet }
function quotesFromSnapshot(data, previous) {
    var quotes = {}
    for (var k in previous)
        quotes[k] = previous[k]
    var missing = false
    var n = data && typeof data.length === "number" && typeof data !== "string" ? data.length : 0
    for (var j = 0; j < n; ++j) {
        var q = data[j]
        var chg = q ? num(q["83"]) : NaN
        if (isNaN(chg))
            missing = true
        else
            quotes[q.conid] = { last: num(q["31"]), chgPct: chg }
    }
    return { quotes: quotes, missing: missing }
}

// /tickle: 200 with iserver.authStatus.authenticated === false means the brokerage
// session is gone even though the gateway still answers
function tickleSessionLost(status, data) {
    if (status === 401 || status === 0)
        return true
    if (status === 200 && data && data.iserver && data.iserver.authStatus)
        return data.iserver.authStatus.authenticated === false
    return false
}
