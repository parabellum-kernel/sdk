const std = @import("std");

/// C-ABI error codes returned across `extern struct` VTables (0 == ok).
pub const ErrorCode = enum(i32) {
    ok = 0,
    transient = 1,
    rate_limited = 2,
    permanent = 3,
    poison = 4,
    resource_exhausted = 5,
    cancelled = 6,
    would_block = 7,
    not_supported = 8,
    invalid_argument = 9,
    abi_mismatch = 10,
    fenced = 11,
    revoked = 12,
    timeout = 13,
    backpressure = 14,
    not_found = 15,
    already_exists = 16,
    internal = 17,
};

/// Coarse error taxonomy used by retry, DLQ (`on_poison`), and governor policies.
pub const ErrorClass = enum(u8) {
    transient = 0,
    rate_limited = 1,
    permanent = 2,
    poison = 3,
    resource_exhausted = 4,
    cancelled = 5,
};

/// Classifies an `ErrorCode` into its canonical `ErrorClass`.
pub fn classify(code: ErrorCode) ErrorClass {
    return switch (code) {
        .transient, .timeout, .would_block, .backpressure => .transient,
        .rate_limited => .rate_limited,
        .poison => .poison,
        .resource_exhausted => .resource_exhausted,
        .cancelled => .cancelled,
        .ok,
        .permanent,
        .not_supported,
        .invalid_argument,
        .abi_mismatch,
        .fenced,
        .revoked,
        .not_found,
        .already_exists,
        .internal,
        => .permanent,
    };
}

comptime {
    std.debug.assert(@sizeOf(ErrorCode) == 4);
    std.debug.assert(@sizeOf(ErrorClass) == 1);
}

test "ErrorCode classify mapping" {
    try std.testing.expectEqual(ErrorClass.transient, classify(.transient));
    try std.testing.expectEqual(ErrorClass.transient, classify(.timeout));
    try std.testing.expectEqual(ErrorClass.transient, classify(.would_block));
    try std.testing.expectEqual(ErrorClass.transient, classify(.backpressure));
    try std.testing.expectEqual(ErrorClass.rate_limited, classify(.rate_limited));
    try std.testing.expectEqual(ErrorClass.poison, classify(.poison));
    try std.testing.expectEqual(ErrorClass.resource_exhausted, classify(.resource_exhausted));
    try std.testing.expectEqual(ErrorClass.cancelled, classify(.cancelled));
    try std.testing.expectEqual(ErrorClass.permanent, classify(.permanent));
    try std.testing.expectEqual(ErrorClass.permanent, classify(.fenced));
    try std.testing.expectEqual(ErrorClass.permanent, classify(.revoked));
    try std.testing.expectEqual(ErrorClass.permanent, classify(.abi_mismatch));
}
