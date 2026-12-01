#include <sailfishapp.h>

#include <QGuiApplication>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickView>
#include <QScopedPointer>

#include "gateway.h"

int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    Gateway gateway(view->engine());
    view->rootContext()->setContextProperty(QStringLiteral("gateway"), &gateway);
    view->setSource(SailfishApp::pathToMainQml());
    view->show();
    return app->exec();
}
