import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../components"
import "../js/format.js" as F

Page {
    id: page
    allowedOrientations: Orientation.All

    property var position
    readonly property var quote: position ? store.quotes[position.conid] : undefined

    // period -> bar size; IBKR allows at most 1000 bars per request
    readonly property var periods: [
        { label: "1D", period: "1d", bar: "5min", fmt: "hh:mm" },
        { label: "1W", period: "1w", bar: "1h", fmt: "d.M. hh:mm" },
        { label: "1M", period: "1m", bar: "1d", fmt: "d.M." },
        { label: "1Y", period: "1y", bar: "1w", fmt: "d.M.yy" },
        { label: "5Y", period: "5y", bar: "1m", fmt: "M/yyyy" }
    ]
    readonly property var current: periods[periodSetting.value] || periods[0]

    property bool loading: false
    property string chartError: ""
    property bool usingUnderlying: false

    ConfigurationValue {
        id: extendedSetting
        key: "/apps/harbour-ibkr-portfolio/extendedHours"
        defaultValue: true
        onValueChanged: page.loadChart()
    }

    ConfigurationValue {
        id: periodSetting
        key: "/apps/harbour-ibkr-portfolio/chartPeriod"
        defaultValue: 2
    }

    // several triggers fire together on open (page completed, period binding, saved period);
    // coalesce them, since IBKR rate-limits history requests (429)
    function loadChart() {
        chartDebounce.restart()
    }

    Timer {
        id: chartDebounce
        interval: 150
        onTriggered: page.doLoadChart(false)
    }

    Timer {
        id: rateLimitRetry
        interval: 2500
        onTriggered: page.doLoadChart(true)
    }

    function doLoadChart(isRetry) {
        if (!position)
            return
        loading = true
        chartError = ""
        var req = current
        var tryConid = function(conid, underlying) {
            store.loadHistory(conid, req.period, req.bar, extendedSetting.value, function(bars, err) {
                if (req.label !== current.label)
                    return // period changed meanwhile
                if (!bars && err.indexOf("429") >= 0 && !isRetry) {
                    rateLimitRetry.start()
                    return
                }
                if ((!bars || !bars.length) && !underlying && position.undConid > 0
                        && position.undConid !== position.conid) {
                    tryConid(position.undConid, true) // CFDs often have no own history
                    return
                }
                loading = false
                usingUnderlying = underlying && !!bars && bars.length > 0
                if (gateway.debug)
                    console.log("ibkr-portfolio chart:", req.label, "bars", bars ? bars.length : 0, "underlying", usingUnderlying, err)
                chart.bars = bars || []
                chartError = bars && bars.length ? "" : (err || qsTr("No chart data"))
            })
        }
        tryConid(position.conid, false)
    }

    Component.onCompleted: loadChart()
    onCurrentChanged: loadChart()

    // keep the intraday chart moving while it is on screen
    Timer {
        interval: 60000
        repeat: true
        running: page.status === PageStatus.Active && store.appActive && periodSetting.value === 0
        onTriggered: loadChart()
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        PullDownMenu {
            busy: loading
            MenuItem {
                text: extendedSetting.value ? qsTr("Regular hours only")
                                            : qsTr("Include pre- and after-market")
                onClicked: extendedSetting.value = !extendedSetting.value
            }
            MenuItem {
                text: qsTr("Reload chart")
                onClicked: loadChart()
            }
        }

        Column {
            id: col
            width: parent.width

            PageHeader {
                title: position.ticker || position.contractDesc
                description: position.fullName || position.name || ""
            }

            // period selector
            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                Repeater {
                    model: periods
                    BackgroundItem {
                        width: parent.width / periods.length
                        height: Theme.itemSizeExtraSmall
                        highlighted: down || index === periodSetting.value
                        onClicked: periodSetting.value = index
                        Label {
                            anchors.centerIn: parent
                            text: modelData.label
                            font.pixelSize: Theme.fontSizeSmall
                            color: index === periodSetting.value ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                }
            }

            Item {
                width: parent.width
                height: chart.height

                CandleChart {
                    id: chart
                    opacity: loading ? 0.4 : 1
                    timeFormat: current.fmt
                    decimals: position.mktPrice >= 1000 ? 0 : position.mktPrice >= 1 ? 2 : 4
                    Behavior on opacity { FadeAnimation {} }
                }
                BusyIndicator {
                    anchors.centerIn: parent
                    running: loading
                    size: BusyIndicatorSize.Medium
                }
                Label {
                    anchors.centerIn: parent
                    visible: !loading && chartError !== ""
                    text: chartError
                    color: Theme.secondaryHighlightColor
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Label {
                visible: usingUnderlying
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: qsTr("Chart shows the underlying instrument")
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
            }

            SectionHeader { text: qsTr("Position") }

            DetailItem { label: qsTr("Contract"); value: position.contractDesc }
            DetailItem { label: qsTr("Type"); value: position.assetClass + (position.type ? " / " + position.type : "") }
            DetailItem { label: qsTr("Quantity"); value: F.qty(position.position) }
            DetailItem { label: qsTr("Price"); value: F.money(position.mktPrice, 4) + " " + position.currency }
            DetailItem {
                label: qsTr("Change today")
                value: quote ? F.pct(quote.chgPct) : "–"
            }
            DetailItem { label: qsTr("Average price"); value: F.money(position.avgPrice, 4) + " " + position.currency }
            DetailItem { label: qsTr("Market value"); value: F.money(position.mktValue) + " " + position.currency }
            DetailItem {
                label: qsTr("Cost basis")
                value: F.money(Math.abs(position.position * position.avgCost)) + " " + position.currency
            }
            DetailItem {
                label: qsTr("Unrealized P&L")
                value: F.signed(position.unrealizedPnl) + " " + position.currency
                       + (isNaN(F.unrealizedPct(position)) ? "" : " (" + F.pct(F.unrealizedPct(position)) + ")")
            }
            DetailItem { label: qsTr("Realized P&L"); value: F.signed(position.realizedPnl) + " " + position.currency }
            DetailItem {
                label: qsTr("Exchange")
                value: position.listingExchange || "–"
                visible: !!position.listingExchange
            }
            DetailItem {
                label: qsTr("Sector")
                value: [position.sector, position.group].filter(function(s) { return !!s }).join(" / ")
                visible: !!position.sector
            }
            DetailItem {
                label: qsTr("Expiry / strike")
                value: (position.expiry || "") + " " + (position.putOrCall || "") + " " + (position.strike || "")
                visible: position.assetClass === "OPT"
            }

            SectionHeader {
                text: qsTr("By account")
                visible: !!position.parts && position.parts.length > 1
            }
            Repeater {
                model: position.parts && position.parts.length > 1 ? position.parts : []
                DetailItem {
                    label: store.accountTitleById(modelData.acctId)
                    value: F.qty(modelData.position) + " · " + F.money(modelData.mktValue, 0) + " " + position.currency
                           + " · " + F.signed(modelData.unrealizedPnl, 0)
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
