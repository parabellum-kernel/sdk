const std = @import("std");
const ids = @import("ids.zig");
const hlc = @import("hlc.zig");
const trace = @import("trace.zig");
const profiler = @import("profiler.zig");
const buffer = @import("buffer.zig");
const stream = @import("stream.zig");
const item = @import("item.zig");

// Frozen v1.0.0 Data-Plane ABI Golden Layout Assertions (Phase 13 §3.4).
comptime {
    // 1. Id128 & ItemId
    std.debug.assert(@sizeOf(ids.Id128) == 16);
    std.debug.assert(@alignOf(ids.Id128) == 8);
    std.debug.assert(@sizeOf(ids.ItemId) == 24);
    std.debug.assert(@alignOf(ids.ItemId) == 8);
    std.debug.assert(@offsetOf(ids.ItemId, "seq") == 16);

    // 2. HlcTimestamp
    std.debug.assert(@sizeOf(hlc.HlcTimestamp) == 24);
    std.debug.assert(@alignOf(hlc.HlcTimestamp) == 8);
    std.debug.assert(@offsetOf(hlc.HlcTimestamp, "logical") == 8);
    std.debug.assert(@offsetOf(hlc.HlcTimestamp, "node_id") == 16);

    // 3. TraceContext
    std.debug.assert(@sizeOf(trace.TraceContext) == 32);
    std.debug.assert(@alignOf(trace.TraceContext) == 8);
    std.debug.assert(@offsetOf(trace.TraceContext, "span_id") == 16);
    std.debug.assert(@offsetOf(trace.TraceContext, "trace_flags") == 24);

    // 4. ProfilerContext
    std.debug.assert(@sizeOf(profiler.ProfilerContext) == 64);
    std.debug.assert(@alignOf(profiler.ProfilerContext) == 8);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "generation") == 4);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "node_id") == 8);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "tenant_id") == 16);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "domain_id") == 24);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "operator_id") == 28);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "job_id_lo") == 32);
    std.debug.assert(@offsetOf(profiler.ProfilerContext, "job_id_hi") == 40);

    // 5. BufferHandle
    std.debug.assert(@sizeOf(buffer.BufferHandle) == 80);
    std.debug.assert(@alignOf(buffer.BufferHandle) == 8);
    std.debug.assert(@offsetOf(buffer.BufferHandle, "ptr_or_fd") == 16);
    std.debug.assert(@offsetOf(buffer.BufferHandle, "done_sync") == 48);
    std.debug.assert(@offsetOf(buffer.BufferHandle, "domain_ext_ptr") == 72);

    // 6. StreamHandle
    std.debug.assert(@sizeOf(stream.StreamHandle) == 48);
    std.debug.assert(@alignOf(stream.StreamHandle) == 8);
    std.debug.assert(@offsetOf(stream.StreamHandle, "flags") == 32);
    std.debug.assert(@offsetOf(stream.StreamHandle, "transport_desc") == 40);

    // 7. PayloadRef & Item
    std.debug.assert(@sizeOf(item.PayloadRef) == 88);
    std.debug.assert(@alignOf(item.PayloadRef) == 8);
    std.debug.assert(@sizeOf(item.Item) == 216);
    std.debug.assert(@alignOf(item.Item) == 8);
    std.debug.assert(@offsetOf(item.Item, "id") == 8);
    std.debug.assert(@offsetOf(item.Item, "hlc") == 48);
    std.debug.assert(@offsetOf(item.Item, "trace") == 96);
    std.debug.assert(@offsetOf(item.Item, "payload") == 128);
}

test "v1.0.0 Data-Plane ABI binary round-trip compatibility" {
    const orig = item.Item{
        .epoch = 7,
        .id = .{ .producer = 1, .epoch = 7, .seq = 42 },
        .origin = 1,
        .hop_ttl = 3,
        .hlc = .{ .physical_ns = 123_456, .logical = 2, .node_id = 1 },
        .event_time_ns = 999,
        .tenant_id = 10,
        .workload_id = 20,
        .trace = .{ .trace_id = .{ .lo = 11, .hi = 22 }, .span_id = 33, .trace_flags = 1 },
        .payload = .{
            .kind = .stream_ref,
            .data = .{
                .stream_ref = .{
                    .generation = 5,
                    .stream_id_lo = 100,
                    .stream_id_hi = 200,
                    .origin_node = 1,
                    .flags = stream.StreamHandle.packFlags(.read_only, .async_poll, .linear_eof, .sha256_linear, .shm_ring),
                    .transport_desc = 9,
                },
            },
        },
    };

    var wire: [@sizeOf(item.Item)]u8 = undefined;
    @memcpy(&wire, std.mem.asBytes(&orig));

    var decoded: item.Item = undefined;
    @memcpy(std.mem.asBytes(&decoded), &wire);

    try std.testing.expectEqual(@as(u32, 216), decoded.abi_size);
    try std.testing.expectEqual(@as(u32, 7), decoded.epoch);
    try std.testing.expectEqual(@as(u64, 42), decoded.id.seq);
    try std.testing.expectEqual(item.PayloadKind.stream_ref, decoded.payload.kind);
    try std.testing.expectEqual(@as(u32, 5), decoded.payload.data.stream_ref.generation);
}
