#include <gtest/gtest.h>
#include "devices/ftmsrower/ftmsrower.h"
#include "virtualdevices/virtualrower.h"

namespace {
class ReplayRower : public ftmsrower {
public:
    ReplayRower() : ftmsrower(true, true) {}
    void concept2Stroke(const QByteArray &packet) {
        parseConcept2Data(QBluetoothUuid(QStringLiteral("ce060036-43e5-11e4-916c-0800200c9a66")), packet);
    }
    void concept2Idle() {
        parseConcept2Data(QBluetoothUuid(QStringLiteral("ce060031-43e5-11e4-916c-0800200c9a66")), QByteArray(10, '\0'));
    }
    void concept2StrokeData(const QByteArray &packet) {
        parseConcept2Data(QBluetoothUuid(QStringLiteral("ce060035-43e5-11e4-916c-0800200c9a66")), packet);
    }
    void concept2Status(const QByteArray &packet) {
        parseConcept2Data(QBluetoothUuid(QStringLiteral("ce060031-43e5-11e4-916c-0800200c9a66")), packet);
    }
    void ftmsStroke(uint16_t count) { updatePM5StrokeCount(count, PM5StrokeSource::Ftms); }
    void advanceDistance(double km) { Distance += km; }
    void setHardwareDistance(double km) { Distance = km; }
};
uint32_t decodeDistance(const QByteArray &field) {
    return static_cast<uint8_t>(field.at(0)) |
           (static_cast<uint32_t>(static_cast<uint8_t>(field.at(1))) << 8) |
           (static_cast<uint32_t>(static_cast<uint8_t>(field.at(2))) << 16);
}
}

TEST(RowerWorkoutCounters, ReplaysIssue5933AcrossTwoClasses) {
    ReplayRower device;
    virtualrower::FtmsDistance distance;
    // CE060036 notifications from the attached #5933 log, 23 Nov 2026.
    device.concept2Stroke(QByteArray::fromHex("7d b3 02 48 00 24 02 b4 02 00 00 00 46 16 00")); // 20:00:06, 692
    device.concept2Stroke(QByteArray::fromHex("8c b4 02 49 00 26 02 b5 02 00 00 00 47 16 00")); // 20:00:08, 693
    EXPECT_DOUBLE_EQ(693, device.currentStrokesCount().value());
    device.advanceDistance(5.62404); // 20:00:09
    const auto previous = decodeDistance(distance.field(device));
    EXPECT_EQ(5624u, previous);

    device.clearStats(); // start of next QZ workout
    EXPECT_DOUBLE_EQ(0, device.currentStrokesCount().value());
    EXPECT_DOUBLE_EQ(0, device.odometer());
    EXPECT_EQ(previous, decodeDistance(distance.field(device)));

    device.concept2Stroke(QByteArray::fromHex("5a b7 02 17 00 7b 01 b6 02 00 00 00 30 16 00")); // 20:02:01, 694
    EXPECT_DOUBLE_EQ(1, device.currentStrokesCount().value());
    device.advanceDistance(0.00500791); // 20:02:01
    EXPECT_EQ(5629u, decodeDistance(distance.field(device)));

    const auto packet = QByteArray::fromHex("5c be 02 22 00 9f 01 bb 02 00 00 00 39 16 00"); // 20:02:18, 699
    device.concept2Stroke(packet);
    device.concept2Stroke(packet); // duplicate notification
    EXPECT_DOUBLE_EQ(6, device.currentStrokesCount().value());
    device.concept2Stroke(QByteArray::fromHex("50 2d 03 3e 00 00 02 23 03 00 00 00 2a 2a 00")); // 20:07:02, 803
    EXPECT_DOUBLE_EQ(110, device.currentStrokesCount().value());
    device.advanceDistance(0.900035 - 0.00500791);
    EXPECT_NEAR(0.900035, device.odometer(), 1e-8);
    EXPECT_EQ(6524u, decodeDistance(distance.field(device)));
}

TEST(RowerWorkoutCounters, HandlesHardwareResetAndFullDistanceField) {
    ReplayRower device;
    virtualrower::FtmsDistance distance;
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 64 00"));
    device.clearStats();
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 00 00"));
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 01 00"));
    EXPECT_DOUBLE_EQ(1, device.currentStrokesCount().value());
    device.advanceDistance(70.001);
    EXPECT_EQ(70001u, decodeDistance(distance.field(device)));
}

TEST(RowerWorkoutCounters, CountsConcept2StrokesBeforeRowStateAndIgnoresSecondSource) {
    ReplayRower device;
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 64 00"));
    device.clearStats();
    device.concept2Idle();
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 65 00"));
    device.ftmsStroke(101);
    EXPECT_DOUBLE_EQ(1, device.currentStrokesCount().value());
}

TEST(RowerWorkoutCounters, NormalizesFtmsWhenItIsTheFirstPm5StrokeSource) {
    ReplayRower device;
    device.ftmsStroke(100);
    device.clearStats();
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 66 00"));
    device.ftmsStroke(101);
    EXPECT_DOUBLE_EQ(1, device.currentStrokesCount().value());
}

TEST(RowerWorkoutCounters, KeepsVirtualDistanceAcrossHardwareResetAndRebasesOnConnect) {
    ReplayRower device;
    virtualrower::FtmsDistance distance;
    device.setHardwareDistance(5.625);
    EXPECT_EQ(5625u, decodeDistance(distance.field(device)));
    device.clearStats();
    EXPECT_EQ(5625u, decodeDistance(distance.field(device)));
    device.setHardwareDistance(0);
    EXPECT_EQ(5625u, decodeDistance(distance.field(device)));
    device.setHardwareDistance(0.125);
    EXPECT_EQ(5750u, decodeDistance(distance.field(device)));

    device.clearStats();
    distance = virtualrower::FtmsDistance{};
    EXPECT_EQ(0u, decodeDistance(distance.field(device)));
    device.setHardwareDistance(0.375);
    EXPECT_EQ(250u, decodeDistance(distance.field(device)));
}


// Issue #5933, 25 Nov: virtual FTMS frames at 07:04:57 and 07:04:58
// carried 518 then 0 strokes, while distance stayed at 4196 metres.
TEST(RowerWorkoutCounters, KeepsVirtualStrokesAcrossConsecutivePelotonClasses) {
    ReplayRower device;
    virtualrower::FtmsStrokeCount strokes;
    virtualrower::FtmsDistance distance;
    const auto readStrokes = [&]() {
        return strokes.field(device.currentStrokesCount(), 0);
    };

    // Recorded CE060036 frame at 06:41:22, physical counter 518.
    device.concept2Stroke(QByteArray::fromHex("08 08 02 2c 00 c3 01 06 02 00 00 00 ee 14 00"));
    device.advanceDistance(4.19601);
    EXPECT_EQ(QByteArray::fromHex("06 02"), readStrokes());
    EXPECT_EQ(QByteArray::fromHex("64 10 00"), distance.field(device));

    device.clearStats();
    EXPECT_DOUBLE_EQ(0, device.currentStrokesCount().value());
    EXPECT_DOUBLE_EQ(0, device.odometer());
    EXPECT_EQ(QByteArray::fromHex("06 02"), readStrokes());
    EXPECT_EQ(QByteArray::fromHex("64 10 00"), distance.field(device));

    // Recorded CE060036 frame at 07:05:04, physical counter 520.
    device.concept2Stroke(QByteArray::fromHex("2b 0c 02 28 00 b7 01 08 02 00 00 00 c8 14 00"));
    EXPECT_DOUBLE_EQ(2, device.currentStrokesCount().value());
    EXPECT_EQ(QByteArray::fromHex("08 02"), readStrokes());

    // Hardware resets are independent of QZ workout resets.
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 00 00"));
    EXPECT_EQ(QByteArray::fromHex("08 02"), readStrokes());
    device.concept2Stroke(QByteArray::fromHex("00 00 00 00 00 00 00 01 00"));
    EXPECT_EQ(QByteArray::fromHex("09 02"), readStrokes());

    // New FTMS connection starts from the current workout count.
    strokes = virtualrower::FtmsStrokeCount{};
    EXPECT_EQ(QByteArray::fromHex("03 00"), readStrokes());
}

// QZ was closed during a workout and it is continued: Start comes before the first packet of the PM5
TEST(RowerWorkoutCounters, ContinuedWorkoutTellsAKeptStrokeCountFromAResetOne) {
    ReplayRower interrupted;
    interrupted.ftmsStroke(500);
    const auto state = interrupted.workoutState();

    ReplayRower kept;
    kept.resumeWorkout(state, kept.workoutCounters());
    kept.holdResumedWorkout(state);
    kept.ftmsStroke(510);
    EXPECT_DOUBLE_EQ(500, kept.currentStrokesCount().value());
    kept.ftmsStroke(512);
    EXPECT_DOUBLE_EQ(502, kept.currentStrokesCount().value());

    ReplayRower reset;
    reset.resumeWorkout(state, reset.workoutCounters());
    reset.holdResumedWorkout(state);
    reset.ftmsStroke(1);
    EXPECT_DOUBLE_EQ(501, reset.currentStrokesCount().value());
    reset.ftmsStroke(3);
    EXPECT_DOUBLE_EQ(503, reset.currentStrokesCount().value());

    // a zero before the count it kept
    ReplayRower zeroFirst;
    zeroFirst.resumeWorkout(state, zeroFirst.workoutCounters());
    zeroFirst.holdResumedWorkout(state);
    zeroFirst.ftmsStroke(0);
    zeroFirst.ftmsStroke(510);
    EXPECT_DOUBLE_EQ(500, zeroFirst.currentStrokesCount().value());

    // Two pieces before the interruption: the PM5 counted 100 in the second one, QZ 400 in both
    ReplayRower pieces;
    pieces.ftmsStroke(300);
    pieces.ftmsStroke(0);
    pieces.ftmsStroke(100);
    const auto stateOfPieces = pieces.workoutState();
    ReplayRower secondPiece;
    secondPiece.resumeWorkout(stateOfPieces, secondPiece.workoutCounters());
    secondPiece.holdResumedWorkout(stateOfPieces);
    secondPiece.ftmsStroke(105);
    EXPECT_DOUBLE_EQ(400, secondPiece.currentStrokesCount().value());
    secondPiece.ftmsStroke(107);
    EXPECT_DOUBLE_EQ(402, secondPiece.currentStrokesCount().value());
}

// drive and recovery in 0.01 s, distance in 0.01 m
static QByteArray strokePacket(int drive, int recovery, int distance, int count) {
    QByteArray packet(20, '\0');
    packet[7] = static_cast<char>(drive);
    packet[8] = static_cast<char>(recovery & 0xff);
    packet[9] = static_cast<char>(recovery >> 8);
    packet[10] = static_cast<char>(distance & 0xff);
    packet[11] = static_cast<char>(distance >> 8);
    packet[18] = static_cast<char>(count & 0xff);
    packet[19] = static_cast<char>(count >> 8);
    return packet;
}

// CE060035 packets of strokes 4 and 5 from the log of issue 1481, 23 May 2023. The PM5 sends a stroke at the end
// of its drive (the recovery is still the one of the stroke before) and again at the end of its recovery.
TEST(RowerStrokeData, TakesTheRecoveryOfTheSameStroke) {
    ReplayRower device;
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesDistance().value());

    const auto drive4 = QByteArray::fromHex("f4 03 00 e1 00 00 55 59 89 00 89 02 4e 02 70 01 0c 05 04 00");
    const auto recovery4 = QByteArray::fromHex("9b 04 00 0d 01 00 55 59 9b 00 89 02 4e 02 70 01 0c 05 04 00");
    device.concept2StrokeData(drive4);
    device.concept2StrokeData(drive4); // duplicate notification
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_NEAR(6.49, device.currentStrokesDistance().value(), 1e-9);
    device.concept2StrokeData(recovery4);
    EXPECT_NEAR(155.0 / 89.0, device.currentStrokesRatio().value(), 1e-9);
    // 0.89 s and 1.55 s are 24.6 strokes a minute
    EXPECT_NEAR(1.95 - 0.4, device.currentStrokesRatioRange().low, 0.01);
    EXPECT_NEAR(1.95 + 0.7, device.currentStrokesRatioRange().high, 0.01);

    device.concept2StrokeData(QByteArray::fromHex("08 05 00 2b 01 00 64 68 9b 00 e5 02 3a 02 6c 01 d9 05 05 00"));
    EXPECT_NEAR(155.0 / 89.0, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(7.41, device.currentStrokesDistance().value(), 1e-9);
    device.concept2StrokeData(QByteArray::fromHex("a3 05 00 54 01 00 64 68 8f 00 e5 02 3a 02 6c 01 d9 05 05 00"));
    EXPECT_NEAR(143.0 / 104.0, device.currentStrokesRatio().value(), 1e-9);

    // one sample for every stroke
    EXPECT_NEAR((155.0 / 89.0 + 143.0 / 104.0) / 2.0, device.currentStrokesRatio().average(), 1e-9);
    EXPECT_NEAR((6.49 + 7.41) / 2.0, device.currentStrokesDistance().average(), 1e-9);

    device.clearStats();
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().average());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatioRange().low);
    EXPECT_DOUBLE_EQ(0, device.currentStrokesDistance().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesDistance().average());
}

TEST(RowerStrokeData, NoRatioWhileThePm5SendsNoDriveTime) {
    ReplayRower device;
    device.concept2StrokeData(strokePacket(80, 160, 900, 1));
    device.concept2StrokeData(strokePacket(80, 200, 900, 1));
    EXPECT_NEAR(2.5, device.currentStrokesRatio().value(), 1e-9);
    // the monitor shows its drag factor
    device.concept2StrokeData(strokePacket(0, 200, 800, 2));
    device.concept2StrokeData(strokePacket(0, 210, 800, 2));
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatioRange().low);
    EXPECT_NEAR(8.0, device.currentStrokesDistance().value(), 1e-9);
    // such a stroke is not in the average
    EXPECT_NEAR(2.5, device.currentStrokesRatio().average(), 1e-9);
    device.concept2StrokeData(strokePacket(100, 210, 1000, 3));
    device.concept2StrokeData(strokePacket(100, 150, 1000, 3));
    EXPECT_NEAR(1.5, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(2.0, device.currentStrokesRatio().average(), 1e-9);
}

TEST(RowerStrokeData, IgnoresEmptyAndShortPackets) {
    ReplayRower device;
    device.concept2StrokeData(QByteArray(20, '\0')); // the PM5 sends it before the first stroke
    device.concept2StrokeData(QByteArray::fromHex("88 00 00 19 00 00 58 77"));
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesDistance().value());
    EXPECT_NEAR(0.88, device.currentStrokesLength().value(), 1e-9);
}

TEST(RowerStrokeData, FirstStrokeHasNoDriveTime) {
    ReplayRower device;
    // the first stroke of a real PM5: the drive time is 0 in both packets
    device.concept2StrokeData(strokePacket(0, 0, 267, 1));
    device.concept2StrokeData(strokePacket(0, 258, 267, 1));
    EXPECT_NEAR(2.67, device.currentStrokesDistance().value(), 1e-9);
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatio().value());
    EXPECT_DOUBLE_EQ(0, device.currentStrokesRatioRange().low);
}

TEST(RowerStrokeData, ReadsBothBytesAndNoSign) {
    ReplayRower device;
    device.concept2StrokeData(strokePacket(144, 200, 700, 1));
    device.concept2StrokeData(strokePacket(144, 400, 700, 1));
    EXPECT_NEAR(400.0 / 144.0, device.currentStrokesRatio().value(), 1e-9);
    // only the high byte of the count changes: another stroke, still with the recovery of the one before
    device.concept2StrokeData(strokePacket(100, 400, 800, 257));
    EXPECT_NEAR(400.0 / 144.0, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(8.0, device.currentStrokesDistance().value(), 1e-9);
    // without the last byte there is no stroke count
    device.concept2StrokeData(strokePacket(100, 300, 900, 258).left(19));
    EXPECT_NEAR(400.0 / 144.0, device.currentStrokesRatio().value(), 1e-9);
    EXPECT_NEAR(8.0, device.currentStrokesDistance().value(), 1e-9);
}

// what the coaches advise is inside the range at every rate, a rushed or a very long recovery is not
TEST(RowerStrokeData, RangeOfTheRatioFollowsTheStrokeRate) {
    struct Advice {
        double rate;
        double ratio;
        bool inside;
    };
    const Advice advices[] = {{18, 2.5, true},  {20, 2.5, true},  {20, 2.0, true},  {22, 2.0, true},  {24, 2.0, true},
                              {24, 2.6, true},  {26, 1.5, true},  {26, 2.0, true},  {28, 1.5, true},  {28, 2.0, true},
                              {30, 1.2, true},  {34, 1.5, true},  {36, 1.4, true},  {36, 1.0, true},  {10, 2.5, true},
                              {60, 1.0, true},  {20, 3.5, false}, {23, 1.3, false}, {24, 3.2, false}, {36, 2.0, false}};
    for (const Advice &a : advices) {
        const auto range = rower::strokesRatioRange(a.rate);
        EXPECT_EQ(a.inside, a.ratio >= range.low && a.ratio <= range.high) << "1:" << a.ratio << " at " << a.rate;
    }
}

TEST(RowerStrokeData, KeepsTheDragFactorWhenThePm5HasNone) {
    ReplayRower device;
    QByteArray status(19, '\0');
    device.concept2Status(status);
    EXPECT_DOUBLE_EQ(0, device.currentDragFactor().value());
    status[18] = static_cast<char>(190);
    device.concept2Status(status);
    EXPECT_DOUBLE_EQ(190, device.currentDragFactor().value());
    status[18] = 0;
    device.concept2Status(status);
    device.concept2Status(QByteArray(10, '\0'));
    EXPECT_DOUBLE_EQ(190, device.currentDragFactor().value());
}

TEST(RowerWorkoutCounters, RetainsEstimatedStrokesWithoutHardwareCounter) {
    virtualrower::FtmsStrokeCount strokes;
    metric unavailable;
    EXPECT_EQ(QByteArray::fromHex("00 00"), strokes.field(unavailable, 0));
    EXPECT_EQ(QByteArray::fromHex("0c 00"), strokes.field(unavailable, 12));
}

TEST(RowerWorkoutCounters, KeepsVirtualStrokeCountWhenRawHardwareCounterResets) {
    virtualrower::FtmsStrokeCount strokes;
    metric hardware;
    hardware = 518;
    EXPECT_EQ(QByteArray::fromHex("06 02"), strokes.field(hardware, 0));
    hardware = 0;
    EXPECT_EQ(QByteArray::fromHex("06 02"), strokes.field(hardware, 0));
    hardware = 1;
    EXPECT_EQ(QByteArray::fromHex("07 02"), strokes.field(hardware, 0));
}
