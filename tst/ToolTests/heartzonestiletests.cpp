#include <gtest/gtest.h>

#include "homeform.h"

// What the Heart Zones tile shows of the seconds in each heart rate zone (homeform::heartZoneTimes)

namespace {

const QStringList colors{QStringLiteral("lightsteelblue"), QStringLiteral("green"), QStringLiteral("yellow"),
                         QStringLiteral("orange"), QStringLiteral("red")};

QVariantMap zone(const QVariantMap &times, int number) {
    return times.value(QStringLiteral("zones")).toList().value(number - 1).toMap();
}

} // namespace

TEST(HeartZonesTile, TimesAndPercents) {
    const QVariantMap times = homeform::heartZoneTimes({192, 510, 366, 276, 86}, 4, colors);
    EXPECT_EQ(5, times.value("zones").toList().size());
    EXPECT_EQ(QStringLiteral("Z4"), zone(times, 4).value("name").toString());
    EXPECT_EQ(QStringLiteral("4:36"), zone(times, 4).value("time").toString());
    EXPECT_EQ(QStringLiteral("orange"), zone(times, 4).value("color").toString());
    EXPECT_EQ(36, zone(times, 2).value("percent").toInt());
    EXPECT_EQ(4, times.value("now").toInt());
    EXPECT_EQ(QStringLiteral("4:36"), times.value("nowTime").toString());
    EXPECT_EQ(QStringLiteral("23:50"), times.value("total").toString());
    // zones 2 to 5
    EXPECT_EQ(QStringLiteral("20:38"), times.value("above").toString());
}

TEST(HeartZonesTile, BeforeTheFirstSecond) {
    const QVariantMap times = homeform::heartZoneTimes({0, 0, 0, 0, 0}, 0, colors);
    EXPECT_EQ(0, zone(times, 1).value("percent").toInt());
    EXPECT_EQ(0, times.value("now").toInt());
    EXPECT_EQ(QString(), times.value("nowTime").toString());
    EXPECT_EQ(QStringLiteral("0:00"), times.value("total").toString());
}

TEST(HeartZonesTile, AnHourAndMore) {
    const QVariantMap times = homeform::heartZoneTimes({60, 3700, 0, 0, 0}, 2, colors);
    EXPECT_EQ(QStringLiteral("1:01:40"), times.value("nowTime").toString());
    EXPECT_EQ(QStringLiteral("1:02:40"), times.value("total").toString());
}

TEST(HeartZonesTile, AZoneOutOfRange) {
    EXPECT_EQ(5, homeform::heartZoneTimes({0, 0, 0, 0, 9}, 7, colors).value("now").toInt());
    EXPECT_EQ(0, homeform::heartZoneTimes({0, 0, 0, 0, 9}, -1, colors).value("now").toInt());
}
