import QtQuick
import QtQuick.Controls as QQC2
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

    Plasma5Support.DataSource {
        id: cacheCleaner
        engine: "executable"
        connectedSources: []
        onNewData: function(src, data) {
            disconnectSource(src);
            const exitCode = data["exit code"] !== undefined ? data["exit code"] : 0;
            clearStatusLabel.text = exitCode === 0 ? "Cache cleared!" : "Failed to clear cache";
        }
    }

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: panelWidthSpin
            Kirigami.FormData.label: "Ancho en barra (px):"
            from: 140; to: 600; stepSize: 20
        }
        QQC2.ComboBox {
            id: bgCombo
            Kirigami.FormData.label: "Background Style:"
            model: ["Transparent (Floating Text)", "Dark Glass", "Soft Shadow"]
        }
        QQC2.ComboBox {
            id: alignCombo
            Kirigami.FormData.label: "Text Alignment:"
            model: ["Left", "Center", "Right"]
        }
        QQC2.SpinBox {
            id: fontSizeSpin
            Kirigami.FormData.label: "Active Font Size (px):"
            from: 14; to: 42; stepSize: 1
        }
        QQC2.SpinBox {
            id: lineSpacingSpin
            Kirigami.FormData.label: "Line Spacing (px):"
            from: 4; to: 28; stepSize: 2
        }
        QQC2.CheckBox {
            id: wordHighlightCheck
            Kirigami.FormData.label: "Karaoke Mode:"
            text: "Word-by-word progress highlight"
        }
        QQC2.CheckBox {
            id: showInstrumentalCheck
            Kirigami.FormData.label: "Instrumental Gaps:"
            text: "Show instrumental badge on long breaks"
        }
        QQC2.CheckBox {
            id: showEmptyCheck
            Kirigami.FormData.label: "Idle Pill:"
            text: "Show prompt when nothing is playing"
        }
        QQC2.CheckBox {
            id: systemAccentCheck
            Kirigami.FormData.label: "Highlight Color:"
            text: "Use Plasma system accent color"
        }
        RowLayout {
            Kirigami.FormData.label: "Custom Color (HEX):"
            enabled: !systemAccentCheck.checked
            QQC2.TextField {
                id: customColorField
                implicitWidth: 100
                placeholderText: "#FFFFFF"
                validator: RegularExpressionValidator {
                    regularExpression: /^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$/
                }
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
        RowLayout {
            Kirigami.FormData.label: "Local Cache:"
            QQC2.Button {
                text: "Clear Lyrics Cache"
                icon.name: "edit-clear"
                onClicked: cacheCleaner.connectSource("rm -f ~/.cache/only-lyrics/*.json")
            }
            QQC2.Label { id: clearStatusLabel; text: ""; color: Kirigami.Theme.positiveTextColor }
        }
    }
}
