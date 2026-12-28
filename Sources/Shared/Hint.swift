import Foundation

/// What to say, or do, where a Mac has keys and a phone is touched.
func hint<T>(_ mac: T, phone: T) -> T {
    #if os(macOS)
    mac
    #else
    phone
    #endif
}
