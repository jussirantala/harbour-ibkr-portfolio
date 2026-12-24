#include "gateway.h"

#include <QDebug>
#include <QDesktopServices>
#include <QDir>
#include <QJsonDocument>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QProcess>
#include <QQmlEngine>
#include <QSslError>
#include <QTimer>
#include <QUrl>

namespace {
const char kHost[] = "127.0.0.1";
const int kPort = 5000;
const int kTimeoutMs = 20000;
// IBKR_PORTFOLIO_DEBUG=1: log method, path, status and size (never response bodies)
const bool kDebug = !qgetenv("IBKR_PORTFOLIO_DEBUG").isEmpty();

// Read-only: GET for data, POST only to these session endpoints (exact path match).
// Order endpoints (/iserver/account/{id}/orders, /iserver/reply/{id}, whatif, ...) can
// never be reached, whatever QML asks for. tests/readonly.test.js checks this list.
const char *const kPostPaths[] = {
    "/iserver/auth/status",
    "/iserver/account",        // selects the account the gateway reports P&L for
    "/iserver/reauthenticate",
    "/tickle",
    "/logout",
};

bool isReadOnlyRequest(const QString &method, const QString &path)
{
    if (method == QLatin1String("GET"))
        return true;
    if (method != QLatin1String("POST"))
        return false;
    for (const char *allowed : kPostPaths)
        if (path == QLatin1String(allowed))
            return true;
    return false;
}
}

Gateway::Gateway(QQmlEngine *engine, QObject *parent)
    : QObject(parent)
    , m_engine(engine)
{
    reloadCertificate();

    connect(&m_nam, &QNetworkAccessManager::sslErrors, this,
            [this](QNetworkReply *reply, const QList<QSslError> &) {
        // only the local gateway, and only its exact certificate
        if (!m_pinned.isNull()
                && reply->url().host() == QLatin1String(kHost)
                && reply->url().port() == kPort
                && reply->sslConfiguration().peerCertificate() == m_pinned)
            reply->ignoreSslErrors();
    });
}

bool Gateway::reloadCertificate()
{
    const QList<QSslCertificate> certs = QSslCertificate::fromPath(
                QDir::homePath() + QStringLiteral("/.local/opt/ibkr-gateway/gateway-cert.pem"));
    const bool wasLoaded = certificateLoaded();
    m_pinned = certs.isEmpty() ? QSslCertificate() : certs.first();
    if (certificateLoaded() != wasLoaded)
        emit certificateLoadedChanged();
    return certificateLoaded();
}

void Gateway::request(const QString &method, const QString &path,
                      const QJSValue &callback, const QJSValue &body)
{
    // path may carry a query string
    const int q = path.indexOf(QLatin1Char('?'));
    const QString apiPath = q < 0 ? path : path.left(q);
    if (!isReadOnlyRequest(method, apiPath)) {
        qWarning().noquote() << "ibkr-portfolio: blocked" << method << apiPath;
        if (callback.isCallable())
            QJSValue(callback).call(QJSValueList() << QJSValue(0) << QJSValue(QJSValue::NullValue)
                                    << QJSValue(QStringLiteral("Blocked: IBKR Portfolio is read-only")));
        return;
    }

    QUrl url;
    url.setScheme(QStringLiteral("https"));
    url.setHost(QLatin1String(kHost));
    url.setPort(kPort);
    url.setPath(QStringLiteral("/v1/api") + apiPath);
    if (q >= 0)
        url.setQuery(path.mid(q + 1));

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("harbour-ibkr-portfolio"));
    req.setRawHeader("Accept", "application/json");

    QNetworkReply *reply = nullptr;
    if (method == QLatin1String("POST")) {
        QByteArray data;
        // JS objects arrive as QJSValue; convert explicitly (a QVariant parameter would wrap them)
        if (!body.isUndefined() && !body.isNull())
            data = QJsonDocument::fromVariant(body.toVariant()).toJson(QJsonDocument::Compact);
        req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        req.setHeader(QNetworkRequest::ContentLengthHeader, data.size()); // Akamai rejects POST without it
        reply = m_nam.post(req, data);
    } else {
        reply = m_nam.get(req);
    }

    QPointer<QNetworkReply> guard(reply);
    QTimer::singleShot(kTimeoutMs, reply, [guard]() {
        if (guard && guard->isRunning())
            guard->abort();
    });

    QJSValue cb = callback;
    connect(reply, &QNetworkReply::finished, this, [this, reply, cb, method, path]() mutable {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray raw = reply->readAll();
        if (kDebug)
            qDebug().noquote() << "ibkr-portfolio:" << method << path << status << raw.size() << "bytes"
                               << (reply->error() != QNetworkReply::NoError ? reply->errorString() : QString());
        QVariant data;
        QJsonParseError perr;
        const QJsonDocument doc = QJsonDocument::fromJson(raw, &perr);
        if (perr.error == QJsonParseError::NoError)
            data = doc.toVariant();
        else if (!raw.isEmpty())
            data = QString::fromUtf8(raw.left(300));
        QString error;
        if (reply->error() != QNetworkReply::NoError && status == 0)
            error = reply->errorString();
        if (!cb.isCallable())
            return;
        cb.call(QJSValueList() << QJSValue(status) << m_engine->toScriptValue(data)
                << QJSValue(error));
    });
}

void Gateway::startService()
{
    QProcess::startDetached(QStringLiteral("systemctl"),
                            QStringList() << QStringLiteral("--user")
                                          << QStringLiteral("start")
                                          << QStringLiteral("ibkr-gateway.service"));
}

void Gateway::openLogin()
{
    QDesktopServices::openUrl(QUrl(QStringLiteral("https://localhost:5000")));
}

bool Gateway::debug() const
{
    return kDebug;
}
