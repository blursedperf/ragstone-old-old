import AppKit

/// Saves a picture of a window with no frame, such as the Drawbridge.
func shot(_ panel: NSWindow, _ name: String) {
    spin(0.1)
    let content = panel.contentView!
    content.layoutSubtreeIfNeeded()
    let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
    content.cacheDisplay(in: content.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent(name + ".png"))
}
