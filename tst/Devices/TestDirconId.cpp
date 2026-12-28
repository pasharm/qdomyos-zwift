#include <gtest/gtest.h>

#include <QSet>
#include <QTemporaryDir>
#include <QUrl>

#include "Tools/testsettings.h"
#include "devices/dircon/dirconmanager.h"
#include "homeform.h"
#include "qzsettings.h"

// Zwift tells the DIRCON devices of the network apart by the serial-number of their mDNS record: two QZ with the same
// one are the same device for it.

namespace {
class DirconIdTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("DirconId")};

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
    }

    int savedId() { return QSettings().value(QZSettings::dircon_id, -1).toInt(); }
};
} // namespace

TEST_F(DirconIdTest, IdZeroKeepsTheSerialNumbersOfTheOldVersions) {
    EXPECT_EQ(DirconManager::serialNumber(0, 0), QStringLiteral("0"));
    EXPECT_EQ(DirconManager::serialNumber(0, 1), QStringLiteral("1"));
    EXPECT_EQ(DirconManager::serialNumber(0, 3), QStringLiteral("3"));
}

TEST_F(DirconIdTest, ANegativeIdCountsAsZero) {
    EXPECT_EQ(DirconManager::serialNumber(-5, 1), QStringLiteral("1"));
}

TEST_F(DirconIdTest, TheIdChangesTheSerialNumber) {
    EXPECT_EQ(DirconManager::serialNumber(12, 0), QStringLiteral("120"));
    EXPECT_EQ(DirconManager::serialNumber(12, 3), QStringLiteral("123"));
}

TEST_F(DirconIdTest, ServicesOfDifferentIdsNeverShareASerialNumber) {
    QSet<QString> serials;
    int count = 0;
    for (int id = 0; id < 10000; id++) {
        for (int machine = 0; machine < 4; machine++) {
            serials.insert(DirconManager::serialNumber(id, machine));
            count++;
        }
    }
    EXPECT_EQ(serials.size(), count);
}

TEST_F(DirconIdTest, ALargeIdDoesNotOverflow) {
    EXPECT_EQ(DirconManager::serialNumber(2147483647, 1), QStringLiteral("21474836471"));
}

TEST_F(DirconIdTest, ANewInstallGetsAnIdOnce) {
    DirconManager::chooseIdForNewInstall(true);
    const int id = savedId();
    EXPECT_GE(id, 1);
    EXPECT_LE(id, 9999);

    for (int start = 0; start < 5; start++)
        DirconManager::chooseIdForNewInstall(true);
    EXPECT_EQ(savedId(), id);
}

TEST_F(DirconIdTest, AQzUsedBeforeKeepsItsId) {
    DirconManager::chooseIdForNewInstall(false);
    EXPECT_FALSE(QSettings().contains(QZSettings::dircon_id));
}

TEST_F(DirconIdTest, ASavedZeroStays) {
    settings.qsettings.setValue(QZSettings::dircon_id, 0);
    settings.qsettings.sync();
    DirconManager::chooseIdForNewInstall(true);
    EXPECT_EQ(savedId(), 0);
}

TEST_F(DirconIdTest, ANewProfileKeepsTheIdOfThePhone) {
    settings.qsettings.setValue(QZSettings::dircon_id, 1234);
    settings.qsettings.sync();
    QZSettings::restoreAll();
    EXPECT_EQ(savedId(), 1234);
}

TEST_F(DirconIdTest, ANewProfileWithoutAnIdGetsTheDefault) {
    QZSettings::restoreAll();
    EXPECT_EQ(savedId(), QZSettings::default_dircon_id);
}

namespace {
// Loads a profile file with this id over the saved one
void loadProfileWithId(int id) {
    QTemporaryDir folder;
    const QString path = folder.filePath(QStringLiteral("profile.qzs"));
    {
        QSettings profile(path, QSettings::IniFormat);
        profile.setValue(QZSettings::dircon_id, id);
        profile.setValue(QZSettings::age, 41);
    }
    homeform::loadSettings(QUrl::fromLocalFile(path));
}
} // namespace

TEST_F(DirconIdTest, ALoadedProfileKeepsTheIdOfThePhone) {
    settings.qsettings.setValue(QZSettings::dircon_id, 1234);
    settings.qsettings.sync();
    loadProfileWithId(0);
    EXPECT_EQ(savedId(), 1234);
    loadProfileWithId(77);
    EXPECT_EQ(savedId(), 1234);
    EXPECT_EQ(QSettings().value(QZSettings::age).toInt(), 41); // the rest is loaded
}

TEST_F(DirconIdTest, ALoadedProfileKeepsASavedZero) {
    settings.qsettings.setValue(QZSettings::dircon_id, 0);
    settings.qsettings.sync();
    loadProfileWithId(77);
    EXPECT_EQ(savedId(), 0);
}

TEST_F(DirconIdTest, ALoadedProfileGivesItsIdToAPhoneWithoutOne) {
    loadProfileWithId(77);
    EXPECT_EQ(savedId(), 77);
}
