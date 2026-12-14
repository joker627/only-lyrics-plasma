import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_fontSize: fontSizeSpin.value
    property alias cfg_lineSpacing: spacingSpin.value
    property alias cfg_textAlign: alignCombo.currentIndex
    property alias cfg_bgStyle: bgCombo.currentIndex
    property alias cfg_wordHighlight: wordHighlightCheck.checked
    property alias cfg_showInstrumental: instrumentalCheck.checked
    property alias cfg_showEmptyState: emptyStateCheck.checked
    property alias cfg_useSystemAccent: systemAccentCheck.checked
    property alias cfg_customColor: colorField.text

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: bgCombo
            Kirigami.FormData.label: "Estilo de fondo:"
            model: ["Transparente puro (Solo texto)", "Cristal oscuro (Glassmorphism)", "Sombra difusa suave"]
        }

        QQC2.ComboBox {
            id: alignCombo
            Kirigami.FormData.label: "Alineación del texto:"
            model: ["Izquierda", "Centrado", "Derecha"]
        }

        QQC2.SpinBox {
            id: fontSizeSpin
            Kirigami.FormData.label: "Tamaño de fuente (px):"
            from: 14
            to: 38
        }

        QQC2.SpinBox {
            id: spacingSpin
            Kirigami.FormData.label: "Espaciado entre versos:"
            from: 4
            to: 24
        }

        QQC2.CheckBox {
            id: wordHighlightCheck
            Kirigami.FormData.label: "Animación karaoke:"
            text: "Resaltar palabra por palabra"
        }

        QQC2.CheckBox {
            id: instrumentalCheck
            Kirigami.FormData.label: "Secciones:"
            text: "Mostrar indicador de Coro e Instrumental"
        }

        QQC2.CheckBox {
            id: emptyStateCheck
            Kirigami.FormData.label: "Estado en reposo:"
            text: "Mostrar aviso cuando no hay canción o letra"
        }

        QQC2.CheckBox {
            id: systemAccentCheck
            Kirigami.FormData.label: "Color del verso activo:"
            text: "Usar color de acento del tema de Plasma"
        }

        QQC2.TextField {
            id: colorField
            Kirigami.FormData.label: "Color HEX personalizado:"
            enabled: !systemAccentCheck.checked
            placeholderText: "#FFFFFF"
            maximumLength: 9
        }
    }
}
