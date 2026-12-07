#ifndef IOS_FLOATING_METRICS_H
#define IOS_FLOATING_METRICS_H

#include <QList>
#include <QString>

class iosFloatingMetrics {
public:
    static bool supported();
    static void start();
    static void stop();
    struct Metric {
        QString name;
        QString value;
        QString valueFontColor;
    };
    // Modern look: the dark palette of the chosen theme and accent (colours as QML names them, "#rrggbb").
    // Empty in the classic look, which keeps its own drawing.
    struct Style {
        QString background;
        QString surface;
        QString outline;
        QString text;
        QString muted;
        QString accent;
    };
    static void update(const QList<Metric> &metrics, const QString &emptyLabel, const Style &style = Style());
    static bool running();
};
#endif
