// components/tower/IconCaption.qml
import QtQuick
import QtQuick.Effects

// Text with an icon before it (a fixed size, centred on the text). Used for the flask in the labs card.
Item {
    id: root

    property url    icon:      ""
    property real   aspect:    450 / 504 // the icon's width / height (the flask's)
    property int    iconSize:  14        // the icon's height
    property string text:      ""
    property color  color:     "white"
    property color  iconColor: root.color
    property int    gap:       7
    property font   font

    implicitWidth:  img.width + root.gap + label.implicitWidth
    implicitHeight: Math.max(label.implicitHeight, img.height)

    Text {
        id:    label
        x:     img.width + root.gap
        anchors.verticalCenter: parent.verticalCenter
        text:  root.text
        color: root.color
        font:  root.font
    }

    Image {
        id: img
        height:     root.iconSize
        width:      Math.round(root.iconSize * root.aspect)
        anchors.verticalCenter: parent.verticalCenter
        source:     root.icon
        sourceSize: Qt.size(img.width * 2, img.height * 2)
        smooth:     true
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization:      1.0
            colorizationColor: root.iconColor
        }
    }
}
