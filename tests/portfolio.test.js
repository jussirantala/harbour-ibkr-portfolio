"use strict"
const test = require("node:test")
const assert = require("node:assert/strict")
const { loadQmlJs, plain } = require("./qmljs")

// all ids, symbols and amounts below are invented
const P = loadQmlJs("qml/js/portfolio.js")

test("num parses numbers, strings, prefixes and thousands separators", () => {
    assert.equal(P.num(12.5), 12.5)
    assert.equal(P.num("12.5"), 12.5)
    assert.equal(P.num("-1.25"), -1.25)
    assert.equal(P.num("C101.20"), 101.2)
    assert.equal(P.num("H7"), 7)
    assert.equal(P.num("1,234.5"), 1234.5)
    for (const v of [undefined, null, "", "abc"])
        assert.ok(Number.isNaN(P.num(v)), String(v))
})

test("summaryFromApi reads net liquidation, cash and currency", () => {
    const s = P.summaryFromApi({
        netliquidation: { amount: 25000.5, currency: "EUR", isNull: false },
        totalcashvalue: { amount: -300, currency: "EUR", isNull: false }
    })
    assert.deepEqual(plain(s), { netliq: 25000.5, cash: -300, currency: "EUR" })
})

test("summaryFromApi tolerates missing and null fields", () => {
    const s = P.summaryFromApi({ totalcashvalue: { amount: 10, isNull: true } })
    assert.ok(Number.isNaN(s.netliq))
    assert.ok(Number.isNaN(s.cash))
    assert.equal(s.currency, "")
    assert.ok(Number.isNaN(P.summaryFromApi(null).netliq))
})

const accounts = [{ accountId: "TEST1" }, { accountId: "TEST2" }]

test("combinedSummary sums accounts with the same currency", () => {
    const total = P.combinedSummary(accounts, {
        TEST1: { netliq: 1000, cash: 100, currency: "USD" },
        TEST2: { netliq: 500, cash: NaN, currency: "USD" }
    })
    assert.deepEqual(plain(total), { netliq: 1500, cash: 100, currency: "USD" })
})

test("combinedSummary refuses incomplete or mixed-currency data", () => {
    assert.equal(P.combinedSummary(accounts, { TEST1: { netliq: 1, cash: 0, currency: "USD" } }), undefined)
    assert.equal(P.combinedSummary(accounts, {
        TEST1: { netliq: 1, cash: 0, currency: "USD" },
        TEST2: { netliq: 1, cash: 0, currency: "EUR" }
    }), undefined)
    assert.equal(P.combinedSummary(accounts, {
        TEST1: { netliq: NaN, cash: 0, currency: "USD" },
        TEST2: { netliq: 1, cash: 0, currency: "USD" }
    }), undefined)
    assert.equal(P.combinedSummary([], {}), undefined)
})

test("pnlRow finds the row of an account or of All", () => {
    const upnl = {
        "TEST1.": { dpl: 12.5, upl: 300 },
        "ACP_All.": { dpl: -4, upl: 100 }
    }
    assert.equal(P.pnlRow(upnl, { accountId: "TEST1" }).dpl, 12.5)
    assert.equal(P.pnlRow(upnl, { accountId: "All", isAll: true }).dpl, -4)
    assert.equal(P.pnlRow(upnl, { accountId: "TEST2" }), undefined)
    // prefix match must not confuse TEST1 with TEST10
    assert.equal(P.pnlRow({ "TEST10.": { dpl: 1 } }, { accountId: "TEST1" }), undefined)
    assert.equal(P.pnlRow(upnl, null), undefined)
    assert.equal(P.pnlRow(undefined, { accountId: "TEST1" }), undefined)
})

test("positionsPage drops closed positions and follows full pages", () => {
    const page = [
        { conid: 1, position: 10, pageSize: 3 },
        { conid: 2, position: 0, pageSize: 3 },
        { conid: 3, position: -2, pageSize: 3 }
    ]
    const r = P.positionsPage(page, 0)
    assert.deepEqual(plain(r.list.map(p => p.conid)), [1, 3])
    assert.equal(r.more, true)
    assert.equal(P.positionsPage(page.slice(0, 2), 0).more, false)
    assert.equal(P.positionsPage(page, 20).more, false, "stops at page 20")
})

test("positionsPage handles errors and non-array bodies", () => {
    for (const body of [null, undefined, "Bad Request", { error: "x" }, []]) {
        const r = P.positionsPage(body, 0)
        assert.equal(r.list.length, 0)
        assert.equal(r.more, false)
    }
})

test("sortPositions orders by absolute base value, falling back to market value", () => {
    const list = [
        { conid: 1, baseMktValue: 100 },
        { conid: 2, baseMktValue: -500 },
        { conid: 3, mktValue: 300 },
        { conid: 4 }
    ]
    assert.deepEqual(plain(P.sortPositions(list).map(p => p.conid)), [2, 3, 1, 4])
})

test("mergePositions combines one instrument across accounts", () => {
    const a = { acctId: "TEST1", conid: 42, ticker: "XYZ", position: 10, avgCost: 20, avgPrice: 20,
                mktValue: 300, unrealizedPnl: 100, realizedPnl: 0, baseMktValue: 300,
                baseUnrealizedPnl: 100, baseRealizedPnl: 0 }
    const b = { acctId: "TEST2", conid: 42, ticker: "XYZ", position: 30, avgCost: 28, avgPrice: 28,
                mktValue: 900, unrealizedPnl: 60, realizedPnl: 5, baseMktValue: 900,
                baseUnrealizedPnl: 60, baseRealizedPnl: 5 }
    const c = { acctId: "TEST2", conid: 7, ticker: "ABC", position: 1, avgCost: 10, avgPrice: 10,
                mktValue: 12, unrealizedPnl: 2, baseMktValue: 12 }
    const merged = P.mergePositions([c, a, b])
    assert.equal(merged.length, 2)
    const m = merged[0]
    assert.equal(m.conid, 42, "largest first")
    assert.equal(m.acctId, "All")
    assert.equal(m.position, 40)
    assert.equal(m.mktValue, 1200)
    assert.equal(m.unrealizedPnl, 160)
    assert.equal(m.realizedPnl, 5)
    assert.equal(m.avgCost, 26) // (10*20 + 30*28) / 40
    assert.equal(m.avgPrice, 26)
    assert.deepEqual(plain(m.parts.map(p => [p.acctId, p.position])), [["TEST1", 10], ["TEST2", 30]])
    assert.equal(a.position, 10, "input not mutated")
    assert.equal(merged[1].realizedPnl, 0, "missing fields sum as zero")
})

test("mergePositions avoids dividing by zero when positions cancel out", () => {
    const merged = P.mergePositions([
        { acctId: "TEST1", conid: 5, position: 3, avgCost: 10, avgPrice: 10, mktValue: 33 },
        { acctId: "TEST2", conid: 5, position: -3, avgCost: 12, avgPrice: 12, mktValue: -33 }
    ])
    assert.equal(merged[0].position, 0)
    assert.ok(Number.isNaN(merged[0].avgCost))
    assert.ok(Number.isNaN(merged[0].avgPrice))
})

test("mergePositions gives NaN average when one account lacks it", () => {
    const merged = P.mergePositions([
        { acctId: "TEST1", conid: 5, position: 3, avgCost: 10, avgPrice: 10 },
        { acctId: "TEST2", conid: 5, position: 2 }
    ])
    assert.ok(Number.isNaN(merged[0].avgCost))
})

test("quotesFromSnapshot keeps old quotes and flags rows without change yet", () => {
    const previous = { 9: { last: 1, chgPct: 0.1 } }
    const r = P.quotesFromSnapshot([
        { conid: 1, "31": "C101.5", "83": "-1.25" },
        { conid: 2, "31": "50" } // first snapshot call only subscribes
    ], previous)
    assert.deepEqual(plain(r.quotes), {
        1: { last: 101.5, chgPct: -1.25 },
        9: { last: 1, chgPct: 0.1 }
    })
    assert.equal(r.missing, true)
    assert.notEqual(r.quotes, previous, "returns a copy")
    assert.equal(P.quotesFromSnapshot([{ conid: 1, "31": 5, "83": 0 }], {}).missing, false)
    assert.deepEqual(plain(P.quotesFromSnapshot(null, {}).quotes), {})
})

test("tickleSessionLost detects 401, offline gateway and expired brokerage session", () => {
    assert.equal(P.tickleSessionLost(401, null), true)
    assert.equal(P.tickleSessionLost(0, null), true)
    assert.equal(P.tickleSessionLost(200, { iserver: { authStatus: { authenticated: false } } }), true)
    assert.equal(P.tickleSessionLost(200, { iserver: { authStatus: { authenticated: true } } }), false)
    assert.equal(P.tickleSessionLost(200, { session: "x" }), false)
    assert.equal(P.tickleSessionLost(500, null), false)
})
