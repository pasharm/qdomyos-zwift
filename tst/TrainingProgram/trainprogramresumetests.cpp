#include <QTemporaryDir>
#include <QThread>
#include <gtest/gtest.h>

#include "Tools/testsettings.h"
#include "devices/bluetooth.h"
#include "qzsettings.h"
#include "trainprogram.h"
#include "workoutimport.h"
#include "zwiftworkout.h"

// A training program goes on after a restart of QZ: trainprogram::state() before it, trainprogram::resume() after it
class TrainProgramResumeTest : public testing::Test {
  protected:
    TestSettings settings{QStringLiteral("Roberto Viola"), QStringLiteral("QDomyos-Zwift Training Program Resume")};
    bluetooth *manager = nullptr;
    QList<double> speeds;  // sent to the treadmill
    QList<int> powers;     // the same
    QList<QString> toasts; // the texts of the steps

    void SetUp() override {
        settings.activate();
        settings.qsettings.clear();
        settings.qsettings.setValue(QZSettings::virtual_device_enabled, false);
        settings.qsettings.setValue(QZSettings::virtual_device_bluetooth, false);
        settings.qsettings.setValue(QZSettings::dircon_yes, false);
        settings.qsettings.setValue(QZSettings::fakedevice_treadmill, true);
        // the program runs although the belt of the fake treadmill stands
        settings.qsettings.setValue(QZSettings::continuous_moving, true);

        discoveryoptions options;
        options.startDiscovery = false;
        options.logs = false;
        manager = new bluetooth(options);
        manager->homeformLoaded = true;
        manager->deviceDiscovered(QBluetoothDeviceInfo(
            QBluetoothUuid(QStringLiteral("b8f79bac-32e5-11ed-a261-0242ac120002")), QStringLiteral("ANY"), 0));
        ASSERT_NE(manager->device(), nullptr);
        ASSERT_EQ(TREADMILL, manager->device()->deviceType());
    }

    void TearDown() override {
        manager->restart();
        delete manager;
        settings.deactivate();
    }

    void listen(trainprogram &program) {
        speeds.clear();
        powers.clear();
        toasts.clear();
        QObject::connect(&program, &trainprogram::changeSpeed, [this](double speed) { speeds.append(speed); });
        QObject::connect(&program, &trainprogram::changePower, [this](int32_t power) { powers.append(power); });
        QObject::connect(&program, &trainprogram::toastRequest, [this](QString text) { toasts.append(text); });
    }

    static trainrow step(int seconds, double speed) {
        trainrow row;
        row.duration = QTime(0, 0, 0).addSecs(seconds);
        row.speed = speed;
        row.forcespeed = true;
        return row;
    }

    static QList<trainrow> threeSteps() { return {step(60, 8), step(60, 12), step(60, 10)}; }

    // the place 20 s into the second step
    static trainprogram::State secondStep(const QList<trainrow> &rows) {
        trainprogram::State s;
        s.rows = rows;
        s.loadedRows = rows;
        s.ticks = 80;
        s.currentStep = 1;
        s.stepElapsed = 20;
        return s;
    }
};

TEST_F(TrainProgramResumeTest, GoesOnFromTheStepItWasIn) {
    trainprogram before(threeSteps(), manager);
    before.restart();
    before.increaseElapsedTime(79);
    before.scheduler();
    const trainprogram::State place = before.state();
    ASSERT_EQ(1, place.currentStep);
    EXPECT_EQ(80, place.ticks);
    EXPECT_EQ(79, place.offset);

    trainprogram after(QList<trainrow>(), manager);
    listen(after);
    after.resume(place);
    EXPECT_TRUE(after.isStarted());
    EXPECT_TRUE(after.isHeld());
    EXPECT_EQ(1, after.currentRowIndex());
    EXPECT_EQ(QTime(0, 1, 40), after.remainingTime());

    // the workout waits for Start: nothing is sent, the place stays
    manager->device()->setPaused(true);
    after.scheduler();
    EXPECT_TRUE(speeds.isEmpty());
    EXPECT_EQ(80, after.state().ticks);

    // Start: the target of the interrupted step, once
    manager->device()->setPaused(false);
    after.scheduler();
    EXPECT_EQ(QList<double>{12}, speeds);
    EXPECT_FALSE(after.isHeld());
    EXPECT_EQ(1, after.currentRowIndex());
    after.scheduler();
    EXPECT_EQ(QList<double>{12}, speeds);
}

TEST_F(TrainProgramResumeTest, TheNextStepComesWhenItWouldHave) {
    trainprogram program(QList<trainrow>(), manager);
    listen(program);
    program.resume(secondStep(threeSteps()));
    program.scheduler();
    // the second step ends at 120; some seconds over: calls in a row look like a timer that is early to the scheduler
    program.increaseElapsedTime(45);
    program.scheduler();
    EXPECT_EQ(2, program.currentRowIndex());
    EXPECT_EQ((QList<double>{12, 10}), speeds);
}

TEST_F(TrainProgramResumeTest, TheFirstStepIsSentOnce) {
    trainprogram::State place;
    place.rows = place.loadedRows = threeSteps();
    trainprogram program(QList<trainrow>(), manager);
    listen(program);
    program.resume(place); // cut off before the first second of the program
    program.scheduler();
    EXPECT_EQ(0, program.currentRowIndex());
    EXPECT_EQ(QList<double>{8}, speeds);
}

TEST_F(TrainProgramResumeTest, TheOdometerOfTheWorkoutIsNotADistanceOfTheStep) {
    QList<trainrow> rows = threeSteps();
    rows[1].duration = QTime(0, 0, 0);
    rows[1].distance = 1.0;
    trainprogram::State place = secondStep(rows);
    place.currentStepDistance = 0.4;
    trainprogram program(QList<trainrow>(), manager);
    program.resume(place);

    // the totals of the interrupted workout come back after the program has been created
    metric::State distance;
    distance.value = 5;
    manager->device()->resumeWorkout({{QStringLiteral("distance"), distance}}, manager->device()->workoutCounters());
    ASSERT_NEAR(5, manager->device()->odometer(), 1e-6);

    program.scheduler();
    EXPECT_EQ(1, program.currentRowIndex());
    EXPECT_NEAR(0.4, program.state().currentStepDistance, 1e-6);
}

TEST_F(TrainProgramResumeTest, TheTimeOfTheStepGoesOn) {
    trainprogram program(QList<trainrow>(), manager);
    program.resume(secondStep(threeSteps()));
    EXPECT_EQ(20, program.state().stepElapsed);
    program.scheduler();
    EXPECT_NEAR(20, program.state().stepElapsed, 1);
}

TEST_F(TrainProgramResumeTest, TheWaitForStartIsNotAPartOfTheStep) {
    QList<trainrow> rows = threeSteps();
    rows[1].waitForLap = true; // its length is the time since it began
    trainprogram program(QList<trainrow>(), manager);
    listen(program);
    program.resume(secondStep(rows));
    manager->device()->setPaused(true);
    QThread::msleep(2100);
    program.scheduler();
    EXPECT_EQ(20, program.currentRowElapsedSeconds());
    EXPECT_EQ(20, program.state().stepElapsed) << "cut off once more before Start";
    EXPECT_TRUE(program.isHeld());

    manager->device()->setPaused(false);
    program.scheduler();
    EXPECT_EQ(QList<double>{12}, speeds);
    EXPECT_NEAR(20, program.currentRowElapsedSeconds(), 1);
    ASSERT_TRUE(program.advanceLapButtonStep());
    EXPECT_EQ(2, program.currentRowIndex());
    EXPECT_EQ((QList<double>{12, 10}), speeds);
}

TEST_F(TrainProgramResumeTest, LapBeforeStart) {
    QList<trainrow> rows = threeSteps();
    rows[1].waitForLap = true;
    trainprogram program(QList<trainrow>(), manager);
    program.resume(secondStep(rows));
    manager->device()->setPaused(true);
    QThread::msleep(2100);
    ASSERT_TRUE(program.advanceLapButtonStep());
    EXPECT_EQ(2, program.currentRowIndex());
    EXPECT_EQ(QTime(0, 0, 20), program.rows.at(1).duration);
    EXPECT_EQ(0, program.currentRowElapsedSeconds());
    EXPECT_TRUE(program.isHeld());
}

TEST_F(TrainProgramResumeTest, ATextAlreadyShownIsNotShownAgain) {
    QList<trainrow> rows = threeSteps();
    trainrow::TextEvent shown, next;
    shown.message = QStringLiteral("faster");
    next.timeoffset = 40;
    next.message = QStringLiteral("last seconds");
    rows[0].textEvents = {shown, next};
    trainprogram before(rows, manager);
    listen(before);
    before.restart();
    before.scheduler(); // the first call starts the step
    before.scheduler();
    ASSERT_EQ(QList<QString>{shown.message}, toasts);

    trainprogram after(QList<trainrow>(), manager);
    listen(after);
    after.resume(before.state());
    after.scheduler();
    EXPECT_TRUE(toasts.isEmpty());
}

// The time of a step runs in a pause too, but its texts wait for the end of the pause
TEST_F(TrainProgramResumeTest, ATextThatCameDueInAPauseIsShown) {
    QList<trainrow> rows = threeSteps();
    trainrow::TextEvent shown, due;
    shown.timeoffset = 5;
    shown.message = QStringLiteral("faster");
    due.timeoffset = 15;
    due.message = QStringLiteral("last seconds");
    rows[1].textEvents = {shown, due};
    trainprogram::State place = secondStep(rows); // 20 s into the step
    place.shownTextEvents = {QStringLiteral("1:0")};
    trainprogram program(QList<trainrow>(), manager);
    listen(program);
    program.resume(place);
    program.scheduler();
    EXPECT_EQ(QList<QString>{due.message}, toasts);
}

TEST_F(TrainProgramResumeTest, ThePowerTheUserAddedStays) {
    QList<trainrow> rows = threeSteps();
    for (trainrow &row : rows) {
        row.speed = -1;
        row.forcespeed = false;
        row.power = 200;
    }
    trainprogram before(rows, manager);
    before.restart();
    ASSERT_TRUE(before.adjustPowerOffsetForTrainingProgram(10));

    trainprogram after(QList<trainrow>(), manager);
    listen(after);
    after.resume(before.state());
    EXPECT_EQ(10, after.powerOffsetForTrainingProgram());
    after.scheduler();
    EXPECT_EQ(210, powers.value(0));
    ASSERT_TRUE(after.adjustPowerOffsetForTrainingProgram(5));
    EXPECT_EQ(215, after.currentRow().power);
    // the next workout with it starts from the program as it was opened
    after.restart();
    EXPECT_EQ(200, after.currentRow().power);
    EXPECT_FALSE(after.isHeld());
}

TEST_F(TrainProgramResumeTest, WithoutARunningProgramThereIsNoPlace) {
    trainprogram program(threeSteps(), manager);
    EXPECT_TRUE(program.state().isEmpty()) << "opened, not started";
    program.restart();
    EXPECT_FALSE(program.state().isEmpty());
    program.clearRows();
    EXPECT_TRUE(program.state().isEmpty()) << "stopped";

    // a place that is not in the program changes nothing
    trainprogram::State place = secondStep(threeSteps());
    place.currentStep = 3;
    trainprogram other(QList<trainrow>(), manager);
    other.resume(place);
    EXPECT_FALSE(other.isStarted());
    EXPECT_TRUE(other.rows.isEmpty());
}

TEST(TrainProgramStepsTest, ARampIsOneStep) {
    trainrow plain, rampStart, rampRest;
    rampRest.rampElapsed = QTime(0, 0, 1);
    const QList<trainrow> rows = {plain, rampStart, rampRest, rampRest, plain};
    EXPECT_EQ(3, trainprogram::logicalSteps(rows, rows.size()));
    EXPECT_EQ(2, trainprogram::logicalSteps(rows, 4));
    EXPECT_EQ(0, trainprogram::logicalSteps(rows, 0));
}

// Ramps: loadXML() splits an interval that goes gradually from one value to another into rows, compactRamps() gives the
// interval back to the Workout Editor
namespace {
QList<trainrow> savedAndLoaded(const trainrow &row, BLUETOOTH_TYPE type) {
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("ramp.xml"));
    EXPECT_TRUE(trainprogram::saveXML(file, {row}, type));
    return trainprogram::loadXML(file, type);
}

// The rows follow each other without a gap and take the whole interval
void expectWholeInterval(const QList<trainrow> &rows, int seconds) {
    int elapsed = 0;
    for (const trainrow &row : rows) {
        const int length = QTime(0, 0, 0).secsTo(row.duration);
        EXPECT_GT(length, 0);
        EXPECT_EQ(elapsed, QTime(0, 0, 0).secsTo(row.rampElapsed));
        elapsed += length;
        EXPECT_EQ(seconds - elapsed, QTime(0, 0, 0).secsTo(row.rampDuration));
    }
    EXPECT_EQ(seconds, elapsed);
}
} // namespace

TEST(TrainProgramRampTest, ASpeedRampTakesItsWholeTime) {
    // 100 s in 60 steps of 0.1 km/h came out 61 s long
    for (int seconds : {1, 2, 45, 60, 61, 95, 100, 119, 180, 300}) {
        trainrow row;
        row.duration = QTime(0, 0, 0).addSecs(seconds);
        row.speed = 8;
        row.rampSpeedTo = 14;
        const QList<trainrow> rows = savedAndLoaded(row, TREADMILL);
        expectWholeInterval(rows, seconds);
        EXPECT_DOUBLE_EQ(8, rows.first().speed);
        EXPECT_TRUE(rows.first().forcespeed);
        if (seconds > 1) {
            EXPECT_DOUBLE_EQ(14, rows.last().speed);
        }
    }
}

TEST(TrainProgramRampTest, APowerRampIsSplitAsBefore) {
    trainrow row;
    row.duration = QTime(0, 2, 0);
    row.rampPowerFromOriginal = 100;
    row.rampPowerToOriginal = 200;
    QList<trainrow> rows = savedAndLoaded(row, BIKE);
    expectWholeInterval(rows, 120);
    ASSERT_EQ(100, rows.size());
    EXPECT_EQ(100, rows.first().power);
    EXPECT_EQ(199, rows.last().power);
    EXPECT_EQ(QTime(0, 0, 2), rows.at(4).duration); // the 20 s left over are spread

    // fewer seconds than watts: it was a second short
    row.duration = QTime(0, 0, 50);
    rows = savedAndLoaded(row, BIKE);
    expectWholeInterval(rows, 50);
    EXPECT_EQ(200, rows.last().power);
}

TEST(TrainProgramRampTest, SeveralTargetsRampInOneInterval) {
    trainrow row;
    row.duration = QTime(0, 5, 0);
    row.speed = 10;
    row.rampSpeedTo = 5;
    row.inclination = 6;
    row.rampInclinationTo = -1;
    const QList<trainrow> rows = savedAndLoaded(row, TREADMILL);
    expectWholeInterval(rows, 300); // the interval once, not once for each target
    EXPECT_DOUBLE_EQ(5, rows.last().speed);
    EXPECT_DOUBLE_EQ(-1, rows.last().inclination);
    for (int i = 1; i < rows.size(); i++) {
        EXPECT_LE(rows.at(i).speed, rows.at(i - 1).speed);
        EXPECT_LE(rows.at(i).inclination, rows.at(i - 1).inclination);
    }
}

TEST(TrainProgramRampTest, ResistanceAndCadenceGoByWholeNumbers) {
    trainrow row;
    row.duration = QTime(0, 1, 50);
    row.resistance = 15;
    row.rampResistanceTo = 25;
    QList<trainrow> rows = savedAndLoaded(row, BIKE);
    expectWholeInterval(rows, 110);
    ASSERT_EQ(11, rows.size()); // each level as long as the others
    for (int i = 0; i < rows.size(); i++) {
        EXPECT_EQ(15 + i, rows.at(i).resistance);
        EXPECT_EQ(QTime(0, 0, 10), rows.at(i).duration);
    }

    trainrow cadence;
    cadence.duration = QTime(0, 0, 30);
    cadence.cadence = 90;
    cadence.rampCadenceTo = 80;
    rows = savedAndLoaded(cadence, ROWING);
    expectWholeInterval(rows, 30);
    EXPECT_EQ(90, rows.first().cadence);
    EXPECT_EQ(80, rows.last().cadence);
}

TEST(TrainProgramRampTest, TheEditorGetsTheIntervalBack) {
    trainrow row;
    row.duration = QTime(0, 1, 40);
    row.speed = 6.5;
    row.rampSpeedTo = 10.2;
    row.inclination = 1;
    row.rampInclinationTo = 4.3;
    trainrow::TextEvent name, later;
    name.message = QStringLiteral("Warm up");
    later.timeoffset = 70;
    later.message = QStringLiteral("30 seconds left");
    row.textEvents = {name, later};
    trainrow plain;
    plain.duration = QTime(0, 1, 0);
    plain.speed = 10.2;
    trainrow power;
    power.duration = QTime(0, 0, 30);
    power.rampPowerFromOriginal = 0.5;
    power.rampPowerToOriginal = 0.75;
    power.rampIsFtpFraction = true;

    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("ramp.xml"));
    // the same ramp twice in a row stays two intervals
    ASSERT_TRUE(trainprogram::saveXML(file, {row, row, plain, power, power}, TREADMILL));
    const QList<trainrow> rows = trainprogram::compactRamps(trainprogram::loadXML(file, TREADMILL));
    ASSERT_EQ(5, rows.size());
    for (int i : {0, 1}) {
        EXPECT_EQ(row.duration, rows.at(i).duration);
        EXPECT_DOUBLE_EQ(6.5, rows.at(i).speed);
        EXPECT_DOUBLE_EQ(10.2, rows.at(i).rampSpeedTo);
        EXPECT_DOUBLE_EQ(1, rows.at(i).inclination);
        EXPECT_DOUBLE_EQ(4.3, rows.at(i).rampInclinationTo);
        ASSERT_EQ(2, rows.at(i).textEvents.size());
        EXPECT_EQ(0u, rows.at(i).textEvents.at(0).timeoffset);
        EXPECT_EQ(name.message, rows.at(i).textEvents.at(0).message);
        EXPECT_EQ(70u, rows.at(i).textEvents.at(1).timeoffset);
        EXPECT_EQ(later.message, rows.at(i).textEvents.at(1).message);
    }
    EXPECT_DOUBLE_EQ(-1, rows.at(2).rampSpeedTo);
    EXPECT_EQ(QTime(0, 0, 30), rows.at(4).duration);
    EXPECT_DOUBLE_EQ(0.75, rows.at(4).rampPowerToOriginal);
    EXPECT_TRUE(rows.at(4).rampIsFtpFraction);
}

TEST(TrainProgramRampTest, APowerRampWithoutItsEndsStaysAsItIs) {
    // the watts of each second, without the ends
    QList<trainrow> rows;
    for (int i = 0; i < 5; i++) {
        trainrow row;
        row.duration = QTime(0, 0, 1);
        row.rampElapsed = QTime(0, 0, i);
        row.power = 100 + i * 3;
        rows.append(row);
    }
    EXPECT_EQ(5, trainprogram::compactRamps(rows).size());
}

namespace {
// The watts of every second of the workout
QList<int> wattsOfEachSecond(const QList<trainrow> &rows) {
    QList<int> watts;
    for (const trainrow &row : rows) {
        for (int s = QTime(0, 0, 0).secsTo(row.duration); s > 0; s--)
            watts.append(row.power);
    }
    return watts;
}

// What the Workout Editor gets, saves and QZ loads again asks for the watts of the imported file
void expectSameWattsAfterTheEditor(const QList<trainrow> &imported, int tolerance) {
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("imported.xml"));
    ASSERT_TRUE(trainprogram::saveXML(file, trainprogram::compactRamps(imported), BIKE));
    const QList<int> before = wattsOfEachSecond(imported);
    const QList<int> after = wattsOfEachSecond(trainprogram::loadXML(file, BIKE));
    ASSERT_EQ(before.size(), after.size());
    for (int s = 0; s < before.size(); s++)
        EXPECT_NEAR(before.at(s), after.at(s), tolerance) << "second " << s;
}
} // namespace

TEST(TrainProgramRampTest, AZwoPowerRampIsOneInterval) {
    TestSettings settings{QStringLiteral("Roberto Viola"), QStringLiteral("QDomyos-Zwift Training Program Ramp")};
    settings.activate();
    settings.qsettings.clear();
    settings.qsettings.setValue(QZSettings::ftp, 250);
    QByteArray zwo = R"xml(<workout_file><sportType>bike</sportType><workout>
        <Warmup Duration="600" PowerLow="0.4" PowerHigh="0.8"><textevent timeoffset="70" message="Spin"/></Warmup>
        <SteadyState Duration="60" Power="0.8"/>
        <Ramp Duration="120" PowerLow="0.6" PowerHigh="0.6"/>
        <Cooldown Duration="300" PowerLow="0.7" PowerHigh="0.3"/>
    </workout></workout_file>)xml";

    QList<trainrow> rows = zwiftworkout::load(zwo);
    EXPECT_EQ(600 + 1 + 120 + 300, rows.size()); // the program still runs by the second
    QList<trainrow> intervals = trainprogram::compactRamps(rows);
    ASSERT_EQ(4, intervals.size());
    EXPECT_EQ(QTime(0, 10, 0), intervals.at(0).duration);
    EXPECT_DOUBLE_EQ(100, intervals.at(0).rampPowerFromOriginal);
    EXPECT_DOUBLE_EQ(200, intervals.at(0).rampPowerToOriginal);
    EXPECT_FALSE(intervals.at(0).rampIsFtpFraction);
    ASSERT_EQ(1, intervals.at(0).textEvents.size());
    EXPECT_EQ(70u, intervals.at(0).textEvents.first().timeoffset);
    // no change of the watts: a plain interval
    EXPECT_EQ(150, intervals.at(2).power);
    EXPECT_LT(intervals.at(2).rampPowerFromOriginal, 0);
    EXPECT_NEAR(175, intervals.at(3).rampPowerFromOriginal, 1);
    EXPECT_NEAR(75, intervals.at(3).rampPowerToOriginal, 1);
    expectSameWattsAfterTheEditor(rows, 1);

    // the ends follow the FTP of the file, as the watts do
    zwo.replace("<workout>", "<ftpOverride>200</ftpOverride><workout>");
    rows = zwiftworkout::load(zwo);
    EXPECT_EQ(80, rows.first().power);
    intervals = trainprogram::compactRamps(rows);
    ASSERT_EQ(4, intervals.size());
    EXPECT_DOUBLE_EQ(80, intervals.at(0).rampPowerFromOriginal);
    EXPECT_DOUBLE_EQ(160, intervals.at(0).rampPowerToOriginal);
    expectSameWattsAfterTheEditor(rows, 2); // rounded twice
    settings.qsettings.clear();
}

TEST(TrainProgramRampTest, AnErgPowerRampIsOneInterval) {
    const QByteArray erg = "[COURSE HEADER]\nMINUTES WATTS\n[END COURSE HEADER]\n[COURSE DATA]\n"
                           "0.00 100\n5.00 180\n5.00 180\n6.00 180\n6.00 200\n6.50 120\n[END COURSE DATA]\n";
    const QList<trainrow> rows = workoutimport::loadErgMrc(erg, false, 250);
    EXPECT_EQ(300 + 1 + 30, rows.size());
    const QList<trainrow> intervals = trainprogram::compactRamps(rows);
    ASSERT_EQ(3, intervals.size());
    EXPECT_EQ(QTime(0, 5, 0), intervals.at(0).duration);
    EXPECT_DOUBLE_EQ(100, intervals.at(0).rampPowerFromOriginal);
    EXPECT_DOUBLE_EQ(180, intervals.at(0).rampPowerToOriginal);
    EXPECT_DOUBLE_EQ(200, intervals.at(2).rampPowerFromOriginal);
    EXPECT_DOUBLE_EQ(120, intervals.at(2).rampPowerToOriginal);
    // 80 W in 30 s: a ramp of an XML file ends at its end, the imported one a second (2.7 W) before it
    expectSameWattsAfterTheEditor(rows, 3);

    // .mrc: percents of FTP
    const QByteArray mrc = "[COURSE DATA]\n0.00 40\n2.00 80\n[END COURSE DATA]\n";
    const QList<trainrow> percents = trainprogram::compactRamps(workoutimport::loadErgMrc(mrc, true, 250));
    ASSERT_EQ(1, percents.size());
    EXPECT_DOUBLE_EQ(100, percents.first().rampPowerFromOriginal);
    EXPECT_DOUBLE_EQ(200, percents.first().rampPowerToOriginal);
}

TEST(TrainProgramRampTest, ASavedProgramKeepsItsPowerRamp) {
    // homeform saves the program of a Peloton class: its rows are the seconds of the ramp
    trainrow ramp;
    ramp.duration = QTime(0, 2, 0);
    ramp.rampPowerFromOriginal = 100;
    ramp.rampPowerToOriginal = 160;
    const QList<trainrow> rows = trainprogram::expandRamp(ramp, 200);
    trainprogram program(rows, nullptr);
    QTemporaryDir dir;
    const QString file = dir.filePath(QStringLiteral("saved.xml"));
    program.save(file);
    EXPECT_EQ(wattsOfEachSecond(rows), wattsOfEachSecond(trainprogram::loadXML(file, BIKE)));
    EXPECT_TRUE(trainprogram::hasTargetPower(file)); // ERG in the list of workouts
}

TEST(TrainProgramRampTest, ARampOverADistanceTakesTheWholeDistance) {
    for (double km : {0.004, 0.01, 0.4, 1.0, 1.609, 12.345}) {
        trainrow row;
        row.distance = km;
        row.speed = 8;
        row.rampSpeedTo = 10;
        row.inclination = 4;
        row.rampInclinationTo = 1;
        trainrow::TextEvent name;
        name.message = QStringLiteral("Faster");
        row.textEvents = {name};
        const QList<trainrow> rows = savedAndLoaded(row, TREADMILL);
        double elapsed = 0;
        for (const trainrow &r : rows) {
            EXPECT_GT(r.distance, 0);
            EXPECT_NEAR(elapsed, r.rampElapsedDistance, 1e-9);
            elapsed += r.distance;
            EXPECT_NEAR(km - elapsed, r.rampRemainingDistance, 1e-9);
            EXPECT_TRUE(r.forcespeed);
        }
        EXPECT_NEAR(km, elapsed, 1e-9);
        EXPECT_DOUBLE_EQ(0, rows.last().rampRemainingDistance);
        EXPECT_DOUBLE_EQ(8, rows.first().speed);
        if (km > 0.011) {
            EXPECT_DOUBLE_EQ(10, rows.last().speed);
            EXPECT_DOUBLE_EQ(1, rows.last().inclination);
        }
        EXPECT_EQ(1, trainprogram::logicalSteps(rows, rows.size()));

        if (rows.size() > 1) {
            const QList<trainrow> back = trainprogram::compactRamps(rows);
            ASSERT_EQ(1, back.size());
            EXPECT_DOUBLE_EQ(km, back.first().distance);
            EXPECT_DOUBLE_EQ(10, back.first().rampSpeedTo);
            EXPECT_DOUBLE_EQ(1, back.first().rampInclinationTo);
            EXPECT_EQ(1, back.first().textEvents.size());
            EXPECT_FALSE(back.first().continuesRamp());
        }
    }
}

TEST(TrainProgramRampTest, APlainDistanceIsNotSplit) {
    trainrow row;
    row.distance = 5;
    row.speed = 9;
    const QList<trainrow> rows = savedAndLoaded(row, TREADMILL);
    ASSERT_EQ(1, rows.size());
    EXPECT_DOUBLE_EQ(5, rows.first().distance);
    EXPECT_FALSE(rows.first().continuesRamp());
    EXPECT_DOUBLE_EQ(0, rows.first().rampRemainingDistance);
}

TEST(TrainProgramRampTest, AZwoRampOverADistanceIsOneInterval) {
    const QList<trainrow> rows = zwiftworkout::load(QByteArray(R"xml(<workout_file><sportType>run</sportType>
        <durationType>distance</durationType><workout>
        <Ramp Duration="400" PowerLow="0.6" PowerHigh="0.9"/><SteadyState Duration="200" Power="0.9"/>
    </workout></workout_file>)xml"));
    ASSERT_EQ(401, rows.size());
    EXPECT_EQ(2, trainprogram::logicalSteps(rows, rows.size()));
    const QList<trainrow> intervals = trainprogram::compactRamps(rows);
    ASSERT_EQ(2, intervals.size());
    EXPECT_DOUBLE_EQ(0.4, intervals.first().distance);
    EXPECT_DOUBLE_EQ(rows.first().speed, intervals.first().speed);
    EXPECT_DOUBLE_EQ(rows.at(399).speed, intervals.first().rampSpeedTo);
}

TEST_F(TrainProgramResumeTest, TheNextIntervalIsAWholeRamp) {
    trainrow ramp = step(300, 8);
    ramp.rampSpeedTo = 10;
    QList<trainrow> rows = {step(60, 6)};
    rows.append(trainprogram::expandRamp(ramp, 200));
    rows.append(step(120, 7));
    trainprogram program(rows, manager);
    EXPECT_EQ(QTime(0, 0, 0), program.getIntervalFromCurrent(1).duration); // not started
    program.restart();
    program.scheduler();

    trainrow next = program.getIntervalFromCurrent(1);
    EXPECT_EQ(QTime(0, 5, 0), next.duration);
    EXPECT_DOUBLE_EQ(8, next.speed);
    EXPECT_DOUBLE_EQ(10, next.rampSpeedTo);
    EXPECT_DOUBLE_EQ(7, program.getIntervalFromCurrent(2).speed);
    EXPECT_DOUBLE_EQ(-1, program.getIntervalFromCurrent(3).speed);

    // inside the ramp: the interval after it, not its next row
    program.increaseElapsedTime(150);
    program.scheduler();
    ASSERT_TRUE(program.currentRow().continuesRamp());
    EXPECT_DOUBLE_EQ(7, program.getIntervalFromCurrent(1).speed);
    EXPECT_EQ(QTime(0, 2, 0), program.getIntervalFromCurrent(1).duration);
    EXPECT_DOUBLE_EQ(-1, program.getIntervalFromCurrent(2).speed);
}

TEST_F(TrainProgramResumeTest, TheNextPowerRampIsInWattsWithTheOffset) {
    trainrow easy;
    easy.duration = QTime(0, 1, 0);
    easy.power = 90;
    trainrow ramp;
    ramp.duration = QTime(0, 5, 0);
    ramp.rampIsFtpFraction = true;
    ramp.rampPowerFromOriginal = 0.5;
    ramp.rampPowerToOriginal = 1;
    trainprogram program(QList<trainrow>{easy} + trainprogram::expandRamp(ramp, 200), manager);
    program.restart();
    program.scheduler();
    EXPECT_EQ(100, program.getIntervalFromCurrent(1).power);
    EXPECT_FALSE(program.getIntervalFromCurrent(1).rampIsFtpFraction);
    EXPECT_DOUBLE_EQ(200, program.getIntervalFromCurrent(1).rampPowerToOriginal);

    ASSERT_TRUE(program.adjustPowerOffsetForTrainingProgram(40));
    EXPECT_EQ(140, program.getIntervalFromCurrent(1).power);
    EXPECT_DOUBLE_EQ(240, program.getIntervalFromCurrent(1).rampPowerToOriginal);
}

TEST_F(TrainProgramResumeTest, ARampSendsOnlyWhatChanges) {
    trainrow ramp = step(60, 8);
    ramp.rampSpeedTo = 9;
    ramp.inclination = 2;
    trainrow next = step(60, 9);
    next.inclination = 2;
    QList<trainrow> rows = trainprogram::expandRamp(ramp, 200);
    const int rampRows = rows.size();
    ASSERT_GT(rampRows, 5);
    rows.append(next);

    trainprogram program(rows, manager);
    listen(program);
    int transitions = 0, intervals = 0;
    QObject::connect(&program, &trainprogram::intervalTransitionApplied, [&transitions]() { ++transitions; });
    QObject::connect(&program, &trainprogram::intervalStarted, [&intervals]() { ++intervals; });
    QList<double> inclinations;
    QObject::connect(&program, &trainprogram::changeInclination,
                     [&inclinations](double grade, double) { inclinations.append(grade); });
    program.restart();
    program.scheduler();
    EXPECT_EQ(QList<double>{8}, speeds);
    EXPECT_EQ(QList<double>{2}, inclinations);

    // the runner may have changed the incline by now: the next step of the speed does not bring it back
    program.increaseElapsedTime(20);
    program.scheduler();
    EXPECT_EQ(2, speeds.size());
    EXPECT_GT(speeds.last(), 8);
    EXPECT_EQ(QList<double>{2}, inclinations);

    // the next interval sends all its targets
    program.increaseElapsedTime(45);
    program.scheduler();
    EXPECT_EQ(rampRows, program.currentRowIndex());
    EXPECT_DOUBLE_EQ(9, speeds.last());
    EXPECT_EQ((QList<double>{2, 2}), inclinations);
    EXPECT_EQ(3, transitions);
    EXPECT_EQ(2, intervals);
}

TEST_F(TrainProgramResumeTest, ARampOverADistanceFollowsTheOdometer) {
    const auto odometer = [this](double km) {
        metric::State distance;
        distance.value = km;
        manager->device()->resumeWorkout({{QStringLiteral("distance"), distance}},
                                         manager->device()->workoutCounters());
        ASSERT_NEAR(km, manager->device()->odometer(), 1e-6);
    };
    settings.qsettings.setValue(QZSettings::trainprogram_auto_lap_on_segment, true);
    trainrow ramp = step(0, 8);
    ramp.distance = 1;
    ramp.rampSpeedTo = 10;
    QList<trainrow> rows = trainprogram::expandRamp(ramp, 200);
    const int rampRows = rows.size();
    ASSERT_EQ(21, rampRows); // 8.0, 8.1 ... 10.0
    rows.append(step(60, 7));

    trainprogram program(rows, manager);
    listen(program);
    int intervals = 0, laps = 0;
    QObject::connect(&program, &trainprogram::intervalStarted, [&intervals]() { ++intervals; });
    QObject::connect(&program, &trainprogram::lap, [&laps]() { ++laps; });
    program.restart();
    program.scheduler();
    EXPECT_EQ(QList<double>{8}, speeds);

    odometer(0.5);
    program.scheduler();
    EXPECT_NEAR(9, speeds.last(), 0.11);
    for (int i = 1; i < speeds.size(); i++)
        EXPECT_GT(speeds.at(i), speeds.at(i - 1));
    EXPECT_EQ(1, program.currentLogicalStep());
    EXPECT_EQ(2, program.totalLogicalSteps());
    EXPECT_EQ(1, intervals);
    EXPECT_EQ(0, laps);

    odometer(1.01);
    program.scheduler();
    EXPECT_EQ(rampRows, program.currentRowIndex());
    EXPECT_DOUBLE_EQ(7, speeds.last());
    EXPECT_EQ(2, intervals);
    EXPECT_EQ(1, laps);
}

// 21 rows of 1.9 s: the rest of the second is not lost in each of them
TEST_F(TrainProgramResumeTest, TheTimeOfARampOverADistanceIsNotLost) {
    trainrow ramp = step(0, 8);
    ramp.distance = 1;
    ramp.rampSpeedTo = 10;
    QList<trainrow> rows = trainprogram::expandRamp(ramp, 200);
    const int rampRows = rows.size();
    ASSERT_EQ(21, rampRows);
    rows.append(step(60, 7));
    const auto at = [&rows](int currentStep, int ticks) {
        trainprogram::State s;
        s.rows = s.loadedRows = rows;
        QDateTime clock = QDateTime::currentDateTime().addSecs(-60);
        for (int i = 0; i < currentStep; i++) {
            s.rows[i].started = clock;
            clock = clock.addMSecs(1900);
            s.rows[i].ended = clock;
        }
        s.currentStep = currentStep;
        s.ticks = ticks;
        return s;
    };
    const auto seconds = [](const QTime &time) { return QTime(0, 0, 0).secsTo(time); };

    trainprogram program(QList<trainrow>(), manager);
    program.resume(at(rampRows, 40)); // the ramp is over after 39.9 s
    EXPECT_NEAR(60, seconds(program.remainingTime()), 1);
    EXPECT_NEAR(0, seconds(program.currentRowElapsedTime()), 1);

    program.resume(at(10, 24)); // 19 s for 10 rows, and 5 s in this one
    EXPECT_NEAR(24, seconds(program.currentRowElapsedTime()), 1);
}

TEST_F(TrainProgramResumeTest, AJumpIntoAnotherRampSendsAllItsTargets) {
    trainrow ramp = step(60, 8);
    ramp.rampSpeedTo = 9;
    ramp.inclination = 2;
    const QList<trainrow> one = trainprogram::expandRamp(ramp, 200);
    trainprogram program(one + one, manager);
    listen(program);
    int transitions = 0, intervals = 0;
    QObject::connect(&program, &trainprogram::intervalTransitionApplied, [&transitions]() { ++transitions; });
    QObject::connect(&program, &trainprogram::intervalStarted, [&intervals]() { ++intervals; });
    QList<double> inclinations;
    QObject::connect(&program, &trainprogram::changeInclination,
                     [&inclinations](double grade, double) { inclinations.append(grade); });
    program.restart();
    program.scheduler();
    program.increaseElapsedTime(90); // the timer stood: over the start of the second ramp
    program.scheduler();
    EXPECT_GT(program.currentRowIndex(), one.size());
    EXPECT_EQ((QList<double>{2, 2}), inclinations);
    EXPECT_EQ(2, transitions);
    EXPECT_EQ(2, intervals);
}

TEST_F(TrainProgramResumeTest, AnInclineRampSendsTheSpeedAgainWithoutAHeartZone) {
    // zonehr="0": homeform compensates the speed for a change of the incline, the next step sends it again
    trainrow ramp = step(60, 8);
    ramp.zoneHR = 0;
    ramp.inclination = 1;
    ramp.rampInclinationTo = 4;
    trainprogram program(trainprogram::expandRamp(ramp, 200), manager);
    listen(program);
    program.restart();
    program.scheduler();
    program.increaseElapsedTime(20);
    program.scheduler();
    EXPECT_EQ((QList<double>{8, 8}), speeds);
}

TEST_F(TrainProgramResumeTest, ARampWithoutInclineKeepsTheSpeedOfTheRunner) {
    trainrow ramp = step(60, 8);
    ramp.zoneHR = 0;
    ramp.cadence = 80;
    ramp.rampCadenceTo = 90;
    trainprogram program(trainprogram::expandRamp(ramp, 200), manager);
    listen(program);
    program.restart();
    program.scheduler();
    program.increaseElapsedTime(20);
    program.scheduler();
    EXPECT_GT(program.currentRowIndex(), 0);
    EXPECT_EQ(QList<double>{8}, speeds);
}

// A power ramp in fractions of FTP has no speed: -1 was sent to the belt
TEST_F(TrainProgramResumeTest, APowerRampSendsNoSpeed) {
    trainrow ramp;
    ramp.duration = QTime(0, 1, 0);
    ramp.rampIsFtpFraction = true;
    ramp.rampPowerFromOriginal = 0.5;
    ramp.rampPowerToOriginal = 0.8;
    const QList<trainrow> rows = trainprogram::expandRamp(ramp, 300);
    trainprogram program(rows + rows, manager);
    listen(program);
    program.restart();
    program.scheduler();
    program.increaseElapsedTime(60); // into the second one
    program.scheduler();
    EXPECT_TRUE(speeds.isEmpty());
    EXPECT_TRUE(powers.contains(150));
}
