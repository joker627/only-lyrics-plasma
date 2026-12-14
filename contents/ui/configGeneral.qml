import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as Plasma5Support

KCM.SimpleKCM {
    property alias cfg_fontSize: fontSizeSpin.value
    property alias cfg_lineSpacing: lineSpacingSpin.value
    property alias cfg_textAlign: alignCombo.currentIndex
    property alias cfg_bgStyle: bgCombo.currentIndex
    property alias cfg_wordHighlight: wordHighlightCheck.checked
    property alias cfg_showInstrumental: showInstrumentalCheck.checked
    property alias cfg_showEmptyState: showEmptyCheck.checked
    property alias cfg_useSystemAccent: systemAccentCheck.checked
    property alias cfg_customColor: customColorField.text
    property alias cfg_panelWidth: panelWidthSpin.value
    property alias cfg_marqueePanel: marqueePanelCheck.checked
    property alias cfg_cachePlainTtlHours: cachePlainTtlSpin.value

    Plasma5Support.DataSource {
        id: cacheCleaner
        engine: "executable"
        connectedSources: []
        onNewData: function(src, data) {
            disconnectSource(src);
            const exitCode = data["exit code"] !== undefined ? data["exit code"] : 0;
            clearStatusLabel.text = exitCode === 0 ? i18n("Cache cleared!") : i18n("Failed to clear cache");
        }
    }

    ColorDialog {
        id: colorPickerDialog
        title: i18n("Choose Highlight Color")
        selectedColor: customColorField.acceptableInput ? customColorField.text : "#FFFFFF"
        onAccepted: customColorField.text = selectedColor.toString().toUpperCase()
    }

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: panelWidthSpin
            Kirigami.FormData.label: i18n("Panel Width (px):")
            from: 140; to: 600; stepSize: 20
        }
        QQC2.CheckBox {
            id: marqueePanelCheck
            Kirigami.FormData.label: i18n("Panel Scrolling:")
            text: i18n("Smoothly scroll long lines in panel")
        }
        QQC2.ComboBox {
            id: bgCombo
            Kirigami.FormData.label: i18n("Background Style:")
            model: [
                i18n("Transparent (Floating Text)"),
                i18n("Dark Glass"),
                i18n("Soft Shadow")
            ]
        }
        QQC2.ComboBox {
            id: alignCombo
            Kirigami.FormData.label: i18n("Text Alignment:")
            model: [i18n("Left"), i18n("Center"), i18n("Right")]
        }
        QQC2.SpinBox {
            id: fontSizeSpin
            Kirigami.FormData.label: i18n("Active Font Size (px):")
            from: 14; to: 42; stepSize: 1
        }
        QQC2.SpinBox {
            id: lineSpacingSpin
            Kirigami.FormData.label: i18n("Line Spacing (px):")
            from: 4; to: 28; stepSize: 2
        }
        QQC2.CheckBox {
            id: wordHighlightCheck
            Kirigami.FormData.label: i18n("Karaoke Mode:")
            text: i18n("Word-by-word progress highlight")
        }
        QQC2.CheckBox {
            id: showInstrumentalCheck
            Kirigami.FormData.label: i18n("Instrumental Gaps:")
            text: i18n("Show instrumental badge on long breaks")
        }
        QQC2.CheckBox {
            id: showEmptyCheck
            Kirigami.FormData.label: i18n("Idle Pill:")
            text: i18n("Show prompt when nothing is playing")
        }
        QQC2.CheckBox {
            id: systemAccentCheck
            Kirigami.FormData.label: i18n("Highlight Color:")
            text: i18n("Use Plasma system accent color")
        }
        RowLayout {
            Kirigami.FormData.label: i18n("Custom Color (HEX):")
            enabled: !systemAccentCheck.checked
            QQC2.TextField {
                id: customColorField
                implicitWidth: 100
                placeholderText: "#FFFFFF"
                validator: RegularExpressionValidator {
                    regularExpression: /^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$/
                }
            }
            QQC2.Button {
                icon.name: "color-management"
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: i18n("Pick color")
                onClicked: colorPickerDialog.open()
            }
            Repeater {
                model: ["#FFFFFF", "#38BDF8", "#A855F7", "#34D399", "#FBBF24"]
                delegate: QQC2.ToolButton {
                    implicitWidth: 26; implicitHeight: 26
                    background: Rectangle { radius: 13; color: modelData; border.width: 1; border.color: "#64748B" }
                    onClicked: customColorField.text = modelData
                }
            }
        }
        QQC2.SpinBox {
            id: cachePlainTtlSpin
            Kirigami.FormData.label: i18n("Plain Lyrics Retry (h):")
            from: 0; to: 720; stepSize: 6
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.text: i18n("Re-check cached unsynced lyrics after N hours (0 = never)")
        }
        RowLayout {
            Kirigami.FormData.label: i18n("Local Cache:")
            QQC2.Button {
                text: i18n("Clear Lyrics Cache")
                icon.name: "edit-clear"
                onClicked: cacheCleaner.connectSource("rm -f ~/.cache/only-lyrics/*.json")
            }
            QQC2.Label { id: clearStatusLabel; text: ""; color: Kirigami.Theme.positiveTextColor }
        }
    }
}
