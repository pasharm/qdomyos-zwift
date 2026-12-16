#include <gtest/gtest.h>

#include <QByteArray>

#include "Tools/testsettings.h"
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
