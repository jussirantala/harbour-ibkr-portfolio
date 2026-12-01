import QtQuick 2.4
import Sailfish.Silica 1.0
import "../js/format.js" as F

// Candlestick chart with volume. bars: [{t (ms), o, h, l, c, v}]
// Drag across the chart to read a candle's open/high/low/close.
Column {
    id: chart

    property var bars: []
    property string timeFormat: "hh:mm"
    property string currency: ""
    property int decimals: 2
    property int selected: -1
    property color upColor: "#4caf50"
    property color downColor: "#ef5350"

    property real lo: 0
    property real hi: 1
    property real maxVol: 0

    readonly property real axisW: priceMetrics.width + Theme.paddingMedium
    readonly property int count: bars ? bars.length : 0
    readonly property var shown: count ? bars[selected >= 0 ? selected : count - 1] : null

    width: parent ? parent.width : 0

    function css(c, a) {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
    }

    function range() {
        var l = Infinity, h = -Infinity, mv = 0
        var n = bars ? bars.length : 0   // not `count`: its binding may not have updated yet
        for (var i = 0; i < n; ++i) {
            l = Math.min(l, bars[i].l)
            h = Math.max(h, bars[i].h)
            mv = Math.max(mv, bars[i].v || 0)
        }
        if (!isFinite(l)) { l = 0; h = 1 }
        if (h === l) { h += 1; l -= 1 }
        var pad = (h - l) * 0.04
        lo = l - pad
        hi = h + pad
        maxVol = mv
    }

    onBarsChanged: {
        selected = -1
        range()
        canvas.requestPaint()
    }

    // info row: date + OHLC of the selected (or last) candle
    Item {
        width: parent.width
        height: info.height + Theme.paddingSmall
        Label {
            id: info
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            font.pixelSize: Theme.fontSizeExtraSmall
            color: selected >= 0 ? Theme.highlightColor : Theme.secondaryColor
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            text: !shown ? " "
                : Qt.formatDateTime(new Date(shown.t), timeFormat) + "   "
                  + qsTr("O") + " " + F.money(shown.o, decimals) + "  "
                  + qsTr("H") + " " + F.money(shown.h, decimals) + "  "
                  + qsTr("L") + " " + F.money(shown.l, decimals) + "  "
                  + "<font color=\"" + (shown.c >= shown.o ? upColor : downColor) + "\">"
                  + qsTr("C") + " " + F.money(shown.c, decimals) + "</font>"
        }
    }

    Item {
        id: plotArea
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * x
        height: Theme.itemSizeExtraLarge * 2.4

        readonly property real plotW: width - axisW
        readonly property real priceH: height * 0.8   // top 80%: candles, bottom 20%: volume
        readonly property real step: count ? plotW / count : 1

        function yOf(v) { return (hi - v) / (hi - lo) * priceH }

        onWidthChanged: canvas.requestPaint()
        onHeightChanged: canvas.requestPaint()

        TextMetrics {
            id: priceMetrics
            font.pixelSize: Theme.fontSizeTiny
            text: F.money(hi, decimals)
        }

        Canvas {
            id: canvas
            anchors.fill: parent
            renderStrategy: Canvas.Cooperative
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                var count = bars ? bars.length : 0
                var w = plotArea.plotW, ph = plotArea.priceH, st = plotArea.step

                // grid lines at the price labels
                ctx.strokeStyle = css(Theme.secondaryColor, 0.25)
                ctx.lineWidth = 1
                for (var g = 0; g < 3; ++g) {
                    var gy = Math.round(ph * (0.1 + 0.4 * g)) + 0.5
                    ctx.beginPath(); ctx.moveTo(0, gy); ctx.lineTo(w, gy); ctx.stroke()
                }

                var bw = Math.max(1, Math.min(st * 0.7, Theme.paddingLarge))
                for (var i = 0; i < count; ++i) {
                    var b = bars[i]
                    var up = b.c >= b.o
                    var col = up ? upColor : downColor
                    var solid = css(col, 1)
                    var cx = st * (i + 0.5)
                    // volume
                    if (maxVol > 0 && b.v) {
                        var vh = (plotArea.height - ph - 2) * b.v / maxVol
                        ctx.fillStyle = css(col, 0.35)
                        ctx.fillRect(cx - bw / 2, plotArea.height - vh, bw, vh)
                    }
                    // wick
                    ctx.strokeStyle = solid
                    ctx.lineWidth = Math.max(1, Math.round(bw / 6))
                    ctx.beginPath()
                    ctx.moveTo(Math.round(cx) + 0.5, plotArea.yOf(b.h))
                    ctx.lineTo(Math.round(cx) + 0.5, plotArea.yOf(b.l))
                    ctx.stroke()
                    // body
                    var top = plotArea.yOf(Math.max(b.o, b.c))
                    var bh = Math.max(1, plotArea.yOf(Math.min(b.o, b.c)) - top)
                    ctx.fillStyle = solid
                    ctx.fillRect(cx - bw / 2, top, bw, bh)
                }

                // last close
                if (count) {
                    var ly = Math.round(plotArea.yOf(bars[count - 1].c)) + 0.5
                    ctx.strokeStyle = css(Theme.highlightColor, 0.6)
                    ctx.lineWidth = 1
                    ctx.beginPath()
                    for (var x = 0; x < w; x += 8) { ctx.moveTo(x, ly); ctx.lineTo(Math.min(x + 4, w), ly) }
                    ctx.stroke()
                }

                // crosshair
                if (selected >= 0 && selected < count) {
                    var sx = Math.round(st * (selected + 0.5)) + 0.5
                    ctx.strokeStyle = css(Theme.highlightColor, 0.8)
                    ctx.lineWidth = 1
                    ctx.beginPath(); ctx.moveTo(sx, 0); ctx.lineTo(sx, plotArea.height); ctx.stroke()
                }
            }
        }

        // price labels on the right
        Repeater {
            model: 3
            Label {
                x: plotArea.plotW + Theme.paddingSmall
                y: plotArea.priceH * (0.1 + 0.4 * index) - height / 2
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
                text: F.money(hi - (hi - lo) * (0.1 + 0.4 * index), decimals)
            }
        }
        Label {
            visible: count > 0
            x: plotArea.plotW + Theme.paddingSmall
            y: Math.max(0, Math.min(plotArea.priceH - height, (count ? plotArea.yOf(bars[count - 1].c) : 0) - height / 2))
            font.pixelSize: Theme.fontSizeTiny
            font.bold: true
            color: Theme.highlightColor
            text: count ? F.money(bars[count - 1].c, decimals) : ""
        }

        MouseArea {
            width: plotArea.plotW
            height: parent.height
            enabled: count > 0
            function pick(mx) {
                chart.selected = Math.max(0, Math.min(count - 1, Math.floor(mx / plotArea.step)))
                canvas.requestPaint()
            }
            onPressed: pick(mouse.x)
            onPositionChanged: pick(mouse.x)
        }
    }

    // time labels: first, middle, last
    Item {
        x: Theme.horizontalPageMargin
        width: plotArea.plotW
        height: firstTime.height + Theme.paddingSmall
        Label {
            id: firstTime
            font.pixelSize: Theme.fontSizeTiny
            color: Theme.secondaryColor
            text: count ? Qt.formatDateTime(new Date(bars[0].t), timeFormat) : ""
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            font.pixelSize: Theme.fontSizeTiny
            color: Theme.secondaryColor
            text: count > 2 ? Qt.formatDateTime(new Date(bars[Math.floor(count / 2)].t), timeFormat) : ""
        }
        Label {
            anchors.right: parent.right
            font.pixelSize: Theme.fontSizeTiny
            color: Theme.secondaryColor
            text: count > 1 ? Qt.formatDateTime(new Date(bars[count - 1].t), timeFormat) : ""
        }
    }
}
