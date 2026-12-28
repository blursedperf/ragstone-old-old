import Foundation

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
finish("sandbox probe")
