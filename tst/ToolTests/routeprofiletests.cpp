#include <gtest/gtest.h>

#include "homeform.h"
#include "routeprofile.h"

// The line of a GPX route and the place of the workout on it (routeprofile.h), and what the Route and the Elevation
// tile show of them

namespace {

// The rows homeform makes from the points of a file: each starts at a point and is as long as the way to the next one
QList<trainrow> rowsOf(const QList<QGeoCoordinate> &file) {
    QList<trainrow> rows;
    for (int i = 1; i < file.size(); i++) {
        trainrow row;
        row.latitude = file.at(i - 1).latitude();
        row.longitude = file.at(i - 1).longitude();
        row.distance = file.at(i - 1).distanceTo(file.at(i)) / 1000.0;
        row.azimuth = file.at(i - 1).azimuthTo(file.at(i));
        row.altitude = file.at(i - 1).altitude();
        row.inclination = (file.at(i).altitude() - file.at(i - 1).altitude()) / (row.distance * 1000) * 100;
        rows.append(row);
    }
    return rows;
}

// 1 km to the north, then 2 km to the east, at the latitude of Stelvio
const QGeoCoordinate start(46.5, 10.4);
const QGeoCoordinate corner = start.atDistanceAndAzimuth(1000, 0);
const QGeoCoordinate finish = corner.atDistanceAndAzimuth(2000, 90);

} // namespace

TEST(RouteProfile, PointsOfARoute) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({start, corner, finish}));
    ASSERT_EQ(3, route.size());
    EXPECT_NEAR(0, route.at(0).x, 1e-9);
    EXPECT_NEAR(1, route.at(1).y, 0.01);
    // a degree of longitude is shorter here, the line keeps its shape
    EXPECT_NEAR(2, route.at(2).x, 0.01);
    EXPECT_NEAR(1, route.at(2).y, 0.01);
    EXPECT_NEAR(3, route.at(2).km, 0.001);
}

TEST(RouteProfile, NotARoute) {
    trainrow step;
    step.duration = QTime(0, 5, 0);
    EXPECT_TRUE(routeprofile::points({}).isEmpty());
    EXPECT_TRUE(routeprofile::points({step}).isEmpty());
    // a program with a place in some of its rows only
    QList<trainrow> rows = rowsOf({start, corner, finish});
    rows.append(step);
    EXPECT_TRUE(routeprofile::points(rows).isEmpty());
}

TEST(RouteProfile, PlaceBetweenTwoPoints) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({start, corner, finish}));
    const routeprofile::Point place = routeprofile::place(route, 1, 0.5);
    EXPECT_NEAR(1.5, place.km, 0.001);
    EXPECT_NEAR(0.5, place.x, 0.01);
    EXPECT_NEAR(1, place.y, 0.01);
}

TEST(RouteProfile, PlaceAtTheEnds) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({start, corner, finish}));
    EXPECT_NEAR(0, routeprofile::place(route, 0, 0).km, 1e-9);
    // the program is a second late with the next row
    EXPECT_NEAR(1, routeprofile::place(route, 0, 1.2).km, 0.001);
    // the row after the last one: the route is done
    EXPECT_NEAR(3, routeprofile::place(route, 2, 0).km, 0.001);
    EXPECT_NEAR(3, routeprofile::place(route, 99, 5).km, 0.001);
    EXPECT_NEAR(0, routeprofile::place(route, 0, std::nan("")).km, 1e-9);
    EXPECT_NEAR(0, routeprofile::place({}, 3, 1).km, 1e-9);
}

TEST(RouteProfile, ThereAndBackOnOneRoad) {
    // the same place twice: the row says which of the two
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({start, corner, start}));
    const routeprofile::Point there = routeprofile::place(route, 0, 0.4), back = routeprofile::place(route, 1, 0.6);
    EXPECT_NEAR(there.y, back.y, 0.001);
    EXPECT_NEAR(0.4, there.km, 0.001);
    EXPECT_NEAR(1.6, back.km, 0.001);
}

TEST(RouteProfile, OverThe180thMeridian) {
    const QGeoCoordinate fiji(-16.8, 179.99);
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({fiji, fiji.atDistanceAndAzimuth(5000, 90)}));
    ASSERT_EQ(2, route.size());
    EXPECT_NEAR(5, route.at(1).x, 0.05);
}

TEST(RouteProfile, DrawnWithFewPoints) {
    // 5000 points on two straight pieces
    QList<QGeoCoordinate> file;
    for (int i = 0; i <= 2500; i++)
        file.append(start.atDistanceAndAzimuth(i * 4, 0));
    const QGeoCoordinate turn = file.last();
    for (int i = 1; i <= 2500; i++)
        file.append(turn.atDistanceAndAzimuth(i * 4, 90));
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf(file));
    ASSERT_EQ(5001, route.size());
    const QList<routeprofile::Point> drawn = routeprofile::drawn(route);
    EXPECT_LE(drawn.size(), 10);
    EXPECT_GE(drawn.size(), 3);
    EXPECT_NEAR(0, drawn.first().km, 1e-9);
    EXPECT_NEAR(20, drawn.last().km, 0.01);
    // the corner is still there
    bool corner = false;
    for (const routeprofile::Point &p : drawn)
        corner = corner || std::hypot(p.x, p.y - 10) < 0.05;
    EXPECT_TRUE(corner);
}

TEST(RouteTile, Texts) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({start, corner, finish}));
    const QVariantMap km = homeform::routePlaceMap(route, {}, 1, 0.5, false, false);
    EXPECT_EQ(QStringLiteral("1.5 km"), km.value("distance").toString());
    EXPECT_EQ(QStringLiteral("of 3.0 km"), km.value("total").toString());
    EXPECT_EQ(QStringLiteral("1.5 km left"), km.value("left").toString());
    EXPECT_FALSE(km.value("turned").toBool());
    const QVariantMap miles = homeform::routePlaceMap(route, {}, 1, 0.5, true, true);
    EXPECT_EQ(QStringLiteral("0.9 mi"), miles.value("distance").toString());
    EXPECT_EQ(QStringLiteral("of 1.9 mi"), miles.value("total").toString());
    EXPECT_TRUE(miles.value("turned").toBool());
}

TEST(RouteTile, WithoutARoute) {
    EXPECT_TRUE(homeform::routeMap({}).isEmpty());
    EXPECT_TRUE(homeform::routePlaceMap({}, {}, 0, 0, true, false).isEmpty());
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({start, corner, finish}));
    EXPECT_EQ(9, homeform::routeMap(route).value("line").toList().size());
}

namespace {

QGeoCoordinate at(QGeoCoordinate place, double altitude) {
    place.setAltitude(altitude);
    return place;
}

// up 100 m, down 40 m, up 10 m
const QList<QGeoCoordinate> hills{at(start, 500), at(corner, 600), at(finish, 560), at(finish.atDistanceAndAzimuth(1000, 90), 570)};

} // namespace

TEST(RouteProfile, HeightsAndTheClimbAhead) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf(hills));
    ASSERT_EQ(4, route.size());
    EXPECT_TRUE(routeprofile::hasHeights(route));
    // the finish has no row: its height is that of the climb of the last one
    EXPECT_NEAR(570, route.last().altitude, 0.01);
    const QList<double> climbs = routeprofile::climbs(route);
    EXPECT_NEAR(110, climbs.last(), 0.01);
    EXPECT_NEAR(110, routeprofile::climbLeft(route, climbs, 0, 500), 0.01);
    const routeprofile::Point place = routeprofile::place(route, 0, 0.25);
    EXPECT_NEAR(525, place.altitude, 0.1);
    EXPECT_NEAR(85, routeprofile::climbLeft(route, climbs, 0, place.altitude), 0.1);
    // on the way down only the last hill is left
    EXPECT_NEAR(10, routeprofile::climbLeft(route, climbs, 1, 580), 0.01);
    EXPECT_NEAR(0, routeprofile::climbLeft(route, climbs, 3, 570), 0.01);
    EXPECT_NEAR(0, routeprofile::climbLeft(route, climbs, 99, 570), 0.01);
}

TEST(RouteProfile, AFileWithoutHeights) {
    QList<QGeoCoordinate> flat{at(start, 0), at(corner, 0), at(finish, 0)};
    EXPECT_FALSE(routeprofile::hasHeights(routeprofile::points(rowsOf(flat))));
    // a height that is not a number is none
    EXPECT_FALSE(routeprofile::hasHeights(routeprofile::points(rowsOf({start, corner, finish}))));
}

TEST(RouteProfile, InclinationsWithoutHeights) {
    // an XML program may have the places and the inclinations only: no hill at the finish out of nothing
    for (const double none : {0.0, std::nan("")}) {
        QList<trainrow> rows = rowsOf({start, corner, finish});
        for (trainrow &row : rows) {
            row.altitude = none;
            row.inclination = 5;
        }
        EXPECT_FALSE(routeprofile::hasHeights(routeprofile::points(rows))) << none;
    }
}

TEST(RouteProfile, TheLastPointAtTheSea) {
    // 0 m is a height too when the route has others
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({at(start, 20), at(corner, 0), at(finish, 5)}));
    EXPECT_NEAR(5, route.last().altitude, 0.01);
}

TEST(RouteProfile, TheProfileKeepsItsTop) {
    const QList<routeprofile::Point> drawn = routeprofile::drawnProfile(routeprofile::points(rowsOf(hills)));
    double top = 0;
    for (const routeprofile::Point &p : drawn)
        top = qMax(top, p.altitude);
    EXPECT_NEAR(600, top, 0.01);
    EXPECT_TRUE(routeprofile::drawnProfile({}).isEmpty());
}

TEST(ElevationTile, Texts) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf(hills));
    const QList<double> climbs = routeprofile::climbs(route);
    const QVariantMap metres = homeform::routePlaceMap(route, climbs, 0, 0.25, false, false);
    EXPECT_EQ(QStringLiteral("525 m"), metres.value("height").toString());
    EXPECT_EQ(QStringLiteral("\u2191 85 m"), metres.value("climb").toString());
    EXPECT_EQ(QStringLiteral("\u2191 85 m left"), metres.value("climbLeft").toString());
    EXPECT_EQ(QStringLiteral("85 m of climb left"), metres.value("climbSpoken").toString());
    const QVariantMap feet = homeform::routePlaceMap(route, climbs, 0, 0, false, true);
    EXPECT_EQ(QStringLiteral("1640 ft"), feet.value("height").toString());
    EXPECT_EQ(QStringLiteral("\u2191 361 ft"), feet.value("climb").toString());
}

TEST(ElevationTile, WithoutHeights) {
    const QList<routeprofile::Point> route = routeprofile::points(rowsOf({at(start, 0), at(corner, 0), at(finish, 0)}));
    EXPECT_FALSE(homeform::routeMap(route).contains("profile"));
    EXPECT_FALSE(homeform::routePlaceMap(route, {}, 1, 0.5, false, false).contains("height"));
    const QVariantMap map = homeform::routeMap(routeprofile::points(rowsOf(hills)));
    EXPECT_NEAR(500, map.value("low").toDouble(), 0.01);
    EXPECT_NEAR(600, map.value("high").toDouble(), 0.01);
}
