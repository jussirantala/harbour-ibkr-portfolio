import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/format.js" as F

CoverBackground {
    readonly property var summary: store.summaryFor(store.account)
    readonly property var dayPnl: store.pnlFor(store.account)

    Column {
        anchors {
            left: parent.left; right: parent.right
            margins: Theme.paddingLarge
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -Theme.paddingLarge * 2
        }
        spacing: Theme.paddingSmall

        Label {
            width: parent.width
            text: store.phase === "ready" ? store.accountTitle(store.account) : "IBKR Portfolio"
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
            truncationMode: TruncationMode.Fade
        }
        Label {
            width: parent.width
            text: store.phase === "ready" ? (summary ? F.money(summary.netliq, 0) : "–")
                : store.phase === "login" ? qsTr("Not logged in")
                : store.phase === "competing" ? qsTr("Session in use")
                : store.phase === "error" ? qsTr("Error")
                : qsTr("Connecting")
            font.pixelSize: store.phase === "ready" ? Theme.fontSizeLarge : Theme.fontSizeMedium
            color: Theme.primaryColor
            fontSizeMode: Text.HorizontalFit
            wrapMode: Text.Wrap
        }
        Label {
            visible: store.phase === "ready"
            text: summary ? summary.currency : ""
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeExtraSmall
        }
        Label {
            visible: store.phase === "ready" && !!dayPnl
            text: dayPnl ? qsTr("today %1").arg(F.signed(dayPnl.dpl, 0)) : ""
            color: dayPnl ? app.pnlColor(dayPnl.dpl) : Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    CoverActionList {
        enabled: store.phase === "ready"
        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: store.refresh()
        }
    }
}
