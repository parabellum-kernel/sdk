const std = @import("std");
const ids = @import("ids.zig");
pub const Id128 = ids.Id128;

/// W3C Trace Context propagated across data-plane `Item`s and `ActivationCtx`.
pub const TraceContext = extern struct {
    trace_id: Id128 = .{},
    span_id: u64 = 0,
    trace_flags: u8 = 0,
    _pad: [7]u8 = @splat(0),

    pub const FLAG_SAMPLED: u8 = 1 << 0;

    pub fn isSampled(self: TraceContext) bool {
        return (self.trace_flags & FLAG_SAMPLED) != 0;
    }
};

comptime {
    std.debug.assert(@sizeOf(TraceContext) == 32);
    std.debug.assert(@offsetOf(TraceContext, "span_id") == 16);
    std.debug.assert(@offsetOf(TraceContext, "trace_flags") == 24);
}

test "TraceContext flags" {
    var ctx = TraceContext{};
    try std.testing.expect(!ctx.isSampled());
    ctx.trace_flags |= TraceContext.FLAG_SAMPLED;
    try std.testing.expect(ctx.isSampled());
}
