import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/format.js" as F

Page {
    id: page
    allowedOrientations: Orientation.All

    SilicaListView {
        id: list
        anchors.fill: parent
        model: store.accountChoices

        header: PageHeader { title: qsTr("Accounts") }

        delegate: ListItem {
            id: item
            readonly property var s: store.summaryFor(modelData)
            // the gateway reports today's P&L only for the selected entry
            readonly property var p: store.pnlFor(modelData)
            readonly property bool current: store.account && modelData.accountId === store.account.accountId
            contentHeight: Theme.itemSizeMedium
            highlighted: down || current

            onClicked: {
                store.selectAccount(modelData.accountId)
                pageStack.pop()
            }

            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: rightCol.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: store.accountTitle(modelData)
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                    font.bold: !!modelData.isAll
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: modelData.isAll ? qsTr("%1 accounts combined").arg(store.accounts.length)
                                          : (modelData.type || "") + (modelData.currency ? " · " + modelData.currency : "")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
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
                    text: s ? F.money(s.netliq) + " " + s.currency : "–"
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    anchors.right: parent.right
                    text: p ? qsTr("today %1").arg(F.signed(p.dpl)) : ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: p ? app.pnlColor(p.dpl) : Theme.secondaryColor
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
