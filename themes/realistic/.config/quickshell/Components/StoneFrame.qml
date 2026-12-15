import QtQuick
import "../Core"

// Carved-stone 9-slice frame built from the repo's grand-frame.png.
// Layer-shell surfaces cannot use imgborders, so panels draw the frame in QML.
BorderImage {
    id: root

    property string frameSource: Paths.asset("chrome/grand-frame.png")
    property int borderWidth: 31
    property int scaledSource: 205
    property color fallbackColor: Theme.night

    source: Paths.fileUrl(frameSource)
    sourceSize.width: scaledSource
    sourceSize.height: scaledSource
    border.left: borderWidth
    border.right: borderWidth
    border.top: borderWidth
    border.bottom: borderWidth
    horizontalTileMode: BorderImage.Stretch
    verticalTileMode: BorderImage.Stretch
    fillMode: Image.Stretch
    smooth: true
    asynchronous: false
    cache: false
}
