import QtQuick
import "../Core"

// Carved-stone 9-slice frame built from the repo's grand-frame.png.
// Layer-shell surfaces cannot use imgborders, so panels draw the frame in QML.
// BorderImage has no writable sourceSize, so the 2048px source is sliced with
// Image.sourceClipRect: sourceBorder is the 205px-scaled slice mapped back to
// native pixels and borderWidth is the destination corner size.
Item {
    id: root

    property string frameSource: Paths.asset("chrome/grand-frame.png")
    property int borderWidth: 31
    property int scaledSource: 205
    property color fallbackColor: Theme.night

    readonly property string sourceUrl: Paths.fileUrl(frameSource)
    readonly property int nativeSize: 2048
    readonly property int sourceBorder: Math.round(borderWidth * nativeSize / scaledSource)
    readonly property int edgeWidth: Math.max(0, width - borderWidth * 2)
    readonly property int edgeHeight: Math.max(0, height - borderWidth * 2)
    readonly property int middleSource: Math.max(0, nativeSize - sourceBorder * 2)

    // Top-left corner
    Image {
        x: 0
        y: 0
        width: root.borderWidth
        height: root.borderWidth
        source: root.sourceUrl
        sourceClipRect: Qt.rect(0, 0, root.sourceBorder, root.sourceBorder)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Top edge
    Image {
        x: root.borderWidth
        y: 0
        width: root.edgeWidth
        height: root.borderWidth
        visible: width > 0
        source: root.sourceUrl
        sourceClipRect: Qt.rect(root.sourceBorder, 0, root.middleSource, root.sourceBorder)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Top-right corner
    Image {
        x: root.width - root.borderWidth
        y: 0
        width: root.borderWidth
        height: root.borderWidth
        source: root.sourceUrl
        sourceClipRect: Qt.rect(root.nativeSize - root.sourceBorder, 0, root.sourceBorder, root.sourceBorder)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Left edge
    Image {
        x: 0
        y: root.borderWidth
        width: root.borderWidth
        height: root.edgeHeight
        visible: height > 0
        source: root.sourceUrl
        sourceClipRect: Qt.rect(0, root.sourceBorder, root.sourceBorder, root.middleSource)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Right edge
    Image {
        x: root.width - root.borderWidth
        y: root.borderWidth
        width: root.borderWidth
        height: root.edgeHeight
        visible: height > 0
        source: root.sourceUrl
        sourceClipRect: Qt.rect(root.nativeSize - root.sourceBorder, root.sourceBorder, root.sourceBorder, root.middleSource)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Bottom-left corner
    Image {
        x: 0
        y: root.height - root.borderWidth
        width: root.borderWidth
        height: root.borderWidth
        source: root.sourceUrl
        sourceClipRect: Qt.rect(0, root.nativeSize - root.sourceBorder, root.sourceBorder, root.sourceBorder)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Bottom edge
    Image {
        x: root.borderWidth
        y: root.height - root.borderWidth
        width: root.edgeWidth
        height: root.borderWidth
        visible: width > 0
        source: root.sourceUrl
        sourceClipRect: Qt.rect(root.sourceBorder, root.nativeSize - root.sourceBorder, root.middleSource, root.sourceBorder)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }

    // Bottom-right corner
    Image {
        x: root.width - root.borderWidth
        y: root.height - root.borderWidth
        width: root.borderWidth
        height: root.borderWidth
        source: root.sourceUrl
        sourceClipRect: Qt.rect(root.nativeSize - root.sourceBorder, root.nativeSize - root.sourceBorder, root.sourceBorder, root.sourceBorder)
        fillMode: Image.Stretch
        smooth: true
        asynchronous: false
    }
}
