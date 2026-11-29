const std = @import("std");

pub const NodeId = u64;
pub const TenantId = u64;
pub const WorkloadId = u64;
pub const DomainId = u32;
pub const OperatorId = u32;
pub const ChannelId = u32;
pub const PortId = u16;
pub const Epoch = u32;
pub const FencingToken = u64;

/// C-ABI safe 128-bit identifier split into `lo` and `hi` 64-bit words.
pub const Id128 = extern struct {
    lo: u64 = 0,
    hi: u64 = 0,

    pub fn eql(a: Id128, b: Id128) bool {
        return a.lo == b.lo and a.hi == b.hi;
    }

    pub fn isZero(self: Id128) bool {
        return self.lo == 0 and self.hi == 0;
    }
};

pub const JobId = Id128;
pub const StreamId = Id128;

/// Unique per-item identity scoped by producer node, epoch, and monotonic sequence.
pub const ItemId = extern struct {
    producer: NodeId = 0,
    epoch: Epoch = 0,
    _pad: u32 = 0,
    seq: u64 = 0,

    pub fn eql(a: ItemId, b: ItemId) bool {
        return a.producer == b.producer and a.epoch == b.epoch and a.seq == b.seq;
    }
};

/// 256-bit cryptographic digest (e.g. BLAKE3 or SHA-256).
pub const Digest256 = extern struct {
    bytes: [32]u8 = @splat(0),

    pub fn eql(a: Digest256, b: Digest256) bool {
        return std.mem.eql(u8, &a.bytes, &b.bytes);
    }
};

/// Copies `src` into a zero-padded fixed UTF-8 buffer, truncating if longer than `N`.
pub fn fixedString(comptime N: usize, src: []const u8) [N]u8 {
    var buf: [N]u8 = @splat(0);
    const copy_len = @min(src.len, N);
    @memcpy(buf[0..copy_len], src[0..copy_len]);
    return buf;
}

/// Returns the slice up to the first NUL byte (or full buffer length if none).
pub fn fixedStringSlice(buf: []const u8) []const u8 {
    const end = std.mem.indexOfScalar(u8, buf, 0) orelse buf.len;
    return buf[0..end];
}

/// Compares two fixed-size NUL-padded strings by their logical content.
pub fn fixedStringEql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, fixedStringSlice(a), fixedStringSlice(b));
}

comptime {
    std.debug.assert(@sizeOf(Id128) == 16);
    std.debug.assert(@alignOf(Id128) == 8);
    std.debug.assert(@sizeOf(ItemId) == 24);
    std.debug.assert(@offsetOf(ItemId, "seq") == 16);
    std.debug.assert(@sizeOf(Digest256) == 32);
}

test "fixedString helpers" {
    const f = fixedString(8, "hello");
    try std.testing.expectEqualStrings("hello", fixedStringSlice(&f));
    try std.testing.expectEqual(@as(u8, 0), f[5]);

    const trunc = fixedString(4, "hello_world");
    try std.testing.expectEqualStrings("hell", fixedStringSlice(&trunc));
    try std.testing.expect(fixedStringEql(&fixedString(16, "abc"), &fixedString(8, "abc")));
}
