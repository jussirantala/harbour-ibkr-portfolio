// Number formatting in the device locale (Finnish: "10 405,00").

function money(v, decimals) {
    if (v === undefined || v === null || isNaN(v))
        return "–"
    return Number(v).toLocaleString(Qt.locale(), "f", decimals === undefined ? 2 : decimals)
}

function signed(v, decimals) {
    if (v === undefined || v === null || isNaN(v))
        return "–"
    return (v > 0 ? "+" : v < 0 ? "−" : "") + money(Math.abs(v), decimals)
}

function pct(v) {
    if (v === undefined || v === null || isNaN(v))
        return ""
    return signed(v, 2) + " %"
}

function qty(v) {
    if (v === undefined || v === null || isNaN(v))
        return "–"
    return Number(v).toLocaleString(Qt.locale(), "f", Math.round(v) === v ? 0 : 4)
}

// unrealized P&L as % of cost basis (avgCost already includes the multiplier)
function unrealizedPct(p) {
    var basis = Math.abs(p.position * p.avgCost)
    return basis > 0 ? p.unrealizedPnl / basis * 100 : NaN
}
