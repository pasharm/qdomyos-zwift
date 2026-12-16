#include <gtest/gtest.h>

#include <QByteArray>

#include "Tools/testsettings.h"
#include "characteristics/characteristicnotifier2acd.h"
#include "characteristics/characteristicnotifier2ad2.h"
#include "devices/bike.h"
#include "devices/treadmill.h"

// Indoor Bike Data (0x2AD2) that QZ sends to apps over BLE and DirCon: the heart rate field (flags bit 9, plus the
// extra 0 byte kept for Bkool) is present only when there is a heart rate. A 0 heart rate (sensor turned off or
// lost) leaves the field out instead of reporting 0 bpm.

namespace {
template <typename Device> class HeartRateDevice : public Device {
  public:
    void setHeart(double bpm) { this->Heart.setValue(bpm); }
    void setElapsed(double seconds) { this->elapsed.setValue(seconds); }
};

// flags (2) + speed (2) + cadence (2) + resistance (2) + power (2)
constexpr int kFrameWithoutHeart = 10;

template <typename Device> QByteArray indoorBikeData(double bpm) {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-2ad2-heart-rate"));
    testSettings.activate();

    HeartRateDevice<Device> device;
    device.setHeart(bpm);
    CharacteristicNotifier2AD2 notifier(&device);
    QByteArray value;
    EXPECT_EQ(CN_OK, notifier.notify(value));
    return value;
}

template <typename Device> void checkHeartRatePresent() {
    const QByteArray value = indoorBikeData<Device>(140);
    ASSERT_EQ(kFrameWithoutHeart + 2, value.size());
    EXPECT_EQ(0x64, (uint8_t)value.at(0));
    EXPECT_EQ(0x02, (uint8_t)value.at(1));
    EXPECT_EQ(140, (uint8_t)value.at(kFrameWithoutHeart));
    EXPECT_EQ(0, (uint8_t)value.at(kFrameWithoutHeart + 1));
}

template <typename Device> void checkHeartRateAbsent() {
    const QByteArray value = indoorBikeData<Device>(0);
    ASSERT_EQ(kFrameWithoutHeart, value.size());
    EXPECT_EQ(0x64, (uint8_t)value.at(0));
    EXPECT_EQ(0x00, (uint8_t)value.at(1));
}
} // namespace

TEST(IndoorBikeDataHeartRate, BikeWithHeartRate) { checkHeartRatePresent<bike>(); }
TEST(IndoorBikeDataHeartRate, BikeWithoutHeartRate) { checkHeartRateAbsent<bike>(); }
TEST(IndoorBikeDataHeartRate, TreadmillWithHeartRate) { checkHeartRatePresent<treadmill>(); }
TEST(IndoorBikeDataHeartRate, TreadmillWithoutHeartRate) { checkHeartRateAbsent<treadmill>(); }

// Treadmill Data (0x2ACD), the same rule: the heart rate byte (flags bit 8) only when there is a heart rate.
namespace {
// flags (2) + speed (2) + average speed (2, bike_cadence_sensor off by default) + distance (3) + inclination (2)
// + ramp angle (2) + elapsed time (2)
constexpr int kTreadmillFrameWithoutHeart = 15;
constexpr int kTreadmillHeartIndex = 13; // after the ramp angle, before the elapsed time
constexpr int kElapsedSeconds = 65;

QByteArray treadmillData(double bpm) {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-2acd-heart-rate"));
    testSettings.activate();

    HeartRateDevice<treadmill> device;
    device.setHeart(bpm);
    device.setElapsed(kElapsedSeconds); // the last field: it must follow the heart rate, or take its place
    CharacteristicNotifier2ACD notifier(&device);
    QByteArray value;
    EXPECT_EQ(CN_OK, notifier.notify(value));
    return value;
}
} // namespace

TEST(TreadmillDataHeartRate, WithHeartRate) {
    const QByteArray value = treadmillData(140);
    ASSERT_EQ(kTreadmillFrameWithoutHeart + 1, value.size());
    EXPECT_EQ(0x0E, (uint8_t)value.at(0));
    EXPECT_EQ(0x05, (uint8_t)value.at(1));
    EXPECT_EQ(140, (uint8_t)value.at(kTreadmillHeartIndex));
    EXPECT_EQ(kElapsedSeconds, (uint8_t)value.at(kTreadmillHeartIndex + 1));
    EXPECT_EQ(0, (uint8_t)value.at(kTreadmillHeartIndex + 2));
}

TEST(TreadmillDataHeartRate, WithoutHeartRate) {
    const QByteArray value = treadmillData(0);
    ASSERT_EQ(kTreadmillFrameWithoutHeart, value.size());
    EXPECT_EQ(0x0E, (uint8_t)value.at(0));
    EXPECT_EQ(0x04, (uint8_t)value.at(1));
    EXPECT_EQ(kElapsedSeconds, (uint8_t)value.at(kTreadmillHeartIndex)); // the elapsed time took its place
    EXPECT_EQ(0, (uint8_t)value.at(kTreadmillHeartIndex + 1));
}
