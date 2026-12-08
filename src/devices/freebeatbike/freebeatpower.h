/*
 * This program is free software; you can redistribute it and/or modify it
 * under the terms of the GNU General Public License as published by the Free
 * Software Foundation; either version 2 of the License, or (at your option)
 * any later version.
 *
 * This program is distributed in the hope that it will be useful, but WITHOUT
 * ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
 * FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
 * more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc., 51
 * Franklin Street, Fifth Floor, Boston, MA  02110-1301  USA
 */

#ifndef FREEBEATPOWER_H
#define FREEBEATPOWER_H

#include <QString>
#include <QtGlobal>

// Power, speed and model helpers shared by the Freebeat drivers (freebeatbike
// on the bike's tablet, freebeatboombike over BLE). Header only, no QObject.
//
// Source: the official Freebeat tablet app (com.freebeat.ifreebeat 1.9.3.8).
// - Power is a lookup table, not a formula: assets lit_watt.json (Lit Bike)
//   and boombike_watt.json (Boom Bike), indexed by resistance 1-100 and RPM.
//   The grids below sample those tables; bilinear interpolation stays within
//   2.5% of every table value for 20-130 RPM (Lit) and 20-149 RPM (Boom).
// - Speed comes from cadence: rpm * pi * r * 2 / 60 * k m/s, with
//   r = 0.21, k = 4.56 (Lit Bike) and r = 0.129, k = 7.39 (Boom Bike).
// - The model comes from the tablet firmware id: ro.product.id NHG49K, or
//   ro.build.id NHG49K/NHG50K (Lit Bike) and NHG51K (Boom Bike).
namespace freebeat {

enum class Model { Lit, Boom };

namespace detail {
inline constexpr int resistanceNodes[15] = {1, 2, 5, 10, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100};
inline constexpr int rpmNodes[16] = {0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 140, 150};

// lit_watt.json, sampled at the nodes above. The app clamps Lit RPM to 130.
// The dip at resistance 20 / 30 RPM is in the app table as well.
inline constexpr double litPower[15][16] = {
    {0, 2.5, 5.7, 9.5, 13.9, 17.9, 23.2, 27, 34, 40, 45, 50, 56, 65, 65, 65},
    {0, 2.6, 6.2, 10.6, 15.7, 20.9, 27.1, 32.5, 40.8, 47.5, 54.8, 61, 67.8, 85, 85, 85},
    {0, 3.1, 7.9, 14, 21.2, 29.8, 38.9, 49, 61, 70, 84, 94, 103, 145, 145, 145},
    {0, 3.7, 10, 19.3, 29.8, 42, 55.4, 71, 89, 104, 123, 138, 157, 220, 220, 220},
    {0, 4.8, 14.4, 28.3, 45.9, 68.5, 89.3, 116, 144, 176, 205, 220, 250, 365, 365, 365},
    {0, 5.6, 17.7, 18.3, 57.6, 84.8, 111.9, 151, 188, 227, 266, 299, 323, 455, 455, 455},
    {0, 6.3, 20.2, 40.9, 66.7, 98.7, 130.9, 173, 217, 261, 302, 339, 377, 525, 525, 525},
    {0, 6.9, 22.4, 45.6, 74.5, 108.9, 147.9, 194, 241, 290, 328, 378, 422, 575, 575, 575},
    {0, 8.2, 27.5, 56.4, 93.2, 137.5, 182.2, 242, 296, 357, 402, 463, 515, 645, 645, 645},
    {0, 9.6, 33, 67.9, 113, 165.6, 221.7, 293, 359, 433, 505, 569, 620, 735, 735, 735},
    {0, 11.1, 38.5, 79.1, 131.1, 192.2, 259.5, 333, 413, 494, 570, 659, 722, 815, 815, 815},
    {0, 12, 41.7, 86.7, 143.9, 210, 280.3, 366, 455, 546, 626, 735, 788, 880, 880, 880},
    {0, 13.2, 46.5, 96.3, 159.8, 233.8, 311.8, 410, 508, 610, 712, 803, 882, 960, 960, 960},
    {0, 14, 49.4, 104, 170.9, 249.3, 335.6, 446, 546, 668, 773, 857, 947, 1050, 1050, 1050},
    {0, 15.1, 53.5, 110.4, 184.9, 267.6, 362.5, 473, 569, 715, 835, 910, 1020, 1120, 1120, 1120},
};

// boombike_watt.json, sampled at the nodes above (150 RPM sampled at 149).
inline constexpr double boomPower[15][16] = {
    {0, 1.2, 3.3, 6.2, 9.9, 14.3, 19.1, 24.3, 29.9, 35.8, 42, 48.6, 55.5, 62.7, 70, 76.5},
    {0, 1.4, 3.9, 7.5, 12, 17.3, 23.2, 29.6, 36.6, 43.9, 51.7, 60, 68.7, 77.8, 86.9, 95},
    {0, 1.9, 5.6, 11, 17.8, 25.9, 34.9, 44.9, 55.7, 67.3, 79.7, 92.8, 106.6, 121.1, 135.6, 147.1},
    {0, 2.7, 8, 15.9, 25.9, 37.8, 51.3, 66.2, 82.6, 100.2, 119.1, 139.2, 160.5, 182.8, 205.1, 222.9},
    {0, 3.4, 10.3, 20.4, 33.5, 49, 66.7, 86.5, 108.2, 131.7, 156.9, 183.8, 212.4, 242.4, 272.4, 296.4},
    {0, 4.1, 12.4, 24.8, 40.8, 60, 81.9, 106.5, 133.5, 162.9, 194.4, 228.1, 263.9, 301.6, 339.4, 369.6},
    {0, 4.7, 14.4, 29, 48, 70.7, 96.9, 126.2, 158.6, 193.6, 231.4, 271.8, 314.9, 360.3, 405.8, 442.2},
    {0, 5.3, 16.2, 33, 55, 81.3, 111.6, 145.7, 183.2, 223.9, 267.7, 314.7, 365, 418.1, 471.3, 513.8},
    {0, 6.4, 19.6, 40.9, 68.7, 102.2, 140.8, 184.1, 231.7, 283.3, 338.8, 398.5, 462.6, 530.8, 599, 653.5},
    {0, 7.5, 23.3, 49.1, 83.1, 124, 170.9, 223.4, 281.1, 343.5, 410.6, 482.9, 560.6, 643.4, 726.3, 792.6},
    {0, 8.9, 28, 58.7, 99, 147.3, 203, 265.2, 333.4, 407.1, 486.2, 571.2, 662.5, 759.4, 856.5, 934.1},
    {0, 10.4, 33.4, 69, 115.4, 171.3, 235.6, 307.5, 386.3, 471.3, 562.5, 660.1, 764.3, 874.5, 984.8, 1073},
    {0, 11.9, 38.4, 78.6, 131, 194, 266.7, 347.9, 436.9, 532.9, 635.7, 745.3, 861.9, 984.8, 1108, 1206.3},
    {0, 13.4, 43.2, 88.2, 146.4, 216.6, 297.6, 388.3, 487.6, 594.8, 709.4, 831.2, 960.4, 1096, 1232, 1341},
    {0, 14.7, 48, 97.4, 161.2, 238, 326.8, 426.2, 535.3, 653.1, 778.9, 912.3, 1053, 1200, 1348, 1465.5},
};

// Index of the grid segment that contains value, and the position inside it (0..1).
inline int segment(const int *nodes, int count, double value, double *fraction) {
    if (value <= nodes[0]) {
        *fraction = 0.0;
        return 0;
    }
    for (int i = 0; i < count - 1; i++) {
        if (value <= nodes[i + 1]) {
            *fraction = (value - nodes[i]) / double(nodes[i + 1] - nodes[i]);
            return i;
        }
    }
    *fraction = 1.0;
    return count - 2;
}
} // namespace detail

// Power in watts as the official app shows it for this resistance (1-100) and cadence.
inline double power(Model model, int rpm, int resistance) {
    if (rpm <= 0) {
        return 0.0;
    }
    const double(*table)[16] = model == Model::Boom ? detail::boomPower : detail::litPower;
    double resistanceFraction = 0.0;
    double rpmFraction = 0.0;
    const int row = detail::segment(detail::resistanceNodes, 15, qBound(1, resistance, 100), &resistanceFraction);
    const int column = detail::segment(detail::rpmNodes, 16, qMin(rpm, 150), &rpmFraction);
    const double low = table[row][column] * (1.0 - rpmFraction) + table[row][column + 1] * rpmFraction;
    const double high = table[row + 1][column] * (1.0 - rpmFraction) + table[row + 1][column + 1] * rpmFraction;
    return low * (1.0 - resistanceFraction) + high * resistanceFraction;
}

// Resistance (1-100) whose power at this cadence is closest to the requested watts.
inline int resistanceForPower(Model model, int rpm, double watts) {
    int best = 1;
    double bestDifference = -1.0;
    for (int resistance = 1; resistance <= 100; resistance++) {
        const double difference = qAbs(power(model, rpm, resistance) - watts);
        if (bestDifference < 0.0 || difference < bestDifference) {
            best = resistance;
            bestDifference = difference;
        }
    }
    return best;
}

// Speed in km/h from cadence, as the official app computes it.
inline double speedKmh(Model model, int rpm) {
    const double radius = model == Model::Boom ? 0.129 : 0.21;
    const double wheelMultiplier = model == Model::Boom ? 7.39 : 4.56;
    return rpm * 3.141592653589793 * radius * 2.0 / 60.0 * wheelMultiplier * 3.6;
}

// Firmware id the app uses: ro.product.id when it is NHG49K, otherwise ro.build.id.
inline QString tabletId(const QString &productId, const QString &buildId) {
    if (productId.trimmed() == QStringLiteral("NHG49K")) {
        return QStringLiteral("NHG49K");
    }
    return buildId.trimmed();
}

inline Model modelFromTabletId(const QString &id) {
    return id == QStringLiteral("NHG51K") ? Model::Boom : Model::Lit;
}

// The port name goes into "su -c chmod" (FreebeatUSB), so only a plain /dev path is accepted.
inline bool isPlainDevicePath(const QString &port) {
    if (!port.startsWith(QStringLiteral("/dev/")) || port.contains(QStringLiteral(".."))) {
        return false;
    }
    for (const QChar c : port) {
        const ushort u = c.unicode();
        const bool ok = (u >= 'a' && u <= 'z') || (u >= 'A' && u <= 'Z') || (u >= '0' && u <= '9') || u == '/' ||
                        u == '_' || u == '-' || u == '.';
        if (!ok) {
            return false;
        }
    }
    return true;
}

// UART of the bike controller: by tablet id for the three Freebeat firmwares the app
// knows the port of (NHG49K, NHG50K, NHG51K), otherwise the configured /dev path,
// otherwise /dev/ttyS4 as before.
inline QString uartPort(const QString &id, const QString &configuredPort) {
    if (id == QStringLiteral("NHG49K")) {
        return QStringLiteral("/dev/ttyS0");
    }
    if (id == QStringLiteral("NHG50K") || id == QStringLiteral("NHG51K")) {
        return QStringLiteral("/dev/ttyS4");
    }
    const QString port = configuredPort.trimmed();
    if (isPlainDevicePath(port)) {
        return port;
    }
    return QStringLiteral("/dev/ttyS4");
}

} // namespace freebeat

#endif // FREEBEATPOWER_H
