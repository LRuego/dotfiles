// components/bar/Bar.qml
import Quickshell
import QtQuick
import qs.core
import qs.components.base

PanelWindow {
    id: root

    // --- SCALE PROPERTIES ---
    // Bar passes these to its modules; modules keep Theme defaults of their own so they also work on their own.
    property int    iconSize: Theme.iconSize
    property int    textSize: Theme.fontSizeSmall
    property string textFont: Theme.fontFamily

    // --- SCREEN (injected by Variants in shell.qml) ---
    property var modelData
    screen: modelData

    // --- WINDOW CONFIG ---
    anchors {
        top:   true
        left:  true
        right: true
    }

    implicitHeight: 24
    color:          Theme.barBackground

    Item {
        anchors.fill: parent

        // --- LEFT ---
        Row {
            anchors {
                left:       parent.left
                leftMargin: 15
                top:        parent.top
                bottom:     parent.bottom
            }
            spacing: 10

            DateTime    { iconSize: root.iconSize; textSize: root.textSize; textFont: root.textFont }

            Workspaces  { enclosed: true; indicatorStyle: "pills"; screen: root.modelData }
        }

        // --- ABSOLUTE CENTER ---
        WindowTitle {
            anchors.horizontalCenter: parent.horizontalCenter
            height:   parent.height
            screen:   root.modelData
            textSize: root.textSize
            textFont: root.textFont
        }

        // --- RIGHT ---
        Row {
            anchors {
                right:       parent.right
                rightMargin: 15
                top:         parent.top
                bottom:      parent.bottom
            }
            spacing: 10

            Tray            { iconSize: 14 } // tray icons are app-supplied and read best a little smaller than the bar's
            Tower           { iconSize: root.iconSize; textSize: root.textSize; textFont: root.textFont }
            SystemResources { iconSize: root.iconSize; textSize: root.textSize; textFont: root.textFont }
            Volume          { iconSize: root.iconSize; textSize: root.textSize; textFont: root.textFont }
            Connectivity    { iconSize: root.iconSize; textSize: root.textSize; textFont: root.textFont }
            Notifications   { iconSize: root.iconSize }
        }
    }
}
