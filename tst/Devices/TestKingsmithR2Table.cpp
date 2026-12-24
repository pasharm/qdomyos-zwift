#include <gtest/gtest.h>

#include "devices/kingsmithr2treadmill/kingsmithr2treadmill.h"

#include <QByteArray>
#include <QString>

// The KingSmith text protocol is base64 with two symbols swapped. The KS Fit app calculates which two from the
// console's Bluetooth name.

namespace {
QString decode(const QByteArray &frame, const QByteArray &table) {
    const QByteArray plain = QByteArrayLiteral("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=");
    QByteArray base64;
    for (char symbol : frame) {
        const int index = table.indexOf(symbol);
        if (index < 0)
            return QString();
        base64.append(plain.at(index));
    }
    return QString::fromLatin1(QByteArray::fromBase64(base64)).trimmed();
}
} // namespace

// The tables QZ already had.
TEST(KingsmithR2Table, GivesTheSevenKnownTables) {
    const struct {
        const char *name;
        const char *table;
    } known[] = {
        {"KS-R1AC", "SaCw4FGHIJqLhN+P9RVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA2t5078KZ3="},
        {"KS-HDSY-X21C", "ZaCw4FGHIJqLhN+P9RMTU/WcY6ObDdefgEijklmnopQrsBuvVxXz1yA2t5078KS3="},
        {"KS-NGCH-X21C", "0aCw4FGHIJqLhN+P9RVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA2t5Z78KS3="},
        {"KS-HDSC-X21C", "ZaCw4FGHIJqLhN9P+RVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA2t5078KS3="},
        {"KS-NACH-X21C", "iaCw4FGHIJqLhN+P9RVTU/WcY6ObDdefgEZjklmnopQrsBuvMxXz1yA2t5078KS3="},
        {"KS-NGCH-G1C", "ZaCw4FGHIJqLhN+P8RVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA2t5079KS3="},
        {"KS-NACH-MXG", "baCw4FGHIJqLhN+P9RVTU/WcY6OZDdefgEijklmnopQrsBuvMxXz1yA2t5078KS3="},
    };
    for (const auto &console : known)
        EXPECT_EQ(QByteArray(console.table), kingsmithr2treadmill::encryptTableFromName(QString(console.name)))
            << console.name;
}

TEST(KingsmithR2Table, GivesTheTablesOfTheOtherModels) {
    const struct {
        const char *name;
        const char *table;
    } models[] = {
        {"KS-ST-K12PRO", "ZaCw4FGHIJqLhN+P9RVTU/WcY6ObDdefgEijklmnoMQrsBuvpxXz1yA2t5078KS3="},
        {"KS-C2", "SaCw4FGHIJqLhN+P9RVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA2t5078KZ3="},
        {"KS-K9", "ZaCw4FGHIJqLhN+PXRVTU/WcY6ObDdefgEijklmnopQrsBuvMx9z1yA2t5078KS3="},
        {"KS-NACH-GPC", "ZaCw4FGHIJqLhN+P7RVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA2t5098KS3="},
        {"KS-NACH-G1E", "ZaCw4FGHIJqLhN+PtRVTU/WcY6ObDdefgEijklmnopQrsBuvMxXz1yA295078KS3="},
        {"KS-NGCH-G1A", "ZaCw4FGHIJqLhN+PoRVTU/WcY6ObDdefgEijklmn9pQrsBuvMxXz1yA2t5078KS3="},
    };
    for (const auto &model : models)
        EXPECT_EQ(QByteArray(model.table), kingsmithr2treadmill::encryptTableFromName(QString(model.name)))
            << model.name;
}

// These use ENCRYPT_TABLE today and there is no log to say that another table is right.
TEST(KingsmithR2Table, LeavesTheOtherNamesOnTheDefaultTable) {
    for (const char *name : {"KS-HC-R1AA", "KS-HC-R1AC", "KS-X21", "KS-R1AC1", "KS-NACH-X21C-1234", "KS-ST-K12PROX",
                             "ks-nach-x21c", "KS-X21C", ""})
        EXPECT_TRUE(kingsmithr2treadmill::encryptTableFromName(QString(name)).isEmpty()) << name;
}

// Frames from the logs of issues 791, 819, 1031, 1473, 2557 and 2645, without the closing 0x0D.
TEST(KingsmithR2Table, ReadsFramesOfRealConsoles) {
    const struct {
        const char *name;
        const char *frame;
        const char *text;
    } frames[] = {
        {"KS-HDSY-X21C", "dm/XDAlvbiZVhw41", "version 0014"},
        {"KS-NGCH-X21C", "DHJvDHhgUn/ubmlu6yRvdGFs/GlB6V01IFJybm5pbmdTdG/MDX0y", "props RunningTotalTime 4 RunningSteps 5"},
        {"KS-HDSC-X21C", "DHJvDHhg+2/XDm/udFNM6W/kIw4uhCaVdW5uOW5n/GK1YWxUOWylIwk2IFJybm5pbmdTdG/MDXZxhwIgD2aBIwhA",
         "props CurrentSpeed 1.0 RunningTotalTime 97 RunningSteps 102 spm 36"},
        {"KS-NACH-X21C", "DHJvDHhgUn/ubmlu6yRvdGFs/GlB6ViANTI=", "props RunningTotalTime 652"},
        {"KS-NGCH-G1C", "DHJvDHhgUn/ubmlu6yRvdGFs/GlB6VZ5NCaVdW5uOW5nU2RlDHhghTZX", "props RunningTotalTime 94 RunningSteps 102"},
        {"KS-NACH-MXG", "DHJvDHhgUn/uZmlu6yRvdGFs/GlB6VbXhb==", "props RunningTotalTime 20"},
        {"KS-ST-K12PRO", "dm/XDAlvbiZphw41", "version 0014"},
    };
    for (const auto &console : frames)
        EXPECT_EQ(QString(console.text), decode(console.frame, kingsmithr2treadmill::encryptTableFromName(console.name)))
            << console.name;
}

// The same check is used by bluetooth::deviceDiscovered() and DeviceRegistry.
TEST(KingsmithR2Table, TakesTheNewModelsByTheirWholeName) {
    for (const char *name : {"KS-C2", "KS-K9", "KS-NACH-GPC", "KS-NACH-G1E", "KS-NGCH-G1A", "ks-c2", "KS-NGCH-G1C-12"})
        EXPECT_TRUE(kingsmithr2treadmill::isKingsmithR2Name(QString(name))) << name;
    for (const char *name : {"KS-C21", "KS-K9S", "KS-NACH-X55", "KS-NG-X218", "KS-RT-C2", "KS-HD-Z1D", ""})
        EXPECT_FALSE(kingsmithr2treadmill::isKingsmithR2Name(QString(name))) << name;
}

// The new models have no log: a choice in the ftms_treadmill setting still wins for them, not for the old ones.
TEST(KingsmithR2Table, LeavesANewModelChosenAsFtms) {
    EXPECT_FALSE(kingsmithr2treadmill::isKingsmithR2Name("KS-NACH-GPC", "ks-nach-gpc"));
    EXPECT_TRUE(kingsmithr2treadmill::isKingsmithR2Name("KS-NACH-GPC", "Disabled"));
    EXPECT_TRUE(kingsmithr2treadmill::isKingsmithR2Name("KS-NGCH-G1C", "KS-NGCH-G1C"));
}
