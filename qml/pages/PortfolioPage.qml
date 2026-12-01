import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/format.js" as F

Page {
    id: page
    allowedOrientations: Orientation.All

    readonly property var summary: store.summaryFor(store.account)
    readonly property var dayPnl: store.pnlFor(store.account)

    RemorsePopup { id: remorse }

    SilicaListView {
        id: list
        anchors.fill: parent
        model: store.phase === "ready" ? store.positions : []

        PullDownMenu {
            busy: store.busy || store.phase === "starting"
            MenuItem {
                text: qsTr("Log out")
                visible: store.phase === "ready"
                onClicked: remorse.execute(qsTr("Logging out"), function() { store.logout() })
            }
            MenuItem {
                text: qsTr("Log in")
                visible: store.phase === "login"
                onClicked: gateway.openLogin()
            }
            MenuItem {
                text: qsTr("Take over session")
                visible: store.phase === "competing"
                onClicked: store.reauthenticate()
            }
            MenuItem {
                text: qsTr("Retry")
                visible: store.phase === "error"
                onClicked: { store.startAttempts = 0; store.serviceRequested = false; store.phase = "starting"; store.start() }
            }
            MenuItem {
                text: qsTr("Accounts")
                visible: store.phase === "ready" && store.accounts.length > 1
                onClicked: pageStack.push(Qt.resolvedUrl("AccountsPage.qml"))
            }
            MenuItem {
                text: qsTr("Refresh")
                visible: store.phase === "ready"
                onClicked: store.refresh()
            }
        }

        header: Column {
            width: list.width
            visible: store.phase === "ready"
            height: visible ? implicitHeight : 0

            PageHeader {
                title: store.accountTitle(store.account)
                description: store.hasUpdate
                             ? qsTr("Updated %1").arg(Qt.formatTime(store.updated, "hh:mm:ss"))
                             : qsTr("Loading…")
            }

            Item {
                width: parent.width
                height: summaryCol.height + Theme.paddingLarge

                Column {
                    id: summaryCol
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    spacing: Theme.paddingSmall

                    Label {
                        text: qsTr("Net liquidation")
                        color: Theme.secondaryHighlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                    Label {
                        text: summary ? F.money(summary.netliq) + " " + summary.currency : "–"
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeExtraLarge
                    }
                    Row {
                        spacing: Theme.paddingLarge * 2
                        Column {
                            Label { text: qsTr("Today"); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                            Label {
                                text: dayPnl ? F.signed(dayPnl.dpl) : "–"
                                color: dayPnl ? app.pnlColor(dayPnl.dpl) : Theme.secondaryColor
                            }
                        }
                        Column {
                            Label { text: qsTr("Unrealized"); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                            Label {
                                text: dayPnl ? F.signed(dayPnl.upl) : "–"
                                color: dayPnl ? app.pnlColor(dayPnl.upl) : Theme.secondaryColor
                            }
                        }
                        Column {
                            Label { text: qsTr("Cash"); color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall }
                            Label { text: summary ? F.money(summary.cash) : "–" }
                        }
                    }
                }
            }

            SectionHeader {
                text: qsTr("Positions (%1)").arg(store.positions.length)
            }
        }

        delegate: ListItem {
            id: item
            readonly property var p: modelData
            readonly property var quote: store.quotes[p.conid]
            readonly property real upct: F.unrealizedPct(p)
            contentHeight: Theme.itemSizeMedium

            onClicked: pageStack.push(Qt.resolvedUrl("PositionPage.qml"), { position: p })

            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: rightCol.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: p.assetClass === "STK" ? (p.ticker || p.contractDesc)
                                                 : p.contractDesc + "  ·  " + p.assetClass
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    textFormat: Text.StyledText
                    text: F.qty(p.position) + " × " + F.money(p.mktPrice) + " " + p.currency
                          + (p.parts && p.parts.length > 1 ? "  ·  " + (p.parts.length === 1 ? qsTr("1 account") : qsTr("%1 accounts").arg(p.parts.length)) : "")
                          + (quote ? "  ·  <font color=\"" + app.pnlColor(quote.chgPct) + "\">"
                                     + qsTr("today %1").arg(F.pct(quote.chgPct)) + "</font>" : "")
                }
            }

            Column {
                id: rightCol
                anchors {
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    anchors.right: parent.right
                    text: F.money(p.mktValue, 0) + " " + p.currency
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    anchors.right: parent.right
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: app.pnlColor(p.unrealizedPnl)
                    text: F.signed(p.unrealizedPnl, 0) + (isNaN(upct) ? "" : " (" + F.pct(upct) + ")")
                }
            }
        }

        ViewPlaceholder {
            enabled: store.phase !== "ready" || (!store.busy && store.hasUpdate && store.positions.length === 0)
            text: store.phase === "starting" ? qsTr("Connecting to the gateway")
                : store.phase === "login" ? qsTr("Not logged in")
                : store.phase === "competing" ? qsTr("Session in use elsewhere")
                : store.phase === "error" ? qsTr("Something went wrong")
                : qsTr("No positions")
            hintText: store.phase === "starting" ? qsTr("Starting the local IBKR gateway can take about 20 seconds")
                    : store.phase === "login" ? qsTr("Pull down and choose Log in. Approve with IB Key, then come back here.")
                    : store.phase === "competing" ? qsTr("Pull down to take over. This logs out the other session (e.g. IBKR Mobile).")
                    : store.phase === "error" ? store.message
                    : ""
        }

        BusyIndicator {
            anchors.centerIn: parent
            size: BusyIndicatorSize.Large
            running: store.phase === "starting"
            visible: running
            anchors.verticalCenterOffset: Theme.itemSizeExtraLarge * 1.5
        }

        VerticalScrollDecorator {}
    }
}
