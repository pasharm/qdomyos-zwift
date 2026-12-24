#include <gtest/gtest.h>

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QHostAddress>
#include <QTcpSocket>

#include "Tools/testsettings.h"
#include "devices/dircon/dirconpacket.h"
#include "devices/dircon/dirconprocessor.h"

// The DirCon server replies with an error to a packet that DirconPacket::parse() does not accept. It has to drop
// only that packet: an app can put several requests in one write, and each of them waits for its reply.

namespace {
constexpr quint16 kPort = 46980;
constexpr quint16 kFeature = 0x2ACC;

class DirconServerPacketsTest : public ::testing::Test {
  protected:
    TestSettings settings{QStringLiteral("QZTests"), QStringLiteral("DirconServerPackets")};
    QObject owner;
    QTcpSocket app;

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();

        auto *service = new DirconProcessorService(QStringLiteral("KICKR"), 0x1826, 1);
        service->chars.append(new DirconProcessorCharacteristic(kFeature, DPKT_CHAR_PROP_FLAG_READ,
                                                                QByteArray::fromHex("83140000"), nullptr, service));
        auto *server =
            new DirconProcessor({service}, QStringLiteral("Wahoo KICKR TEST"), kPort, QStringLiteral("0001"),
                                QStringLiteral("00:11:22:33:44:55"), &owner);
        ASSERT_TRUE(server->init());
        app.connectToHost(QHostAddress::LocalHost, kPort);
        ASSERT_TRUE(app.waitForConnected(3000));
    }

    static QByteArray readRequest(int sequence) {
        DirconPacket packet;
        packet.isRequest = true;
        packet.Identifier = DPKT_MSGID_READ_CHARACTERISTIC;
        packet.uuid = kFeature;
        return packet.encode(sequence);
    }

    static QByteArray readReply(int sequence) {
        DirconPacket packet;
        packet.Identifier = DPKT_MSGID_READ_CHARACTERISTIC;
        packet.uuid = kFeature;
        packet.additional_data = QByteArray::fromHex("83140000");
        return packet.encode(sequence);
    }

    // A write with the UUID and no data
    static QByteArray emptyWrite(int sequence) {
        DirconPacket packet;
        packet.isRequest = true;
        packet.Identifier = DPKT_MSGID_WRITE_CHARACTERISTIC;
        packet.uuid = 0x2AD9;
        return packet.encode(sequence);
    }

    static QByteArray errorReply(quint8 identifier, int sequence) {
        DirconPacket packet;
        packet.Identifier = identifier;
        packet.ResponseCode = DPKT_RESPCODE_UNEXPECTED_ERROR;
        return packet.encode(sequence);
    }

    // What the server replies to one write of the app: at least size bytes, or less after 3 seconds
    QByteArray exchange(const QByteArray &data, int size) {
        app.write(data);
        QByteArray reply;
        QElapsedTimer timer;
        timer.start();
        while (reply.size() < size && timer.elapsed() < 3000) {
            QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
            reply.append(app.readAll());
        }
        return reply;
    }
};
} // namespace

TEST_F(DirconServerPacketsTest, AnswersGoodRequestsInOneRead) {
    const QByteArray expected = readReply(1) + readReply(2);
    EXPECT_EQ(exchange(readRequest(1) + readRequest(2), expected.size()).toHex(), expected.toHex());
}

TEST_F(DirconServerPacketsTest, AnswersTheRequestsAfterARejectedOneInTheSameRead) {
    const QByteArray expected = errorReply(DPKT_MSGID_WRITE_CHARACTERISTIC, 1) + readReply(2) + readReply(3);
    EXPECT_EQ(exchange(emptyWrite(1) + readRequest(2) + readRequest(3), expected.size()).toHex(), expected.toHex());
}

TEST_F(DirconServerPacketsTest, AnswersTheRequestAfterAnUnknownMessageInTheSameRead) {
    const QByteArray unknown = QByteArray::fromHex("010801000000");
    const QByteArray expected = errorReply(0x08, 1) + readReply(2);
    EXPECT_EQ(exchange(unknown + readRequest(2), expected.size()).toHex(), expected.toHex());
}

TEST_F(DirconServerPacketsTest, AnswersTheRequestAfterARejectedOneInTheNextRead) {
    const QByteArray error = errorReply(DPKT_MSGID_WRITE_CHARACTERISTIC, 1);
    EXPECT_EQ(exchange(emptyWrite(1), error.size()).toHex(), error.toHex());
    const QByteArray expected = readReply(2);
    EXPECT_EQ(exchange(readRequest(2), expected.size()).toHex(), expected.toHex());
}
