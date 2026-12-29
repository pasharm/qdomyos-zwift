#include <gtest/gtest.h>

#include <QByteArray>
#include <QStringList>

#include "Tools/testsettings.h"
#include "devices/kettlerclassicbike/kettlerclassicbike.h"

// Runs the control step of update() without a Bluetooth connection and returns what it queued as "function:payload"
struct KettlerClassicPowerTestAccess {
    static QStringList control(kettlerclassicbike &bike) {
        bike.requestQueue.clear();
        bike.enqueueControlRequests();
        return writes(bike);
    }
    static QStringList setup(kettlerclassicbike &bike) {
        bike.enqueueSetupRequests();
        return writes(bike);
    }

  private:
    static QStringList writes(kettlerclassicbike &bike) {
        QStringList writes;
        while (!bike.requestQueue.isEmpty()) {
            const auto request = bike.requestQueue.dequeue();
            if (request.subFunction == kettlerclassicbike::SUB_WRITE)
                writes.append(QString::number(request.function, 16) + QLatin1Char(':') +
                              QString::fromLatin1(request.payload.toHex()));
        }
        return writes;
    }
};

class KettlerClassicPower : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("KettlerClassicPower")};
    void SetUp() override { settings.activate(); }
    static QStringList control(kettlerclassicbike &bike) { return KettlerClassicPowerTestAccess::control(bike); }
};

TEST_F(KettlerClassicPower, TargetPowerSwitchesTheConsoleToPowerMode) {
    kettlerclassicbike bike(false, false, false, 0, 1.0);
    EXPECT_TRUE(control(bike).isEmpty());

    bike.changePower(150);
    EXPECT_EQ(control(bike), QStringList({"7:0000", "a:0096"}));
    bike.changePower(150); // repeated by the app: written again, the mode is not
    EXPECT_EQ(control(bike), QStringList({"a:0096"}));
    EXPECT_TRUE(control(bike).isEmpty()); // one request is written once
    bike.changePower(300);
    EXPECT_EQ(control(bike), QStringList({"a:012c"}));
}

TEST_F(KettlerClassicPower, TargetPowerStaysInTheRangeOfTheConsole) {
    kettlerclassicbike bike(false, false, false, 0, 1.0);
    bike.changePower(0);
    EXPECT_EQ(control(bike), QStringList({"7:0000", "a:0019"})); // 25 W, the default minimum
    bike.changePower(2000);
    EXPECT_EQ(control(bike), QStringList({"a:0258"})); // 600 W, the default maximum
}

TEST_F(KettlerClassicPower, ResistanceGoesBackToLevelMode) {
    kettlerclassicbike bike(false, false, false, 0, 1.0);
    bike.changeResistance(5);
    EXPECT_EQ(control(bike), QStringList({"1b:05"})); // as before, no mode change needed

    bike.changePower(150);
    control(bike);
    bike.changeResistance(6);
    EXPECT_EQ(control(bike), QStringList({"7:0001", "1b:06"}));
    bike.changePower(150);
    EXPECT_EQ(control(bike), QStringList({"7:0000", "a:0096"}));
}

TEST_F(KettlerClassicPower, ReconnectStartsInLevelModeAgain) {
    kettlerclassicbike bike(false, false, false, 0, 1.0);
    bike.changePower(150);
    control(bike);
    EXPECT_EQ(KettlerClassicPowerTestAccess::setup(bike), QStringList({"7:0001"}));
    bike.changePower(150);
    EXPECT_EQ(control(bike), QStringList({"7:0000", "a:0096"}));
}

TEST_F(KettlerClassicPower, NothingIsWrittenWhenResistanceWritesAreOff) {
    kettlerclassicbike bike(true, false, false, 0, 1.0);
    bike.changePower(150);
    EXPECT_TRUE(control(bike).isEmpty());
    bike.changeResistance(5);
    EXPECT_TRUE(control(bike).isEmpty());
}
