#include "devices/freebeatbike/freebeatpower.h"

#include <gtest/gtest.h>

// Reference values are taken from the official Freebeat tablet app tables
// (lit_watt.json, boombike_watt.json) at the same resistance and cadence.

TEST(FreebeatPower, MatchesAppTablesOnGridNodes) {
    EXPECT_NEAR(freebeat::power(freebeat::Model::Lit, 80, 50), 359.0, 0.01);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Boom, 80, 50), 281.1, 0.01);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Lit, 100, 100), 835.0, 0.01);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Boom, 100, 100), 778.9, 0.01);
}

TEST(FreebeatPower, InterpolatesBetweenGridNodes) {
    // app: Lit 36.24 W, Boom 28.96 W at resistance 12 / 40 RPM
    EXPECT_NEAR(freebeat::power(freebeat::Model::Lit, 40, 12), 36.24, 36.24 * 0.025);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Boom, 40, 12), 28.96, 28.96 * 0.025);
    // app: Lit 183.85 W, Boom 138.5 W at resistance 33 / 65 RPM
    EXPECT_NEAR(freebeat::power(freebeat::Model::Lit, 65, 33), 183.85, 183.85 * 0.025);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Boom, 65, 33), 138.5, 138.5 * 0.025);
}

TEST(FreebeatPower, HandlesLimits) {
    EXPECT_EQ(freebeat::power(freebeat::Model::Lit, 0, 50), 0.0);
    EXPECT_EQ(freebeat::power(freebeat::Model::Boom, -5, 50), 0.0);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Boom, 80, 0), freebeat::power(freebeat::Model::Boom, 80, 1), 0.001);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Boom, 80, 150), freebeat::power(freebeat::Model::Boom, 80, 100),
                0.001);
    EXPECT_NEAR(freebeat::power(freebeat::Model::Lit, 220, 50), freebeat::power(freebeat::Model::Lit, 150, 50), 0.001);
}

TEST(FreebeatPower, FindsResistanceForPower) {
    EXPECT_EQ(freebeat::resistanceForPower(freebeat::Model::Lit, 80, 359.0), 50);
    EXPECT_EQ(freebeat::resistanceForPower(freebeat::Model::Boom, 80, 281.1), 50);
    EXPECT_EQ(freebeat::resistanceForPower(freebeat::Model::Lit, 80, 200.0), 22);
    EXPECT_EQ(freebeat::resistanceForPower(freebeat::Model::Boom, 80, 200.0), 33);
    EXPECT_EQ(freebeat::resistanceForPower(freebeat::Model::Boom, 80, 0.0), 1);
    EXPECT_EQ(freebeat::resistanceForPower(freebeat::Model::Boom, 80, 5000.0), 100);
}

TEST(FreebeatPower, SpeedFromCadence) {
    EXPECT_NEAR(freebeat::speedKmh(freebeat::Model::Lit, 40), 14.44, 0.01);
    EXPECT_NEAR(freebeat::speedKmh(freebeat::Model::Boom, 80), 28.75, 0.01);
    EXPECT_EQ(freebeat::speedKmh(freebeat::Model::Lit, 0), 0.0);
}

TEST(FreebeatPower, ModelAndPortFromTabletId) {
    EXPECT_EQ(freebeat::tabletId(QStringLiteral("NHG49K\n"), QStringLiteral("NHG50K")), QStringLiteral("NHG49K"));
    EXPECT_EQ(freebeat::tabletId(QStringLiteral("abc"), QStringLiteral("NHG51K\n")), QStringLiteral("NHG51K"));
    EXPECT_EQ(freebeat::tabletId(QString(), QString()), QString());

    EXPECT_EQ(freebeat::modelFromTabletId(QStringLiteral("NHG51K")), freebeat::Model::Boom);
    EXPECT_EQ(freebeat::modelFromTabletId(QStringLiteral("NHG50K")), freebeat::Model::Lit);
    EXPECT_EQ(freebeat::modelFromTabletId(QString()), freebeat::Model::Lit);

    EXPECT_EQ(freebeat::uartPort(QStringLiteral("NHG49K"), QStringLiteral("/dev/ttyS4")), QStringLiteral("/dev/ttyS0"));
    EXPECT_EQ(freebeat::uartPort(QStringLiteral("NHG50K"), QStringLiteral("/dev/ttyS1")), QStringLiteral("/dev/ttyS4"));
    EXPECT_EQ(freebeat::uartPort(QStringLiteral("NHG51K"), QString()), QStringLiteral("/dev/ttyS4"));
    EXPECT_EQ(freebeat::uartPort(QString(), QStringLiteral(" /dev/ttyUSB0 ")), QStringLiteral("/dev/ttyUSB0"));
    EXPECT_EQ(freebeat::uartPort(QString(), QStringLiteral("com1")), QStringLiteral("/dev/ttyS4"));
    // The port name goes into a root shell command: anything but a plain /dev path is ignored.
    EXPECT_EQ(freebeat::uartPort(QString(), QStringLiteral("/dev/ttyS1;reboot")), QStringLiteral("/dev/ttyS4"));
    EXPECT_EQ(freebeat::uartPort(QString(), QStringLiteral("/dev/tty S1")), QStringLiteral("/dev/ttyS4"));
    EXPECT_EQ(freebeat::uartPort(QString(), QStringLiteral("/dev/../data/x")), QStringLiteral("/dev/ttyS4"));
    EXPECT_EQ(freebeat::uartPort(QString(), QString()), QStringLiteral("/dev/ttyS4"));
}
