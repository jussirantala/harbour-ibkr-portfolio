TARGET = harbour-ibkr-portfolio

CONFIG += sailfishapp
QT += network

SOURCES += src/main.cpp src/gateway.cpp
HEADERS += src/gateway.h

DISTFILES += qml/harbour-ibkr-portfolio.qml \
    qml/Store.qml \
    qml/pages/*.qml \
    qml/cover/*.qml \
    qml/components/*.qml \
    qml/js/*.js \
    harbour-ibkr-portfolio.desktop \
    rpm/harbour-ibkr-portfolio.spec

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
