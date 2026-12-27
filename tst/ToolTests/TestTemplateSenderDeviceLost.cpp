#include <gtest/gtest.h>

#include <QDir>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QHostAddress>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTimer>
#include <functional>

#include "Tools/testsettings.h"
#include "templateinfosenderbuilder.h"

// A machine chosen in the Gym mode window goes through bluetooth::restart(): the web server of the
// charts has to outlive it
class TemplateSenderDeviceLostTest : public testing::Test {
  protected:
    TemplateSenderDeviceLostTest() : testSettings("Roberto Viola", "QDomyos-Zwift Testing") {}

    void SetUp() override {
#ifndef Q_HTTPSERVER
        GTEST_SKIP() << "built without the web server";
#endif
        testSettings.activate();
        ASSERT_TRUE(folder.isValid());
        ASSERT_TRUE(QDir(folder.path()).mkdir(QStringLiteral("pages")));
        QFile file(folder.filePath(QStringLiteral("pages/chart.htm")));
        ASSERT_TRUE(file.open(QFile::WriteOnly));
        file.write("the chart");
        file.close();

        const QString prefix = QStringLiteral("template_devicelost_QZWS_");
        testSettings.qsettings.setValue(prefix + QStringLiteral("type"), TEMPLATE_TYPE_WEBSERVER);
        testSettings.qsettings.setValue(prefix + QStringLiteral("enabled"), true);
        testSettings.qsettings.setValue(prefix + QStringLiteral("port"), 0); // any free one, saved by the server
        testSettings.qsettings.sync();

        builder.reset(TemplateInfoSenderBuilder::getInstance(QStringLiteral("devicelost"), {folder.path()}));
        testSettings.qsettings.sync();
        port = testSettings.qsettings.value(prefix + QStringLiteral("port")).toInt();
        ASSERT_GT(port, 0);
    }

    void TearDown() override {
        builder.reset();
        if (testSettings.get_active()) {
            testSettings.qsettings.clear();
            testSettings.deactivate();
        }
    }

    static bool waitFor(const std::function<bool()> &done, int ms) {
        QElapsedTimer elapsed;
        elapsed.start();
        while (!done() && elapsed.elapsed() < ms) {
            QEventLoop loop;
            QTimer::singleShot(20, &loop, &QEventLoop::quit);
            loop.exec();
        }
        return done();
    }

    bool pageOpens() {
        QTcpSocket socket;
        socket.connectToHost(QHostAddress::LocalHost, quint16(port));
        if (!waitFor([&socket]() { return socket.state() == QAbstractSocket::ConnectedState; }, 2000))
            return false;
        socket.write("GET /pages/chart.htm HTTP/1.1\r\nHost: localhost\r\n\r\n");
        QByteArray answer;
        return waitFor(
            [&socket, &answer]() {
                answer += socket.readAll();
                return answer.contains("the chart");
            },
            5000);
    }

    TestSettings testSettings;
    QTemporaryDir folder;
    QScopedPointer<TemplateInfoSenderBuilder> builder;
    int port = 0;
};

TEST_F(TemplateSenderDeviceLostTest, ThePagesOpenAfterTheMachineIsLost) {
    ASSERT_TRUE(pageOpens());
    builder->start(nullptr);

    builder->deviceLost();
    EXPECT_TRUE(pageOpens());

    builder->start(nullptr);
    EXPECT_TRUE(pageOpens());
}

TEST_F(TemplateSenderDeviceLostTest, StopClosesTheServer) {
    ASSERT_TRUE(pageOpens());
    builder->stop();
    EXPECT_FALSE(pageOpens());
}
