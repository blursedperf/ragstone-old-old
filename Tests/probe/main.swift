import AVFoundation
import Foundation
import PDFKit

// Signed with the app's own entitlements, then tries what the app must not be able to do.
func tryConnect(_ family: Int32, _ type: Int32) -> Int32 {
    let fd = socket(family, type, 0)
    guard fd >= 0 else { return errno }
    defer { close(fd) }
    var a = sockaddr_in()
    a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    a.sin_family = sa_family_t(AF_INET)
    a.sin_port = UInt16(9).bigEndian
    a.sin_addr.s_addr = inet_addr("127.0.0.1")
    let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
    return r == 0 ? 0 : errno
}
func tryListen() -> Int32 {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { return errno }
    defer { close(fd) }
    var a = sockaddr_in()
    a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    a.sin_family = sa_family_t(AF_INET)
    a.sin_addr.s_addr = inet_addr("127.0.0.1")
    let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
    return r == 0 && listen(fd, 1) == 0 ? 0 : errno
}
check(tryConnect(AF_INET, SOCK_STREAM) == EPERM, "TCP out is denied by the sandbox")
check(tryConnect(AF_INET, SOCK_DGRAM) == EPERM, "UDP out is denied by the sandbox")
check(tryListen() == EPERM, "listening is denied by the sandbox")
let home = String(cString: getpwuid(getuid()).pointee.pw_dir)
check((try? FileManager.default.contentsOfDirectory(atPath: home + "/Documents")) == nil, "Documents is out of reach")
check((try? FileManager.default.contentsOfDirectory(atPath: home + "/.ssh")) == nil, ".ssh is out of reach")

// What the app does need must still work under the same restrictions.
let tmp = FileManager.default.temporaryDirectory
let pdf = tmp.appendingPathComponent("p.pdf"), video = tmp.appendingPathComponent("v.mp4"), audio = tmp.appendingPathComponent("a.wav")
Samples.pdf(pdf)
let marked = PDFDocument(url: pdf)!
marked.page(at: 0)!.addAnnotation(PDFAnnotation(bounds: CGRect(x: 40, y: 390, width: 90, height: 30), forType: .highlight, withProperties: nil))
try marked.dataRepresentation()!.write(to: pdf, options: .atomic)
check(PDFDocument(url: pdf)?.page(at: 0)?.annotations.first?.type == "Highlight", "PDF markup works in the sandbox")
try Samples.wav(audio)
try? FileManager.default.removeItem(at: video)
try Samples.video(video)
for url in [audio, video] {
    let player = AVPlayer(url: url)
    player.isMuted = true
    player.play()
    let end = Date().addingTimeInterval(8)
    while player.currentTime().seconds < 0.2, Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    check(player.currentTime().seconds >= 0.2, "\(url.pathExtension) plays in the sandbox: \(String(describing: player.currentItem?.error))")
}
let resolver = EmbedResolver(root: tmp)
check(resolver.resolve("p.pdf", from: tmp.appendingPathComponent("n.md")) != nil, "embeds resolve in the sandbox")
finish("sandbox probe")
