#ifndef GATEWAY_H
#define GATEWAY_H

#include <QObject>
#include <QJSValue>
#include <QNetworkAccessManager>
#include <QSslCertificate>

class QQmlEngine;

// Thin client for the local IBKR Client Portal Gateway (https://127.0.0.1:5000).
// The gateway serves a self-signed (and long expired) certificate; TLS errors are
// ignored only when the peer certificate equals the one exported from the
// gateway's own keystore (~/.local/opt/ibkr-gateway/gateway-cert.pem).
class Gateway : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool certificateLoaded READ certificateLoaded NOTIFY certificateLoadedChanged)
    Q_PROPERTY(bool debug READ debug CONSTANT)
    // IBKR_PORTFOLIO_DEMO=1|position|accounts: made-up portfolio (live prices) for screenshots
    Q_PROPERTY(QString demo READ demo CONSTANT)
public:
    explicit Gateway(QQmlEngine *engine, QObject *parent = nullptr);

    bool certificateLoaded() const { return !m_pinned.isNull(); }
    bool debug() const;
    QString demo() const { return QString::fromLocal8Bit(qgetenv("IBKR_PORTFOLIO_DEMO")); }

    // callback(status, data, error): status 0 = no connection
    Q_INVOKABLE void request(const QString &method, const QString &path,
                             const QJSValue &callback, const QJSValue &body = QJSValue());
    // re-reads the pinned certificate (it may have been exported after the app started);
    // returns whether one is loaded
    Q_INVOKABLE bool reloadCertificate();
    Q_INVOKABLE void startService();
    Q_INVOKABLE void openLogin();

signals:
    void certificateLoadedChanged();

private:
    QQmlEngine *m_engine;
    QNetworkAccessManager m_nam;
    QSslCertificate m_pinned;
};

#endif
