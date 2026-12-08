// Renders the IBKR Portfolio launcher icon: navy disc, white candlesticks, green trend line.
// Usage: make-icons <outdir>   (writes <outdir>/<N>x<N>/harbour-ibkr-portfolio.png)
#include <QDir>
#include <QGuiApplication>
#include <QImage>
#include <QPainter>
#include <QPainterPath>

static bool render(int size, const QString &out)
{
    QImage img(size, size, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing);
    const qreal u = size / 100.0;

    QRadialGradient bg(QPointF(35 * u, 30 * u), 75 * u);
    bg.setColorAt(0, QColor("#24476b"));
    bg.setColorAt(1, QColor("#0f2238"));
    p.setPen(Qt::NoPen);
    p.setBrush(bg);
    p.drawEllipse(QRectF(3 * u, 3 * u, 94 * u, 94 * u));

    // candlesticks: x, wick top, wick bottom, body top, body bottom, rising?
    struct C { qreal x, wt, wb, bt, bb; bool up; };
    const C cs[] = {
        { 27, 52, 76, 58, 70, false },
        { 41, 44, 70, 50, 64, true },
        { 55, 38, 64, 46, 58, false },
        { 69, 24, 54, 30, 46, true },
    };
    for (const C &c : cs) {
        const QColor col = c.up ? QColor("#ffffff") : QColor("#9fb3c8");
        p.setPen(QPen(col, 2.6 * u, Qt::SolidLine, Qt::RoundCap));
        p.drawLine(QPointF(c.x * u, c.wt * u), QPointF(c.x * u, c.wb * u));
        p.setPen(Qt::NoPen);
        p.setBrush(col);
        p.drawRoundedRect(QRectF((c.x - 4.5) * u, c.bt * u, 9 * u, (c.bb - c.bt) * u), 1.5 * u, 1.5 * u);
    }

    // trend line with arrow head
    QPen pen(QColor("#4cd964"), 5 * u, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
    p.setPen(pen);
    p.setBrush(Qt::NoBrush);
    QPainterPath line;
    line.moveTo(20 * u, 80 * u);
    line.lineTo(40 * u, 66 * u);
    line.lineTo(54 * u, 71 * u);
    line.lineTo(78 * u, 42 * u);
    p.drawPath(line);
    QPainterPath head;
    head.moveTo(67 * u, 41 * u);
    head.lineTo(80 * u, 39 * u);
    head.lineTo(79 * u, 53 * u);
    p.drawPath(head);
    p.end();
    return img.save(out);
}

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    if (argc < 2)
        return 2;
    for (int s : { 86, 108, 128, 172 }) {
        const QString dir = QString("%1/%2x%2").arg(argv[1]).arg(s);
        QDir().mkpath(dir);
        if (!render(s, dir + "/harbour-ibkr-portfolio.png"))
            return 1;
    }
    return 0;
}
