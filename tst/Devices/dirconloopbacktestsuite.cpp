#include "dirconloopbacktestsuite.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QEventLoop>
#include <QSettings>
#include <QTcpServer>
#include <QTcpSocket>
#include <chrono>
#include <cstdlib>
#include <functional>
#include <future>
#include <iostream>
#include <thread>

#include "Tools/testsettings.h"
#include "devices/dircon/dirconmanager.h"
#include "devices/dircon/wahoodirconbike.h"
#include "devices/dircon/wahoodircontreadmill.h"
#include "devices/fakebike/fakebike.h"
#include "devices/faketreadmill/faketreadmill.h"
#include "qzsettings.h"
#include "virtualdevices/virtualtreadmill.h"

namespace {

bool waitForCondition(const std::function<bool()> &predicate, int timeoutMs) {
    const QDateTime endTime = QDateTime::currentDateTime().addMSecs(timeoutMs);
    while (QDateTime::currentDateTime() < endTime) {
        if (predicate()) {
            return true;
        }
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    }
    return predicate();
}

void configureDirconSettings(TestSettings &testSettings, int serverBasePort, int dirconId) {
    testSettings.qsettings.setValue(QZSettings::dircon_yes, true);
    testSettings.qsettings.setValue(QZSettings::dircon_server_base_port, serverBasePort);
    testSettings.qsettings.setValue(QZSettings::dircon_id, dirconId);
    testSettings.qsettings.setValue(QZSettings::virtual_device_enabled, false);
    testSettings.qsettings.setValue(QZSettings::zwift_play_emulator, false);
    testSettings.qsettings.setValue(QZSettings::rouvy_compatibility, false);
    // Exercise the real subscription handshake instead of permissive unsolicited broadcasts.
    testSettings.qsettings.setValue(QZSettings::wahoo_rgt_dircon, true);
}

DirconDeviceInfo makeDirconDeviceInfo(const QString &name, quint16 port, bool isTreadmill) {
    DirconDeviceInfo deviceInfo;
    deviceInfo.name = name;
    deviceInfo.displayName = name + QStringLiteral(" (DirCon)");
    deviceInfo.address = QStringLiteral("127.0.0.1");
    deviceInfo.port = port;
    deviceInfo.isTreadmill = isTreadmill;
    return deviceInfo;
}

// The session clock must follow the wall clock: neither stand still nor count twice.
void expectElapsedFollowsWallClock(bluetoothdevice &device) {
    const QTime zero(0, 0, 0, 0);
    const int elapsedBefore = zero.secsTo(device.elapsedTime());
    waitForCondition([]() { return false; }, 4000);
    const int elapsedSeconds = zero.secsTo(device.elapsedTime()) - elapsedBefore;
    EXPECT_GE(elapsedSeconds, 3) << "The elapsed time of the DirCon client must advance";
    EXPECT_LE(elapsedSeconds, 5) << "The elapsed time of the DirCon client must not be counted twice";
}

} // namespace

void DirconLoopbackTestSuite::test_fakebike_dircon_server_accepts_wahoodirconbike_client() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-loopback"));
    testSettings.activate();

    constexpr int kServerBasePort = 46000;
    configureDirconSettings(testSettings, kServerBasePort, 1);

    fakebike serverBike(true, true, true);
    DirconManager dirconServer(&serverBike, 4, 1.0);

    const DirconDeviceInfo deviceInfo = makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0001"),
                                                             static_cast<quint16>(kServerBasePort), false);

    wahoodirconbike clientBike(deviceInfo, true, true, 4, 1.0);
    int readySignalCount = 0;
    QObject::connect(&clientBike, &bluetoothdevice::connectedAndDiscovered, &clientBike,
                     [&readySignalCount]() { ++readySignalCount; });

    const bool connected = waitForCondition([&clientBike]() { return clientBike.connected(); }, 5000);
    EXPECT_TRUE(connected) << "DirCon client failed to complete handshake against local fakebike DirCon server";
    EXPECT_EQ(readySignalCount, 1) << "DirCon bike must report readiness exactly once";
    EXPECT_EQ(clientBike.VirtualDevice(), nullptr)
        << "Virtual bike must remain disabled when the virtual-device setting is off";

    // Drive the fakebike with target power to force metric updates on the DirCon server side,
    // then verify the client receives non-zero telemetry through notifications.
    serverBike.changePower(180);

    const bool receivedTelemetry = waitForCondition(
        [&clientBike]() {
            return clientBike.wattsMetric().value() > 0 &&
                   clientBike.currentCadence().value() > 0 &&
                   clientBike.currentSpeed().value() > 0;
        },
        8000);
    EXPECT_TRUE(receivedTelemetry)
        << "DirCon client connected but did not receive expected bike telemetry (watt/cadence/speed)";

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_faketreadmill_dircon_server_accepts_wahoodircontreadmill_client() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-loopback-treadmill"));
    testSettings.activate();

    constexpr int kServerBasePort = 46100;
    constexpr quint16 kTreadmillPortOffset = 3;
    configureDirconSettings(testSettings, kServerBasePort, 7);

    faketreadmill serverTreadmill(true, true, true);
    DirconManager dirconServer(&serverTreadmill, 4, 1.0);

    const DirconDeviceInfo deviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo TREAD 0007"),
                             static_cast<quint16>(kServerBasePort + kTreadmillPortOffset), true);

    wahoodircontreadmill clientTreadmill(deviceInfo, true, true);

    const bool connected = waitForCondition([&clientTreadmill]() { return clientTreadmill.connected(); }, 5000);
    EXPECT_TRUE(connected) << "DirCon treadmill client failed to complete handshake against local fake treadmill";
    EXPECT_EQ(clientTreadmill.VirtualDevice(), nullptr)
        << "Virtual treadmill must remain disabled when the virtual-device setting is off";

    serverTreadmill.changeSpeed(8.5);
    serverTreadmill.changeInclination(4.0, 4.0);

    const bool receivedTelemetry = waitForCondition(
        [&clientTreadmill]() {
            return clientTreadmill.currentSpeed().value() > 0.0 &&
                   clientTreadmill.currentInclination().value() > 0.0;
        },
        8000);
    EXPECT_TRUE(receivedTelemetry)
        << "DirCon treadmill client connected but did not receive expected speed/inclination telemetry";

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_wahoodircontreadmill_creates_virtual_treadmill_when_enabled() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-virtual-treadmill"));
    testSettings.activate();

    constexpr int kServerBasePort = 46300;
    constexpr quint16 kTreadmillPortOffset = 3;
    configureDirconSettings(testSettings, kServerBasePort, 17);

    faketreadmill serverTreadmill(true, true, true);
    DirconManager dirconServer(&serverTreadmill, 4, 1.0);

    // Emulate phone settings without a BLE adapter or a second DirCon server:
    // construct and register the virtual device, but don't start BLE advertising.
    testSettings.qsettings.setValue(QZSettings::dircon_yes, false);
    testSettings.qsettings.setValue(QZSettings::virtual_device_enabled, true);
    testSettings.qsettings.setValue(QZSettings::virtual_device_bluetooth, false);
    testSettings.qsettings.setValue(QZSettings::virtual_device_force_bike, false);

    const DirconDeviceInfo deviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo TREAD 0017"),
                             static_cast<quint16>(kServerBasePort + kTreadmillPortOffset), true);
    wahoodircontreadmill clientTreadmill(deviceInfo, true, true);

    EXPECT_TRUE(waitForCondition([&clientTreadmill]() { return clientTreadmill.connected(); }, 5000))
        << "DirCon treadmill client failed to initialize";
    auto *virtualTreadmill = qobject_cast<virtualtreadmill *>(clientTreadmill.VirtualDevice());
    EXPECT_NE(virtualTreadmill, nullptr)
        << "The DirCon client should register QZ's FTMS virtual treadmill once its handshake completes";

    serverTreadmill.changeSpeed(7.0);
    EXPECT_TRUE(waitForCondition([&clientTreadmill]() { return clientTreadmill.currentSpeed().value() > 0; }, 8000))
        << "The DirCon client must continue receiving telemetry with the virtual treadmill enabled";
    EXPECT_EQ(clientTreadmill.VirtualDevice(), virtualTreadmill)
        << "Repeated telemetry must not replace the already-created virtual treadmill";

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_wahoodirconbike_creates_virtual_bike_when_enabled() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-virtual-bike"));
    testSettings.activate();

    constexpr int kServerBasePort = 46400;
    configureDirconSettings(testSettings, kServerBasePort, 19);

    fakebike serverBike(true, true, true);
    DirconManager dirconServer(&serverBike, 4, 1.0);

    // Exercise the FTMS virtual-bike bridge without BLE advertising or a second DirCon listener.
    testSettings.qsettings.setValue(QZSettings::dircon_yes, false);
    testSettings.qsettings.setValue(QZSettings::virtual_device_enabled, true);
    testSettings.qsettings.setValue(QZSettings::virtual_device_bluetooth, false);

    const DirconDeviceInfo deviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0019"), static_cast<quint16>(kServerBasePort), false);
    wahoodirconbike clientBike(deviceInfo, true, true, 4, 1.0);

    int readySignalCount = 0;
    QObject::connect(&clientBike, &bluetoothdevice::connectedAndDiscovered, &clientBike,
                     [&readySignalCount]() { ++readySignalCount; });

    EXPECT_TRUE(waitForCondition([&clientBike]() { return clientBike.connected(); }, 5000))
        << "DirCon bike client failed to initialize";
    auto *virtualBike = qobject_cast<virtualbike *>(clientBike.VirtualDevice());
    EXPECT_NE(virtualBike, nullptr) << "DirCon bike must expose an FTMS virtual bike when enabled";
    EXPECT_EQ(readySignalCount, 1) << "DirCon bike must report readiness exactly once";

    serverBike.changePower(170);
    EXPECT_TRUE(waitForCondition([&clientBike]() { return clientBike.wattsMetric().value() > 0; }, 8000))
        << "DirCon bike must keep receiving telemetry with its virtual bike enabled";
    EXPECT_EQ(clientBike.VirtualDevice(), virtualBike)
        << "Repeated bike telemetry must not replace the virtual bike";

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_wahoodirconbike_updates_session_metrics() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-bike-metrics"));
    testSettings.activate();

    constexpr int kServerBasePort = 46500;
    configureDirconSettings(testSettings, kServerBasePort, 21);

    fakebike serverBike(true, true, true);
    DirconManager dirconServer(&serverBike, 4, 1.0);

    const DirconDeviceInfo deviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0021"), static_cast<quint16>(kServerBasePort), false);
    wahoodirconbike clientBike(deviceInfo, true, true, 4, 1.0);

    EXPECT_TRUE(waitForCondition([&clientBike]() { return clientBike.connected(); }, 5000))
        << "DirCon bike client failed to initialize";
    serverBike.changePower(180);
    EXPECT_TRUE(waitForCondition([&clientBike]() { return clientBike.wattsMetric().value() > 0; }, 8000))
        << "DirCon bike client did not receive the power";

    expectElapsedFollowsWallClock(clientBike);
    // the fake bike is at 180 W +/- 20%: the client must show the power of the trainer, not an estimate
    EXPECT_GE(clientBike.wattsMetric().value(), 140);
    EXPECT_LE(clientBike.wattsMetric().value(), 220);
    EXPECT_GT(clientBike.currentMETS().value(), 5.0);
    // 2AD2 of QZ has no calories: 4 s at about 180 W are about 1 kcal
    EXPECT_GT(clientBike.calories().value(), 0.0);
    EXPECT_LT(clientBike.calories().value(), 3.0);

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_wahoodircontreadmill_updates_session_metrics() {
    TestSettings testSettings(QStringLiteral("qz-test-org"),
                              QStringLiteral("qz-test-dircon-treadmill-metrics"));
    testSettings.activate();

    constexpr int kServerBasePort = 46600;
    constexpr quint16 kTreadmillPortOffset = 3;
    configureDirconSettings(testSettings, kServerBasePort, 23);

    faketreadmill serverTreadmill(true, true, true);
    DirconManager dirconServer(&serverTreadmill, 4, 1.0);

    const DirconDeviceInfo deviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo TREAD 0023"),
                             static_cast<quint16>(kServerBasePort + kTreadmillPortOffset), true);
    wahoodircontreadmill clientTreadmill(deviceInfo, true, true);

    EXPECT_TRUE(waitForCondition([&clientTreadmill]() { return clientTreadmill.connected(); }, 5000))
        << "DirCon treadmill client failed to initialize";
    serverTreadmill.changeSpeed(10.0);
    serverTreadmill.changeInclination(4.0, 4.0);
    EXPECT_TRUE(waitForCondition(
        [&clientTreadmill]() {
            return clientTreadmill.currentSpeed().value() > 0 && clientTreadmill.currentInclination().value() > 0;
        },
        8000))
        << "DirCon treadmill client did not receive the speed and the inclination";

    expectElapsedFollowsWallClock(clientTreadmill);
    // 2ACD of QZ has no power: the client estimates it from the speed and the inclination
    EXPECT_GT(clientTreadmill.wattsMetric().value(), 0.0);
    EXPECT_GT(clientTreadmill.currentMETS().value(), 1.19);
    EXPECT_GT(clientTreadmill.elevationGain().value(), 0.0);
    EXPECT_GT(clientTreadmill.calories().value(), 0.0);
    EXPECT_LT(clientTreadmill.calories().value(), 5.0);

    // a speed change that repeats the inclination just read must not write it: it would stop an incline still
    // moving. A request for that inclination is written
    const double inclination = clientTreadmill.currentInclination().value();
    clientTreadmill.lastInclination = 9.0;
    clientTreadmill.changeSpeedAndInclination(8.0, inclination);
    EXPECT_EQ(clientTreadmill.lastInclination, 9.0);
    clientTreadmill.changeSpeedAndInclination(8.0, inclination + 1.0);
    EXPECT_EQ(clientTreadmill.lastInclination, inclination + 1.0);
    clientTreadmill.changeInclination(inclination, inclination);
    EXPECT_EQ(clientTreadmill.lastInclination, inclination);

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_session_stands_still_without_data() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-no-data"));
    testSettings.activate();
    configureDirconSettings(testSettings, 46800, 27);

    // nothing listens on this port: the state of an open connection is set by hand, as after a silent Wi-Fi drop
    const auto check = [](auto &client) {
        // the refused connection, before the state is set
        ASSERT_TRUE(waitForCondition(
            [&client]() { return client.tcpSocket->state() == QAbstractSocket::UnconnectedState; }, 5000));
        client.Speed = 10.0;
        client.isConnected = client.initDone = true;
        client.lastRefreshCharacteristicChanged = QDateTime::currentDateTime();
        client.update();
        waitForCondition([]() { return false; }, 500);
        client.update();
        const double withData = client.elapsed.value();
        EXPECT_GT(withData, 0.3);

        client.lastRefreshCharacteristicChanged = QDateTime::currentDateTime().addSecs(-11);
        waitForCondition([]() { return false; }, 500);
        client.update();
        EXPECT_DOUBLE_EQ(client.elapsed.value(), withData) << "Without data the elapsed time must stand still";

        client.lastRefreshCharacteristicChanged = QDateTime::currentDateTime();
        client.update();
        const double caughtUp = client.elapsed.value();
        EXPECT_GT(caughtUp, withData + 0.3) << "With the data back the elapsed time must catch up";

        client.lastRefreshCharacteristicChanged = QDateTime::currentDateTime().addSecs(-11);
        client.paused = true;
        waitForCondition([]() { return false; }, 500);
        client.update();
        client.paused = false;
        client.lastRefreshCharacteristicChanged = QDateTime::currentDateTime();
        client.update();
        EXPECT_LT(client.elapsed.value(), caughtUp + 0.3) << "A pause without data must not be counted";
    };
    wahoodircontreadmill treadmillClient(
        makeDirconDeviceInfo(QStringLiteral("Wahoo TREAD 0027"), 46800, true), true, true);
    check(treadmillClient);
    wahoodirconbike bikeClient(makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0027"), 46800, false), true,
                               true, 4, 1.0);
    check(bikeClient);

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_optional_fields_of_the_ftms_frames() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-frames"));
    testSettings.activate();
    testSettings.qsettings.clear(); // the belt and the calories set below stay on disk after a run
    configureDirconSettings(testSettings, 46700, 25);
    testSettings.qsettings.setValue(QZSettings::heart_ignore_builtin, false);

    // nothing listens on this port: the frames go straight to the parsers
    wahoodircontreadmill treadmillClient(
        makeDirconDeviceInfo(QStringLiteral("Wahoo TREAD 0025"), 46700, true), true, true);
    // 2ACD: speed 10 km/h, inclination 4% and ramp angle, 123 kcal, 120 bpm, 60 s, force 0 N and 250 W
    treadmillClient.parseTreadmillData(
        QByteArray::fromHex("8815e803280017007b0000020a783c000000fa00"));
    EXPECT_DOUBLE_EQ(treadmillClient.currentSpeed().value(), 10.0);
    EXPECT_DOUBLE_EQ(treadmillClient.currentInclination().value(), 4.0);
    EXPECT_DOUBLE_EQ(treadmillClient.KCal.value(), 123.0);
    EXPECT_DOUBLE_EQ(treadmillClient.currentHeart().value(), 120.0);
    // the power of the console is not used: the estimate for 10 km/h at 4 %
    EXPECT_EQ(treadmillClient.watts(75.0), treadmillClient.wattsCalc(75.0, 10.0, 4.0));

    // the frame of QZ itself, downhill: average speed, distance, inclination -2%, 120 bpm, 60 s
    treadmillClient.parseTreadmillData(QByteArray::fromHex("0e05e803e803a70000ecfff5ff783c00"));
    EXPECT_DOUBLE_EQ(treadmillClient.currentInclination().value(), -2.0);
    EXPECT_DOUBLE_EQ(treadmillClient.currentHeart().value(), 120.0);

    // 1 km/h at -3%: the estimate would be negative
    treadmillClient.parseTreadmillData(QByteArray::fromHex("08006400e2ff0000"));
    EXPECT_DOUBLE_EQ(treadmillClient.currentInclination().value(), -3.0);
    EXPECT_EQ(treadmillClient.watts(75.0), 0);

    // the maximum speed setting is followed
    testSettings.qsettings.setValue(QZSettings::treadmill_speed_max, 12.0);
    treadmillClient.isConnected = treadmillClient.initDone = true;
    treadmillClient.changeSpeed(15.0);
    EXPECT_DOUBLE_EQ(treadmillClient.lastSpeed, 12.0);
    treadmillClient.changeSpeed(8.0);
    EXPECT_DOUBLE_EQ(treadmillClient.lastSpeed, 8.0);

    wahoodirconbike bikeClient(makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0025"), 46700, false), true,
                               true, 4, 1.0);
    // 2AD2: speed 10 km/h, 123 kcal, 120 bpm
    bikeClient.parseIndoorBikeData(QByteArray::fromHex("0003e8037b0000020a78"));
    EXPECT_DOUBLE_EQ(bikeClient.KCal.value(), 123.0);
    // calories "not available" (0xFFFF) are no calories
    bikeClient.parseIndoorBikeData(QByteArray::fromHex("0003e803ffffffffff78"));
    EXPECT_DOUBLE_EQ(bikeClient.KCal.value(), 123.0);
    EXPECT_DOUBLE_EQ(bikeClient.currentHeart().value(), 120.0);

    // with a heart rate belt chosen and the calories of the machine ignored, both stay as they are
    testSettings.qsettings.setValue(QZSettings::heart_rate_belt_name, QStringLiteral("HRM 1234"));
    testSettings.qsettings.setValue(QZSettings::kcal_ignore_builtin, true);
    treadmillClient.parseTreadmillData(QByteArray::fromHex("8001e803800000020a00"));
    EXPECT_DOUBLE_EQ(treadmillClient.currentHeart().value(), 120.0);
    EXPECT_NE(treadmillClient.KCal.value(), 128.0);
    bikeClient.parseIndoorBikeData(QByteArray::fromHex("0003e803800000020a00"));
    EXPECT_DOUBLE_EQ(bikeClient.currentHeart().value(), 120.0);
    EXPECT_NE(bikeClient.KCal.value(), 128.0);

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_two_fakebike_dircon_servers_accept_two_wahoodirconbike_clients() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-two-instances"));
    testSettings.activate();

    constexpr int kFirstServerBasePort = 46200;
    constexpr int kSecondServerBasePort = 46210;

    configureDirconSettings(testSettings, kFirstServerBasePort, 11);
    fakebike firstServerBike(true, true, true);
    DirconManager firstDirconServer(&firstServerBike, 4, 1.0);

    configureDirconSettings(testSettings, kSecondServerBasePort, 12);
    fakebike secondServerBike(true, true, true);
    DirconManager secondDirconServer(&secondServerBike, 4, 1.0);

    const DirconDeviceInfo firstDeviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0011"), static_cast<quint16>(kFirstServerBasePort), false);
    const DirconDeviceInfo secondDeviceInfo =
        makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0012"), static_cast<quint16>(kSecondServerBasePort), false);

    wahoodirconbike firstClient(firstDeviceInfo, true, true, 4, 1.0);
    wahoodirconbike secondClient(secondDeviceInfo, true, true, 4, 1.0);

    EXPECT_TRUE(waitForCondition([&firstClient]() { return firstClient.connected(); }, 5000))
        << "First DirCon bike client failed to connect";
    EXPECT_TRUE(waitForCondition([&secondClient]() { return secondClient.connected(); }, 5000))
        << "Second DirCon bike client failed to connect";

    firstServerBike.changePower(170);
    secondServerBike.changePower(220);

    EXPECT_TRUE(waitForCondition([&firstClient]() { return firstClient.wattsMetric().value() > 0; }, 8000))
        << "First DirCon bike client did not receive telemetry";
    EXPECT_TRUE(waitForCondition([&secondClient]() { return secondClient.wattsMetric().value() > 0; }, 8000))
        << "Second DirCon bike client did not receive telemetry";

    testSettings.deactivate();
}

void DirconLoopbackTestSuite::test_clients_skip_a_packet_they_do_not_accept() {
    TestSettings testSettings(QStringLiteral("qz-test-org"), QStringLiteral("qz-test-dircon-skip-packet"));
    testSettings.activate();
    configureDirconSettings(testSettings, 46900, 29);

    // A client that parses the same packet forever never returns to this test: end the whole run instead of hanging
    std::promise<void> finished;
    std::thread watchdog([done = finished.get_future()]() {
        if (done.wait_for(std::chrono::seconds(30)) == std::future_status::timeout) {
            std::cerr << "A DirCon client hangs on a packet it does not accept" << std::endl;
            std::_Exit(EXIT_FAILURE);
        }
    });

    // The reply of a KICKR to a write of the control point: only the UUID, without data
    DirconPacket reply;
    reply.Identifier = DPKT_MSGID_WRITE_CHARACTERISTIC;
    reply.uuid = 0x2AD9;
    const QByteArray writeReply = reply.encode(1);
    EXPECT_EQ(writeReply.size(), DPKT_MESSAGE_HEADER_LENGTH + 16);

    const auto check = [&writeReply](QTcpServer &server, bluetoothdevice &client, quint16 dataUuid) {
        EXPECT_TRUE(waitForCondition([&server]() { return server.hasPendingConnections(); }, 3000));
        QTcpSocket *socket = server.nextPendingConnection();
        if (!socket) {
            return;
        }
        // Indoor Bike Data and Treadmill Data both start with the flags and the speed
        const auto speedFrame = [dataUuid](const char *data) {
            DirconPacket packet;
            packet.Identifier = DPKT_MSGID_UNSOLICITED_CHARACTERISTIC_NOTIFICATION;
            packet.uuid = dataUuid;
            packet.additional_data = QByteArray::fromHex(data);
            return packet.encode(0);
        };

        socket->write(writeReply + speedFrame("0000e803"));
        EXPECT_TRUE(waitForCondition([&client]() { return client.currentSpeed().value() == 10.0; }, 3000))
            << "The packet after the skipped one, in the same read, must be parsed";

        socket->write(writeReply);
        waitForCondition([]() { return false; }, 300);
        socket->write(speedFrame("0000b004"));
        EXPECT_TRUE(waitForCondition([&client]() { return client.currentSpeed().value() == 12.0; }, 3000))
            << "The packet after the skipped one, in the next read, must be parsed";
    };

    {
        QTcpServer server;
        EXPECT_TRUE(server.listen(QHostAddress::LocalHost));
        wahoodirconbike client(makeDirconDeviceInfo(QStringLiteral("Wahoo KICKR 0029"), server.serverPort(), false),
                               true, true, 4, 1.0);
        check(server, client, 0x2AD2);
    }
    {
        QTcpServer server;
        EXPECT_TRUE(server.listen(QHostAddress::LocalHost));
        wahoodircontreadmill client(
            makeDirconDeviceInfo(QStringLiteral("Wahoo TREAD 0029"), server.serverPort(), true), true, true);
        check(server, client, 0x2ACD);
    }

    finished.set_value();
    watchdog.join();
    testSettings.deactivate();
}
