//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2026 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

// This file is a modified copy of
// <https://github.com/swiftlang/swift/blob/main/stdlib/public/Synchronization/Disconnected.swift>,
// distributed under the Apache License v2.0 with Runtime Library Exception
// quoted above. The license text is available at
// <https://swift.org/LICENSE.txt>.

/// A wrapper that holds a value in a disconnected isolation region.
///
/// This is a vendored copy of the `Disconnected` type of the Synchronization
/// module, introduced by SE-0538:
/// <https://github.com/swiftlang/swift-evolution/blob/main/proposals/0538-disconnected.md>
struct Disconnected<Value: ~Copyable>: ~Copyable, Sendable {
    // This is safe since the only values assigned are sent into `Disconnected`.
    nonisolated(unsafe) var _value: Value
    
    /// Creates a disconnected wrapper around the given value.
    @inline(always)
    init(_ value: consuming sending Value) {
        self._value = value
    }
    
    /// Consumes the wrapper and returns the wrapped value.
    @inline(always)
    consuming func consume() -> sending Value {
        let value = consume _value
        return value
    }
    
    /// Replaces the wrapped value with a new value and returns the
    /// previous one.
    @inline(always)
    @discardableResult
    mutating func exchange(
        newValue: consuming sending Value
    ) -> sending Value {
        let old = consume _value
        self = Disconnected(newValue)
        return old
    }
    
    /// Calls `body` with mutable access to the wrapped value.
    ///
    /// If `body` throws, the wrapper retains whatever value the closure
    /// last left in storage and the error propagates to the caller.
    @inline(always)
    mutating func withValue<Return: ~Copyable, Failure>(
        body: (inout sending Value) throws(Failure) -> Return
    ) throws(Failure) -> Return {
        var value = consume _value
        let result: Return
        do throws(Failure) {
            result = try body(&value)
        } catch {
            self = Disconnected(value)
            throw error
        }
        self = Disconnected(value)
        return result
    }
}
