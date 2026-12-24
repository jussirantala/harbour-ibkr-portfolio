import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"

ApplicationWindow {
    id: app

    readonly property color gainColor: "#4caf50"
    readonly property color lossColor: "#ef5350"
    function pnlColor(v) {
        return v > 0 ? gainColor : v < 0 ? lossColor : Theme.secondaryColor
    }

    Store { id: store }

    initialPage: Component { PortfolioPage {} }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations

    Component.onCompleted: store.start()

    // IBKR_PORTFOLIO_DEMO=position|accounts: open that page once the demo data is in (screenshots)
    Connections {
        target: store
        onHasUpdateChanged: {
            if (!store.hasUpdate || !store.demo || app._demoShown)
                return
            app._demoShown = true
            if (gateway.demo === "accounts") {
                pageStack.push(Qt.resolvedUrl("pages/AccountsPage.qml"))
            } else if (gateway.demo === "position") {
                for (var i = 0; i < store.positions.length; ++i)
                    if (store.positions[i].parts && store.positions[i].parts.length > 1) {
                        pageStack.push(Qt.resolvedUrl("pages/PositionPage.qml"), { position: store.positions[i] })
                        break
                    }
            }
        }
    }
    property bool _demoShown: false
}
