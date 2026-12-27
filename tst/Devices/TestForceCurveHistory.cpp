#include <gtest/gtest.h>
#include "devices/forcecurvehistory.h"

namespace {
// A stroke of 41 samples: an arch with its peak at the middle, or with a dip there
QVector<double> stroke(double peak, bool dip = false) {
    QVector<double> points;
    for (int i = 0; i <= 40; i++) {
        const double u = i / 40.0;
        points.append(peak * 4 * u * (1 - u) * (dip && i > 12 && i < 28 ? 0.2 : 1));
    }
    return points;
}
double highest(const QVector<double> &curve) { return *std::max_element(curve.begin(), curve.end()); }
}

TEST(ForceCurveHistory, HasNothingToCompareTheFirstStrokeWith) {
    ForceCurveHistory history;
    EXPECT_TRUE(history.last().isEmpty());
    EXPECT_NEAR(0, history.peakAt(), 0);
    history.add(stroke(600));
    EXPECT_EQ(ForceCurveHistory::POINTS, history.last().size());
    EXPECT_NEAR(600, history.peak(), 0.001);
    EXPECT_NEAR(0.5, history.peakAt(), 0.001);
    EXPECT_NEAR(0.65, history.fullness(), 0.01);
    EXPECT_TRUE(history.previous().isEmpty());
    EXPECT_TRUE(history.averageOf5().isEmpty());
    EXPECT_TRUE(history.workoutAverage().isEmpty());
    EXPECT_TRUE(history.best().isEmpty());
    EXPECT_TRUE(history.arch(0.45).isEmpty());
    EXPECT_NEAR(-1, ForceCurveHistory::match(history.last(), history.arch(0.45)), 0);
}

TEST(ForceCurveHistory, AveragesTheStrokesBeforeTheLastOne) {
    ForceCurveHistory history;
    for (int i = 1; i <= 7; i++)
        history.add(stroke(i * 100));
    const double one = highest(history.last()) / 7;
    EXPECT_NEAR(one * 6, highest(history.previous()), 0.01);
    EXPECT_NEAR(one * 4, highest(history.averageOf5()), 0.01);       // 2..6
    EXPECT_NEAR(one * 3.5, highest(history.workoutAverage()), 0.01); // 1..6
}

TEST(ForceCurveHistory, ArchHasItsPeakWhereAskedAndTheForceOfTheStrokesBefore) {
    ForceCurveHistory history;
    history.add(stroke(600));
    history.add(stroke(900));
    const auto arch = history.arch(0.4);
    EXPECT_EQ(20, int(std::max_element(arch.begin(), arch.end()) - arch.begin()));
    double sumArch = 0, sumBefore = 0;
    for (double v : arch)
        sumArch += v;
    for (double v : history.averageOf5())
        sumBefore += v;
    EXPECT_NEAR(sumBefore, sumArch, 0.01);
    EXPECT_TRUE(history.arch(0).isEmpty());
    EXPECT_TRUE(history.arch(1).isEmpty());
}

TEST(ForceCurveHistory, MatchIsNeverBelowZero) {
    ForceCurveHistory history;
    history.add(stroke(300));
    history.add(stroke(300));
    EXPECT_NEAR(100, ForceCurveHistory::match(history.last(), history.previous()), 0.001);
    history.add(stroke(900));
    EXPECT_NEAR(highest(history.last()), history.highest(), 0.001);
    EXPECT_NEAR(0, ForceCurveHistory::match(history.last(), history.previous()), 0);
}

TEST(ForceCurveHistory, BestFollowsTheForceAfterASprint) {
    ForceCurveHistory history;
    for (int i = 0; i < 5; i++)
        history.add(stroke(600));
    for (int i = 0; i < 3; i++)
        history.add(stroke(700));
    const double strongest = history.highest();
    for (int i = 0; i < 6; i++)
        history.add(stroke(400));
    EXPECT_NEAR(strongest, history.highest(), 0); // the scale of the workout stays
    EXPECT_NEAR(100, ForceCurveHistory::match(history.last(), history.best()), 0.001);
}

TEST(ForceCurveHistory, BestLeavesOutAnUnevenStroke) {
    ForceCurveHistory history;
    for (int i = 0; i < 5; i++)
        history.add(stroke(600));
    history.add(stroke(1500, true));
    for (int i = 0; i < 6; i++)
        history.add(stroke(600));
    EXPECT_NEAR(100, ForceCurveHistory::match(history.last(), history.best()), 0.001);
}

TEST(ForceCurveHistory, IgnoresAnEmptyStrokeAndClears) {
    ForceCurveHistory history;
    history.add(QVector<double>());
    history.add(stroke(0));
    EXPECT_EQ(0, history.count());
    history.add(stroke(600));
    history.clear();
    EXPECT_EQ(0, history.count());
    EXPECT_TRUE(history.last().isEmpty());
}
