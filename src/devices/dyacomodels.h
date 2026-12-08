#ifndef DYACOMODELS_H
#define DYACOMODELS_H

#include <QChar>
#include <QString>
#include <QStringList>

// Dyaco (Sole/Spirit/Xterra) FTMS models. The vendor app controls them with standard FTMS
// Control Point commands; their consoles advertise "<model>" or "<model> - XXXX" (XXXX: 4 hex digits).

// Matches the model exactly, so a short model name (R52, E20) does not catch other brands.
inline bool isDyacoModelName(const QString &advertisedName, const QStringList &models) {
    const QString name = advertisedName.trimmed().toUpper();
    for (const QString &model : models) {
        if (name == model)
            return true;
        if (!name.startsWith(model))
            continue;
        QString rest = name.mid(model.length()).trimmed();
        if (!rest.startsWith(QLatin1Char('-')))
            continue;
        rest = rest.mid(1).trimmed();
        if (rest.length() != 4)
            continue;
        bool hex = true;
        for (const QChar c : rest) {
            if (!c.isDigit() && (c < QLatin1Char('A') || c > QLatin1Char('F')))
                hex = false;
        }
        if (hex)
            return true;
    }
    return false;
}

inline const QStringList &dyacoFtmsTreadmills() {
    static const QStringList models = {
        QStringLiteral("TRX1000"), QStringLiteral("TRX2500"), QStringLiteral("TRX5500"), QStringLiteral("XT7.8"),
        QStringLiteral("XT78"), QStringLiteral("XTERRA 3000"), QStringLiteral("XT96"), QStringLiteral("XT98"),
        QStringLiteral("CT850"), QStringLiteral("CT850ENT"), QStringLiteral("XT185"), QStringLiteral("F60"),
        QStringLiteral("TD80"), QStringLiteral("TT9"), QStringLiteral("IPOWER"), QStringLiteral("TR75")};
    return models;
}

inline const QStringList &dyacoFtmsEllipticals() {
    static const QStringList models = {
        QStringLiteral("CE800"), QStringLiteral("CE800ENT"), QStringLiteral("CE850"), QStringLiteral("XS895"),
        QStringLiteral("XE195"), QStringLiteral("XE295"), QStringLiteral("CS800"), QStringLiteral("E20"),
        QStringLiteral("XE395ENT"), QStringLiteral("XE795"), QStringLiteral("FSX3500")};
    return models;
}

inline const QStringList &dyacoFtmsBikes() {
    static const QStringList models = {
        QStringLiteral("XBU55ENT"), QStringLiteral("XBR25"), QStringLiteral("CR800"), QStringLiteral("CR800ENT"),
        QStringLiteral("CU800"), QStringLiteral("CU800ENT"), QStringLiteral("CRS800S"), QStringLiteral("SB4500"),
        QStringLiteral("R52"), QStringLiteral("B54"), QStringLiteral("B74"), QStringLiteral("SB900"),
        QStringLiteral("SB1200"), QStringLiteral("CIC850"), QStringLiteral("XBR95"), QStringLiteral("XBU75"),
        QStringLiteral("XIC600")};
    return models;
}

inline const QStringList &dyacoFtmsRowers() {
    static const QStringList models = {QStringLiteral("SR550"), QStringLiteral("SR500"), QStringLiteral("CSC980"),
                                       QStringLiteral("CSC880"), QStringLiteral("CSC900"), QStringLiteral("CVC800")};
    return models;
}

// Also matched in bluetooth.cpp as consoles without FTMS (5B ... 5D protocol): FTMS only when advertised
inline const QStringList &dyacoFtmsEllipticalsAlsoLegacy() {
    static const QStringList models = {QStringLiteral("XE395"), QStringLiteral("XE895")};
    return models;
}

inline const QStringList &dyacoFtmsBikesAlsoLegacy() {
    static const QStringList models = {QStringLiteral("XBU55")};
    return models;
}

// Sole/Spirit ellipticals already matched by prefix in bluetooth.cpp (soleelliptical without FTMS)
inline bool isDyacoLegacyEllipticalPrefix(const QString &advertisedName) {
    const QString name = advertisedName.toUpper();
    return name.startsWith(QStringLiteral("E55")) || name.startsWith(QStringLiteral("E95")) ||
           name.startsWith(QStringLiteral("E98")) || name.startsWith(QStringLiteral("XG400"));
}

// Sole/Spirit bikes already matched by prefix in bluetooth.cpp (solebike without FTMS)
inline bool isDyacoLegacyBikePrefix(const QString &advertisedName) {
    const QString name = advertisedName.toUpper();
    return name.startsWith(QStringLiteral("LCB")) || name.startsWith(QStringLiteral("LCR")) ||
           name.startsWith(QStringLiteral("R92"));
}

#endif // DYACOMODELS_H
