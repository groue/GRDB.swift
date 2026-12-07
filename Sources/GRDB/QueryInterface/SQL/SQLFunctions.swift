/// The `ABS` SQL function.
///
/// For example:
///
/// ```swift
/// // ABS(amount)
/// abs(Column("amount"))
/// ```
public func abs(_ value: some SQLSpecificExpressible) -> SQLExpression {
    .function("ABS", [value.sqlExpression])
}

/// The `AVG` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // AVG(length)
/// average(Column("length"))
///
/// // AVG(length) FILTER (WHERE length > 0)
/// average(Column("length"), filter: Column("length") > 0)
/// ```
public func average(
    _ value: some SQLSpecificExpressible,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "AVG", [value.sqlExpression],
        filter: filter?.sqlExpression)
}

/// The `CAST` SQL function.
///
/// For example:
///
/// ```swift
/// // CAST(value AS REAL)
/// cast(Column("value"), as: .real)
/// ```
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_expr.html#castexpr>
public func cast(_ expression: some SQLSpecificExpressible, as storageClass: Database.StorageClass) -> SQLExpression {
    .cast(expression.sqlExpression, as: storageClass)
}

/// The `COALESCE` SQL function.
///
/// For example:
///
/// ```swift
/// // COALESCE(value1, value2, ...)
/// coalesce([Column("value1"), Column("value2"), ...])
/// ```
///
/// Unlike the SQL function, `coalesce` accepts any number of arguments.
/// When `values` is empty, the result is `NULL`. When `values` contains a
/// single value, the result is this value. `COALESCE` is used for
/// two or more values.
public func coalesce(_ values: some Collection<any SQLSpecificExpressible>) -> SQLExpression {
    // SQLite COALESCE wants at least two arguments.
    // There is no reason to apply the same limitation.
    guard let value = values.first else {
        return .null
    }
    if values.count > 1 {
        return .function("COALESCE", values.map { $0.sqlExpression })
    } else {
        return value.sqlExpression
    }
}

/// The `COUNT` SQL function.
///
/// For example:
///
/// ```swift
/// // COUNT(email)
/// count(Column("email"))
/// ```
public func count(_ counted: some SQLSpecificExpressible) -> SQLExpression {
    .count(counted.sqlExpression)
}

/// The `COUNT(DISTINCT)` SQL function.
///
/// For example:
///
/// ```swift
/// // COUNT(DISTINCT email)
/// count(distinct: Column("email"))
/// ```
public func count(distinct value: some SQLSpecificExpressible) -> SQLExpression {
    .countDistinct(value.sqlExpression)
}

extension SQLSpecificExpressible {
    /// The `IFNULL` SQL function.
    ///
    /// For example:
    ///
    /// ```swift
    /// // IFNULL(name, 'Anonymous')
    /// Column("name") ?? "Anonymous"
    /// ```
    public static func ?? (lhs: Self, rhs: some SQLExpressible) -> SQLExpression {
        .function("IFNULL", [lhs.sqlExpression, rhs.sqlExpression])
    }
}

/// The `LENGTH` SQL function.
///
/// For example:
///
/// ```swift
/// // LENGTH(name)
/// length(Column("name"))
/// ```
public func length(_ value: some SQLSpecificExpressible) -> SQLExpression {
    .function("LENGTH", [value.sqlExpression])
}

/// The `MAX` SQL multi-argument function.
///
/// For example:
///
/// ```swift
/// // MAX(score, 1000)
/// max(Column("score"), 1000)
/// ```
public func max(
    _ value1: any SQLSpecificExpressible,
    _ value2: any SQLExpressible,
    _ values: any SQLExpressible...
) -> SQLExpression {
    .simpleFunction("MAX", [value1.sqlExpression, value2.sqlExpression] + values.map(\.sqlExpression))
}

/// The `MAX` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // MAX(score)
/// max(Column("score"))
///
/// // MAX(score) FILTER (WHERE score < 0)
/// max(Column("score"), filter: Column("score") < 0)
/// ```
public func max(
    _ value: some SQLSpecificExpressible,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "MAX", [value.sqlExpression],
        filter: filter?.sqlExpression)
}

/// The `MIN` SQL multi-argument function.
///
/// For example:
///
/// ```swift
/// // MIN(score, 1000)
/// min(Column("score"), 1000)
/// ```
public func min(
    _ value1: any SQLSpecificExpressible,
    _ value2: any SQLExpressible,
    _ values: any SQLExpressible...
) -> SQLExpression {
    .simpleFunction("MIN", [value1.sqlExpression, value2.sqlExpression] + values.map(\.sqlExpression))
}

/// The `MIN` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // MIN(score)
/// min(Column("score"))
///
/// // MIN(score) FILTER (WHERE score > 0)
/// min(Column("score"), filter: Column("score") > 0)
/// ```
public func min(
    _ value: some SQLSpecificExpressible,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "MIN", [value.sqlExpression],
        filter: filter?.sqlExpression)
}

#if GRDBCUSTOMSQLITE || SQLITE_HAS_CODEC
/// The `SUM` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // SUM(amount)
/// sum(Column("amount"))
/// ```
///
/// See also ``total(_:orderBy:filter:)``.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_aggfunc.html#sumunc>.
public func sum(
    _ value: some SQLSpecificExpressible,
    orderBy ordering: (any SQLOrderingTerm)? = nil,
    filter: (any SQLSpecificExpressible)? = nil)
-> SQLExpression
{
    .aggregateFunction(
        "SUM", [value.sqlExpression],
        ordering: ordering?.sqlOrdering,
        filter: filter?.sqlExpression)
}
#else
/// The `SUM` SQL aggregate function, with an ordering.
///
/// For example:
///
/// ```swift
/// // SUM(amount ORDER BY date)
/// sum(Column("amount"), orderBy: Column("date"))
/// ```
///
/// See also ``total(_:orderBy:filter:)``.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_aggfunc.html#sumunc>.
@available(anyAppleOS 26, *) // SQLite 3.44.0+
public func sum(
    _ value: some SQLSpecificExpressible,
    orderBy ordering: any SQLOrderingTerm,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "SUM", [value.sqlExpression],
        ordering: ordering.sqlOrdering,
        filter: filter?.sqlExpression)
}

/// The `SUM` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // SUM(amount)
/// sum(Column("amount"))
///
/// // SUM(amount) FILTER (WHERE amount > 0)
/// sum(Column("amount"), filter: Column("amount") > 0)
/// ```
///
/// See also ``total(_:filter:)``.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_aggfunc.html#sumunc>.
public func sum(
    _ value: some SQLSpecificExpressible,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "SUM", [value.sqlExpression],
        filter: filter?.sqlExpression)
}
#endif

#if GRDBCUSTOMSQLITE || SQLITE_HAS_CODEC
/// The `TOTAL` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // TOTAL(amount)
/// total(Column("amount"))
/// ```
///
/// See also ``sum(_:orderBy:filter:)``.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_aggfunc.html#sumunc>.
public func total(
    _ value: some SQLSpecificExpressible,
    orderBy ordering: (any SQLOrderingTerm)? = nil,
    filter: (any SQLSpecificExpressible)? = nil)
-> SQLExpression
{
    .aggregateFunction(
        "TOTAL", [value.sqlExpression],
        ordering: ordering?.sqlOrdering,
        filter: filter?.sqlExpression)
}
#else
/// The `TOTAL` SQL aggregate function, with an ordering.
///
/// For example:
///
/// ```swift
/// // TOTAL(amount ORDER BY date)
/// total(Column("amount"), orderBy: Column("date"))
/// ```
///
/// See also ``sum(_:orderBy:filter:)``.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_aggfunc.html#sumunc>.
@available(anyAppleOS 26, *) // SQLite 3.44.0+
public func total(
    _ value: some SQLSpecificExpressible,
    orderBy ordering: any SQLOrderingTerm,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "TOTAL", [value.sqlExpression],
        ordering: ordering.sqlOrdering,
        filter: filter?.sqlExpression)
}

/// The `TOTAL` SQL aggregate function.
///
/// For example:
///
/// ```swift
/// // TOTAL(amount)
/// total(Column("amount"))
///
/// // TOTAL(amount) FILTER (WHERE amount > 0)
/// total(Column("amount"), filter: Column("amount") > 0)
/// ```
///
/// See also ``sum(_:filter:)``.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_aggfunc.html#sumunc>.
public func total(
    _ value: some SQLSpecificExpressible,
    filter: (any SQLSpecificExpressible)? = nil
) -> SQLExpression {
    .aggregateFunction(
        "TOTAL", [value.sqlExpression],
        filter: filter?.sqlExpression)
}
#endif

// MARK: - String functions

extension SQLSpecificExpressible {
    /// An SQL expression that calls the Foundation
    /// `String.capitalized` property.
    ///
    /// For example:
    ///
    /// ```swift
    /// Column("name").capitalized
    /// ```
    public var capitalized: SQLExpression {
        DatabaseFunction.capitalize(sqlExpression)
    }
    
    /// An SQL expression that calls the Swift
    /// `String.lowercased()` method.
    ///
    /// For example:
    ///
    /// ```swift
    /// Column("name").lowercased
    /// ```
    public var lowercased: SQLExpression {
        DatabaseFunction.lowercase(sqlExpression)
    }
    
    /// An SQL expression that calls the Swift
    /// `String.uppercased()` method.
    ///
    /// For example:
    ///
    /// ```swift
    /// Column("name").uppercased
    /// ```
    public var uppercased: SQLExpression {
        DatabaseFunction.uppercase(sqlExpression)
    }
}

extension SQLSpecificExpressible {
    /// An SQL expression that calls the Foundation
    /// `String.localizedCapitalized` property.
    ///
    /// For example:
    ///
    /// ```swift
    /// Column("name").localizedCapitalized
    /// ```
    public var localizedCapitalized: SQLExpression {
        DatabaseFunction.localizedCapitalize(sqlExpression)
    }
    
    /// An SQL expression that calls the Foundation
    /// `String.localizedLowercase` property.
    ///
    /// For example:
    ///
    /// ```swift
    /// Column("name").localizedLowercased
    /// ```
    public var localizedLowercased: SQLExpression {
        DatabaseFunction.localizedLowercase(sqlExpression)
    }
    
    /// An SQL expression that calls the Foundation
    /// `String.localizedUppercase` property.
    ///
    /// For example:
    ///
    /// ```swift
    /// Column("name").localizedUppercased
    /// ```
    public var localizedUppercased: SQLExpression {
        DatabaseFunction.localizedUppercase(sqlExpression)
    }
}

// MARK: - Date functions

/// A date modifier for SQLite date functions.
///
/// For example:
///
/// ```swift
/// // DATETIME(date, '1 days', 'start of day')
/// dateTime(Column("date"), .day(1), .startOfDay)
/// ```
///
/// To use a modifier that has no dedicated static member, create it
/// from its SQL text with ``init(rawValue:)``:
///
/// ```swift
/// // DATETIME(date, '+0001-02-03 04:05:06')
/// dateTime(
///     Column("date"),
///     SQLDateModifier(rawValue: "+0001-02-03 04:05:06"))
/// ```
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
public struct SQLDateModifier: RawRepresentable, SQLSpecificExpressible, Sendable {
    /// The SQL text of the modifier, such as `"1 days"`.
    public let rawValue: String
    
    /// Creates a date modifier from its SQL text.
    ///
    /// For example:
    ///
    /// ```swift
    /// let modifier = SQLDateModifier(rawValue: "+0001-02-03")
    /// ```
    public init(rawValue: String) {
        self.rawValue = rawValue
    }
    
    public var sqlExpression: SQLExpression {
        rawValue.sqlExpression
    }
    
    /// Adds `value` seconds to the date.
    public static func second(_ value: Double) -> Self {
        Self(rawValue: "\(value) seconds")
    }
    
    /// Adds `value` minutes to the date.
    public static func minute(_ value: Int) -> Self {
        Self(rawValue: "\(value) minutes")
    }
    
    /// Adds `value` hours to the date.
    public static func hour(_ value: Int) -> Self {
        Self(rawValue: "\(value) hours")
    }
    
    /// Adds `value` days to the date.
    public static func day(_ value: Int) -> Self {
        Self(rawValue: "\(value) days")
    }
    
    /// Adds `value` months to the date.
    public static func month(_ value: Int) -> Self {
        Self(rawValue: "\(value) months")
    }
    
    /// Adds `value` years to the date.
    public static func year(_ value: Int) -> Self {
        Self(rawValue: "\(value) years")
    }
    
    /// Shifts the date backward to the beginning of the current day.
    public static let startOfDay = Self(rawValue: "start of day")
    
    /// Shifts the date backward to the beginning of the current month.
    public static let startOfMonth = Self(rawValue: "start of month")
    
    /// Shifts the date backward to the beginning of the current year.
    public static let startOfYear = Self(rawValue: "start of year")
    
    /// Shifts the date forward to the next date whose weekday number is
    /// `value`, with Sunday as 0. The date is unchanged if it already
    /// has this weekday.
    ///
    /// A negative `value` shifts the date backward instead, to the
    /// previous date whose weekday number is `-value`. Negative values
    /// require SQLite 3.54+.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static func weekday(_ value: Int) -> Self {
        Self(rawValue: "weekday \(value)")
    }
    
    /// Interprets a numeric date as a Unix timestamp.
    ///
    /// This modifier must be the first one.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let unixEpoch = Self(rawValue: "unixepoch")
    
    /// See <https://www.sqlite.org/lang_datefunc.html>
    public static let localTime = Self(rawValue: "localtime")
    
    /// See <https://www.sqlite.org/lang_datefunc.html>
    public static let utc = Self(rawValue: "utc")
}

#if GRDBCUSTOMSQLITE || SQLITE_HAS_CODEC
extension SQLDateModifier {
    /// Interprets a numeric date as a Julian day number or a Unix
    /// timestamp, depending on its magnitude.
    ///
    /// This modifier must be the first one.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let auto = Self(rawValue: "auto")
    
    /// Interprets a numeric date as a Julian day number.
    ///
    /// This modifier must be the first one.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let julianDay = Self(rawValue: "julianday")
    
    /// Increases the resolution of the result from seconds
    /// to milliseconds.
    ///
    /// This modifier affects ``dateTime(_:_:)`` and ``unixEpoch(_:_:)``.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let subsecond = Self(rawValue: "subsecond")
    
    /// Resolves a nonexistent date produced by the preceding
    /// ``month(_:)`` or ``year(_:)`` modifier by rolling over into the
    /// next month: 2023-12-31 plus 2 months gives 2024-03-02.
    ///
    /// Month and year shifts behave this way by default. This modifier
    /// must immediately follow the shift it applies to.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let ceiling = Self(rawValue: "ceiling")
    
    /// Resolves a nonexistent date produced by the preceding
    /// ``month(_:)`` or ``year(_:)`` modifier by picking the last day of
    /// the target month: 2023-12-31 plus 2 months gives 2024-02-29.
    ///
    /// This modifier must immediately follow the shift it applies to.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let floor = Self(rawValue: "floor")
    
    /// Shifts the date forward to the last millisecond of the
    /// current day.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let endOfDay = Self(rawValue: "end of day")
    
    /// Shifts the date forward to the last millisecond of the
    /// current month.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let endOfMonth = Self(rawValue: "end of month")
    
    /// Shifts the date forward to the last millisecond of the
    /// current year.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    public static let endOfYear = Self(rawValue: "end of year")
}
#else
extension SQLDateModifier {
    /// Interprets a numeric date as a Julian day number or a Unix
    /// timestamp, depending on its magnitude.
    ///
    /// This modifier must be the first one.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    @available(iOS 16, macOS 13.2, tvOS 17, *) // SQLite 3.38+
    public static let auto = Self(rawValue: "auto")
    
    /// Interprets a numeric date as a Julian day number.
    ///
    /// This modifier must be the first one.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    @available(iOS 16, macOS 13.2, tvOS 17, *) // SQLite 3.38+
    public static let julianDay = Self(rawValue: "julianday")
    
    /// Increases the resolution of the result from seconds
    /// to milliseconds.
    ///
    /// This modifier affects ``dateTime(_:_:)`` and ``unixEpoch(_:_:)``.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    @available(anyAppleOS 26, *) // SQLite 3.42+
    public static let subsecond = Self(rawValue: "subsecond")
    
    /// Resolves a nonexistent date produced by the preceding
    /// ``month(_:)`` or ``year(_:)`` modifier by rolling over into the
    /// next month: 2023-12-31 plus 2 months gives 2024-03-02.
    ///
    /// Month and year shifts behave this way by default. This modifier
    /// must immediately follow the shift it applies to.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    @available(anyAppleOS 26, *) // SQLite 3.46+
    public static let ceiling = Self(rawValue: "ceiling")
    
    /// Resolves a nonexistent date produced by the preceding
    /// ``month(_:)`` or ``year(_:)`` modifier by picking the last day of
    /// the target month: 2023-12-31 plus 2 months gives 2024-02-29.
    ///
    /// This modifier must immediately follow the shift it applies to.
    ///
    /// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
    @available(anyAppleOS 26, *) // SQLite 3.46+
    public static let floor = Self(rawValue: "floor")
}
#endif

/// The `JULIANDAY` SQL function.
///
/// For example:
///
/// ```swift
/// // JULIANDAY(date)
/// julianDay(Column("date"))
///
/// // JULIANDAY(date, '1 days')
/// julianDay(Column("date"), .day(1))
/// ```
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
public func julianDay(_ value: some SQLSpecificExpressible, _ modifiers: SQLDateModifier...) -> SQLExpression {
    .function("JULIANDAY", [value.sqlExpression] + modifiers.map(\.sqlExpression))
}

// MARK: DATETIME(...)

/// The `DATETIME` SQL function.
///
/// For example:
///
/// ```swift
/// // DATETIME(date)
/// dateTime(Column("date"))
///
/// // DATETIME(date, '1 days')
/// dateTime(Column("date"), .day(1))
/// ```
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
public func dateTime(_ value: some SQLSpecificExpressible, _ modifiers: SQLDateModifier...) -> SQLExpression {
    .function("DATETIME", [value.sqlExpression] + modifiers.map(\.sqlExpression))
}

// MARK: UNIXEPOCH(...)

#if GRDBCUSTOMSQLITE || SQLITE_HAS_CODEC
/// The `UNIXEPOCH` SQL function.
///
/// For example:
///
/// ```swift
/// // UNIXEPOCH(date)
/// unixEpoch(Column("date"))
///
/// // UNIXEPOCH(date, '1 days')
/// unixEpoch(Column("date"), .day(1))
/// ```
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
public func unixEpoch(_ value: some SQLSpecificExpressible, _ modifiers: SQLDateModifier...) -> SQLExpression {
    .function("UNIXEPOCH", [value.sqlExpression] + modifiers.map(\.sqlExpression))
}

/// The `TIMEDIFF` SQL function.
///
/// For example:
///
/// ```swift
/// // TIMEDIFF(endDate, startDate)
/// timeDiff(Column("endDate"), Column("startDate"))
/// ```
///
/// The result is a string such as `"+0000-11-06 00:00:00.000"`, which
/// describes the time to add to `rhs` in order to obtain `lhs`.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
public func timeDiff(_ lhs: some SQLSpecificExpressible, _ rhs: some SQLSpecificExpressible) -> SQLExpression {
    .function("TIMEDIFF", [lhs.sqlExpression, rhs.sqlExpression])
}
#else
/// The `UNIXEPOCH` SQL function.
///
/// For example:
///
/// ```swift
/// // UNIXEPOCH(date)
/// unixEpoch(Column("date"))
///
/// // UNIXEPOCH(date, '1 days')
/// unixEpoch(Column("date"), .day(1))
/// ```
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
@available(iOS 16, macOS 13.2, tvOS 17, *) // SQLite 3.38+
public func unixEpoch(_ value: some SQLSpecificExpressible, _ modifiers: SQLDateModifier...) -> SQLExpression {
    .function("UNIXEPOCH", [value.sqlExpression] + modifiers.map(\.sqlExpression))
}

/// The `TIMEDIFF` SQL function.
///
/// For example:
///
/// ```swift
/// // TIMEDIFF(endDate, startDate)
/// timeDiff(Column("endDate"), Column("startDate"))
/// ```
///
/// The result is a string such as `"+0000-11-06 00:00:00.000"`, which
/// describes the time to add to `rhs` in order to obtain `lhs`.
///
/// Related SQLite documentation: <https://www.sqlite.org/lang_datefunc.html>
@available(anyAppleOS 26, *) // SQLite 3.43+
public func timeDiff(_ lhs: some SQLSpecificExpressible, _ rhs: some SQLSpecificExpressible) -> SQLExpression {
    .function("TIMEDIFF", [lhs.sqlExpression, rhs.sqlExpression])
}
#endif
