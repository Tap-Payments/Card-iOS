//
//  TapLog.swift
//  Card-iOS
//

import Foundation

/// Writes a step of the card's flow to the console, in debug builds only.
///
/// Some messages carry 3ds urls and the values a passkey callback came back with. `NSLog` writes
/// to the device's system log, which outlives the app and other tools can read, so a release
/// build logs nothing. The message is an autoclosure: in release it is never even built.
///
/// The message is passed as an argument, never as the format: a url's percent escapes
/// (`%2F`, `%40`) would otherwise be read as format specifiers.
/// - Parameter message: What happened
@inline(__always)
internal func tapLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    NSLog("%@", message())
    #endif
}
