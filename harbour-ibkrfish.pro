TARGET = harbour-ibkrfish

CONFIG += sailfishapp
QT += network

SOURCES += src/main.cpp src/gateway.cpp
HEADERS += src/gateway.h

DISTFILES += qml/harbour-ibkrfish.qml \
    qml/Store.qml \
    qml/pages/*.qml \
    qml/cover/*.qml \
    qml/components/*.qml \
    qml/js/*.js \
    harbour-ibkrfish.desktop \
    rpm/harbour-ibkrfish.spec

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
