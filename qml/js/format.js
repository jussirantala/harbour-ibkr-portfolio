// Number formatting in the device locale (Finnish: "10 405,00").

function valid(v) {
    return v !== undefined && v !== null && v !== "" && isFinite(Number(v))
}

function places(decimals) {
    return decimals === undefined ? 2 : decimals
}

function money(v, decimals) {
    if (!valid(v))
        return "–"
    return Number(v).toLocaleString(Qt.locale(), "f", places(decimals))
}

// sign only when the rounded value is non-zero, so -0.001 never shows as "−0,00"
function signed(v, decimals) {
    if (!valid(v))
        return "–"
    var d = places(decimals)
    var rounded = Math.round(Math.abs(Number(v)) * Math.pow(10, d))
    var sign = rounded === 0 ? "" : Number(v) > 0 ? "+" : "−"
    return sign + money(Math.abs(Number(v)), d)
}

function pct(v) {
    if (!valid(v))
        return ""
    return signed(v, 2) + " %"
}

function qty(v) {
    if (!valid(v))
        return "–"
    var n = Number(v)
    return n.toLocaleString(Qt.locale(), "f", Math.round(n) === n ? 0 : 4)
}

// unrealized P&L as % of cost basis (avgCost already includes the multiplier)
function unrealizedPct(p) {
    if (!p || !valid(p.unrealizedPnl))
        return NaN
    var basis = Math.abs(Number(p.position) * Number(p.avgCost))
    return basis > 0 ? Number(p.unrealizedPnl) / basis * 100 : NaN
}
