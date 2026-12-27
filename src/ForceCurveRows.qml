import QtQuick 2.12
import QtQml 2.15
import QtQuick.Layouts 1.12
import QtQuick.Controls 2.15

// The options of the Force Curve tile in its section of the tile settings, the ones of the panel on the home page
// (ChartTilePanel). The texts and the settings are those of the page (settings-tiles.qml): the search of the settings
// looks for them there
ColumnLayout {
    id: rows

    // the page: settings, forceCurveNumbersLabel, forceCurveAverageLabels and so on
    property var page: null
    // the title of the section, for a screen reader
    property string tileTitle

    Layout.fillWidth: true
    spacing: 0

    // As in TileChartRows. Classic look: a list as wide as its longest value, but it leaves the longest word of its label
    // and the OK button their room. Modern look: no limit here, UiComboBox and UiSettingsRow size it
    function listMaxWidth(list, okButton) {
        var row = list.parent
        return window.ui.modern || !row ? Number.POSITIVE_INFINITY
                                        : Math.max(120, row.width - row.wordWidth - okButton.implicitWidth - 2 * row.spacing)
    }

    function saved() { toast.show(qsTranslate("settings-tiles", "Setting saved!")) }

    UiSwitchDelegate {
        Binding on font.pixelSize { when: window.scaledFontPx > 0; value: window.rowScaledPx; restoreMode: Binding.RestoreBindingOrValue }
        text: rows.page ? rows.page.forceCurveNumbersLabel : ""
        // Qt 5.15 gives a SwitchDelegate no press or toggle action (settings-tiles.qml, cadenceColorEnabled)
        Accessible.name: text
        Accessible.checkable: true
        Accessible.checked: checked
        Accessible.onPressAction: { checked = !checked; clicked() }
        spacing: 0
        padding: 0
        checked: rows.page ? rows.page.settings.tile_force_curve_numbers : false
        Layout.fillWidth: true
        onClicked: rows.page.settings.tile_force_curve_numbers = checked
    }
    UiSwitchDelegate {
        Binding on font.pixelSize { when: window.scaledFontPx > 0; value: window.rowScaledPx; restoreMode: Binding.RestoreBindingOrValue }
        text: rows.page ? rows.page.forceCurvePreviousLabel : ""
        Accessible.name: text
        Accessible.checkable: true
        Accessible.checked: checked
        Accessible.onPressAction: { checked = !checked; clicked() }
        spacing: 0
        padding: 0
        checked: rows.page ? rows.page.settings.tile_force_curve_previous : false
        Layout.fillWidth: true
        onClicked: rows.page.settings.tile_force_curve_previous = checked
    }

    UiSettingsRow {
        spacing: 10
        Label {
            id: averageLabel
            Layout.columnSpan: parent.stackedRow ? parent.columns : 1
            text: rows.page ? rows.page.forceCurveAverageLabel : ""
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            horizontalAlignment: window.ui.modern ? Text.AlignLeft : Text.AlignRight
        }
        ValueComboBox {
            id: averageList
            Accessible.name: rows.tileTitle + ", " + averageLabel.text + " " + displayText
            model: ["off", "last5", "workout"]
            labels: rows.page ? rows.page.forceCurveAverageLabels : ({})
            savedText: rows.page ? rows.page.settings.tile_force_curve_average : ""
            fitWidestItem: true
            Layout.maximumWidth: rows.listMaxWidth(averageList, okAverageButton)
            Layout.fillHeight: false
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        UiButton {
            id: okAverageButton
            text: qsTranslate("settings-tiles", "OK")
            enabled: averageList.dirty
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            onClicked: { rows.page.settings.tile_force_curve_average = averageList.value; rows.saved() }
        }
    }

    UiSettingsRow {
        spacing: 10
        Label {
            id: goalLabel
            Layout.columnSpan: parent.stackedRow ? parent.columns : 1
            text: rows.page ? rows.page.forceCurveGoalLabel : ""
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            horizontalAlignment: window.ui.modern ? Text.AlignLeft : Text.AlignRight
        }
        ValueComboBox {
            id: goalList
            Accessible.name: rows.tileTitle + ", " + goalLabel.text + " " + displayText
            // the arch is that of a rower: with a SkiErg connected it is not offered
            model: rootItem.forceCurve.archOffered === false ? ["off", "best"] : ["off", "arch", "best"]
            labels: rows.page ? rows.page.forceCurveGoalLabels : ({})
            savedText: rows.page ? (rows.page.settings.tile_force_curve_goal === "arch" && rootItem.forceCurve.archOffered === false
                                    ? "best" : rows.page.settings.tile_force_curve_goal) : ""
            fitWidestItem: true
            Layout.maximumWidth: rows.listMaxWidth(goalList, okGoalButton)
            Layout.fillHeight: false
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }
        UiButton {
            id: okGoalButton
            text: qsTranslate("settings-tiles", "OK")
            enabled: goalList.dirty
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            onClicked: { rows.page.settings.tile_force_curve_goal = goalList.value; rows.saved() }
        }
    }

    UiSettingsRow {
        spacing: 10
        Label {
            id: peakLabel
            Layout.columnSpan: parent.stackedRow ? parent.columns : 1
            text: rows.page ? rows.page.forceCurvePeakLabel : ""
            wrapMode: window.ui.modern ? Text.WordWrap : window.labelWrap
            Layout.fillWidth: true
            horizontalAlignment: window.ui.modern ? Text.AlignLeft : Text.AlignRight
        }
        UiComboBox {
            id: peakList
            Accessible.name: rows.tileTitle + ", " + peakLabel.text + " " + displayText
            model: ["40", "45", "50"]
            savedText: rows.page ? rows.page.settings.tile_force_curve_peak : 45
            Layout.fillHeight: false
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            onActivated: displayText = currentValue
        }
        UiButton {
            text: qsTranslate("settings-tiles", "OK")
            enabled: peakList.dirty
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            onClicked: { rows.page.settings.tile_force_curve_peak = parseInt(peakList.displayText); rows.saved() }
        }
    }
}
