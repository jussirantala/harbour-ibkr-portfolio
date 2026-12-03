"use strict"
const test = require("node:test")
const assert = require("node:assert/strict")
const { loadQmlJs } = require("./qmljs")

const F = loadQmlJs("qml/js/format.js")
const NBSP = " "
const MINUS = "−"

test("money formats with locale separators and default 2 decimals", () => {
    assert.equal(F.money(10405), `10${NBSP}405,00`)
    assert.equal(F.money(1234567.891, 0), `1${NBSP}234${NBSP}568`)
    assert.equal(F.money(0.12345, 4), "0,1235")
    assert.equal(F.money("12.5"), "12,50")
})

test("money shows a dash for missing or non-finite values", () => {
    for (const v of [undefined, null, NaN, "", "abc", Infinity, -Infinity])
        assert.equal(F.money(v), "–", String(v))
})

test("signed adds + and a real minus sign", () => {
    assert.equal(F.signed(12.3), "+12,30")
    assert.equal(F.signed(-1500, 0), `${MINUS}1${NBSP}500`)
    assert.equal(F.signed(0), "0,00")
    assert.equal(F.signed(undefined), "–")
})

test("signed never shows a sign on values that round to zero", () => {
    assert.equal(F.signed(-0.001), "0,00")
    assert.equal(F.signed(0.004), "0,00")
    assert.equal(F.signed(-0.4, 0), "0")
    assert.equal(F.signed(-0.006), `${MINUS}0,01`)
})

test("pct is signed with two decimals, empty when missing", () => {
    assert.equal(F.pct(1.234), "+1,23 %")
    assert.equal(F.pct(-0.5), `${MINUS}0,50 %`)
    assert.equal(F.pct(NaN), "")
    assert.equal(F.pct(null), "")
})

test("qty shows whole numbers without decimals and fractions with four", () => {
    assert.equal(F.qty(1200), `1${NBSP}200`)
    assert.equal(F.qty(-10), "-10")
    assert.equal(F.qty(0.5), "0,5000")
    assert.equal(F.qty(undefined), "–")
})

test("unrealizedPct relates P&L to the absolute cost basis", () => {
    assert.equal(F.unrealizedPct({ position: 10, avgCost: 50, unrealizedPnl: 100 }), 20)
    // short position: basis is positive, a gain stays positive
    assert.equal(F.unrealizedPct({ position: -10, avgCost: 50, unrealizedPnl: 50 }), 10)
})

test("unrealizedPct is NaN instead of dividing by zero or missing fields", () => {
    assert.ok(Number.isNaN(F.unrealizedPct({ position: 0, avgCost: 50, unrealizedPnl: 0 })))
    assert.ok(Number.isNaN(F.unrealizedPct({ position: 10, avgCost: 0, unrealizedPnl: 5 })))
    assert.ok(Number.isNaN(F.unrealizedPct({ position: 10, unrealizedPnl: 5 })))
    assert.ok(Number.isNaN(F.unrealizedPct({ position: 10, avgCost: 5 })))
    assert.ok(Number.isNaN(F.unrealizedPct(undefined)))
})
