const std = @import("std");
const ids = @import("ids.zig");
const hlc_mod = @import("hlc.zig");
const trace_mod = @import("trace.zig");
const buffer_mod = @import("buffer.zig");
const stream_mod = @import("stream.zig");

pub const NodeId = ids.NodeId;
pub const TenantId = ids.TenantId;
pub const WorkloadId = ids.WorkloadId;
pub const Epoch = ids.Epoch;
pub const ItemId = ids.ItemId;
pub const Digest256 = ids.Digest256;
pub const HlcTimestamp = hlc_mod.HlcTimestamp;
pub const TraceContext = trace_mod.TraceContext;
pub const BufferHandle = buffer_mod.BufferHandle;
pub const StreamHandle = stream_mod.StreamHandle;

pub const PayloadKind = enum(u8) {
    inline_bytes = 0,
    buffer_handle = 1,
    stream_ref = 2,
    artifact_ref = 3,
};

pub const InlineBytes = extern struct {
    ptr: ?[*]const u8 = null,
    len: u64 = 0,

    pub fn fromSlice(slice: []const u8) InlineBytes {
        return .{
            .ptr = if (slice.len == 0) null else slice.ptr,
            .len = slice.len,
        };
    }

    pub fn asSlice(self: InlineBytes) []const u8 {
        if (self.len == 0 or self.ptr == null) return &.{};
        return self.ptr.?[0..@intCast(self.len)];
    }
};

pub const ArtifactRef = extern struct {
    digest: Digest256 = .{},
    size_bytes: u64 = 0,
    media_type_hash: u64 = 0,
};

pub const PayloadUnion = extern union {
    inline_bytes: InlineBytes,
    buffer_handle: BufferHandle,
    stream_ref: StreamHandle,
    artifact_ref: ArtifactRef,
};

pub const PayloadRef = extern struct {
    kind: PayloadKind = .inline_bytes,
    _pad: [7]u8 = @splat(0),
    data: PayloadUnion = .{ .inline_bytes = .{} },
};

/// Versioned C-ABI data-plane item envelope.
pub const Item = extern struct {
    abi_size: u32 = @sizeOf(Item),
    epoch: Epoch = 0,
    id: ItemId = .{},
    origin: NodeId = 0,
    hop_ttl: u16 = 0,
    _pad: u16 = 0,
    _pad2: u32 = 0,
    hlc: HlcTimestamp = .{},
    event_time_ns: u64 = 0,
    tenant_id: TenantId = 0,
    workload_id: WorkloadId = 0,
    trace: TraceContext = .{},
    payload: PayloadRef = .{},
};

/// In-band FIFO checkpoint barrier for ABS & Chandy-Lamport.
pub const CheckpointBarrier = extern struct {
    checkpoint_id: u64 = 0,
    epoch: Epoch = 0,
    flags: u32 = 0,
    hlc: HlcTimestamp = .{},
};

comptime {
    std.debug.assert(@sizeOf(InlineBytes) == 16);
    std.debug.assert(@sizeOf(ArtifactRef) == 48);
    std.debug.assert(@offsetOf(Item, "id") == 8);
    std.debug.assert(@offsetOf(Item, "hlc") == 48);
    std.debug.assert(@offsetOf(Item, "trace") == 96);
    std.debug.assert(@offsetOf(Item, "payload") == 128);
    std.debug.assert(@sizeOf(CheckpointBarrier) == 40);
}

test "Item and InlineBytes defaults" {
    const item = Item{
        .payload = .{
            .kind = .inline_bytes,
            .data = .{ .inline_bytes = InlineBytes.fromSlice("hello") },
        },
    };
    try std.testing.expectEqual(@as(u32, @sizeOf(Item)), item.abi_size);
    try std.testing.expectEqualStrings("hello", item.payload.data.inline_bytes.asSlice());
}
