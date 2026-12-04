#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/bike.h"

// The CORE sensor sends its temperatures in °C or °F (flag 0x08 of the packet). The session lines, and so the FIT
// file, take coreBodyTemperatureCelsius() / skinTemperatureCelsius(): always °C, because the FIT core temperature
// fields are the native Garmin ones, whose unit is C.

namespace {
class CoreTemperatureCelsiusTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("CoreTemperatureCelsius")};
    bike device;

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
    }
};
} // namespace

TEST_F(CoreTemperatureCelsiusTest, CelsiusSensorKeepsTheValues) {
    device.coreTemperatureCelsius(true);
    device.coreBodyTemperature(37.5);
    device.skinTemperature(33.2);
    EXPECT_DOUBLE_EQ(device.coreBodyTemperatureCelsius(), 37.5);
    EXPECT_DOUBLE_EQ(device.skinTemperatureCelsius(), 33.2);
}

TEST_F(CoreTemperatureCelsiusTest, FahrenheitSensorIsConvertedToCelsius) {
    device.coreTemperatureCelsius(false);
    device.coreBodyTemperature(99.5);
    device.skinTemperature(91.4);
    EXPECT_NEAR(device.coreBodyTemperatureCelsius(), 37.5, 1e-9);
    EXPECT_NEAR(device.skinTemperatureCelsius(), 33.0, 1e-9);
}

TEST_F(CoreTemperatureCelsiusTest, NoReadingStaysZeroInFahrenheit) {
    // skin temperature is optional in the packet: without it the value stays 0, and 0 means "no reading"
    device.coreTemperatureCelsius(false);
    device.coreBodyTemperature(99.5);
    EXPECT_DOUBLE_EQ(device.skinTemperatureCelsius(), 0);
}

TEST_F(CoreTemperatureCelsiusTest, DefaultIsCelsius) {
    device.coreBodyTemperature(37.0);
    EXPECT_DOUBLE_EQ(device.coreBodyTemperatureCelsius(), 37.0);
}
