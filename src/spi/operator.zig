/// UNSTABLE (M0 — Rule of Three)
const std = @import("std");
const errors = @import("../abi/errors.zig");
const ids = @import("../abi/ids.zig");
const trace_mod = @import("../abi/trace.zig");
const buffer_mod = @import("../abi/buffer.zig");
const stream_mod = @import("../abi/stream.zig");
const item_mod = @import("../abi/item.zig");

pub const ErrorCode = errors.ErrorCode;
pub const NodeId = ids.NodeId;
pub const DomainId = ids.DomainId;
pub const OperatorId = ids.OperatorId;
pub const PortId = ids.PortId;
pub const TraceContext = trace_mod.TraceContext;
pub const BufferHandle = buffer_mod.BufferHandle;
pub const StreamEvents = stream_mod.StreamEvents;
pub const Item = item_mod.Item;
pub const PayloadRef = item_mod.PayloadRef;
pub const ArtifactRef = item_mod.ArtifactRef;
pub const CheckpointBarrier = item_mod.CheckpointBarrier;

pub const StateMode = enum(u8) {
    stateless = 0,
    opaque_blob = 1,
    managed_keyed = 2,
};

pub const SnapshotHandle = u64;

pub const SnapshotRef = extern struct {
    artifact: ArtifactRef = .{},
    checkpoint_id: u64 = 0,
};

pub const KeySlice = extern struct {
    ptr: ?[*]const u8 = null,
    len: u32 = 0,
    _pad: u32 = 0,
};

pub const ValSlice = extern struct {
    ptr: ?[*]const u8 = null,
    len: u32 = 0,
    found: u8 = 0,
    _pad: [3]u8 = .{ 0, 0, 0 },
};

pub const KvEntry = extern struct {
    key: KeySlice = .{},
    val: ValSlice = .{},
};

pub const ArtifactWriter = extern struct {
    ptr: *anyopaque,
    write_fn: *const fn (ptr: *anyopaque, data: [*]const u8, len: u32) callconv(.c) ErrorCode,
    finish_fn: *const fn (ptr: *anyopaque, out_ref: *ArtifactRef) callconv(.c) ErrorCode,
};

/// Symmetric streaming reader passed to `OperatorVTable.restore` so credential-free
/// isolated runners (e.g. L1 `pb-runner`) can stream snapshots of arbitrary size.
/// Returning `ErrorCode.ok` with `out_read.* == 0` signals EOF.
pub const ArtifactReader = extern struct {
    ptr: *anyopaque,
    read_fn: *const fn (ptr: *anyopaque, out_buf: [*]u8, max_len: u32, out_read: *u32) callconv(.c) ErrorCode,

    pub fn read(self: *ArtifactReader, out_buf: []u8) struct { code: ErrorCode, n: usize } {
        var n: u32 = 0;
        const rc = self.read_fn(self.ptr, out_buf.ptr, @intCast(@min(out_buf.len, std.math.maxInt(u32))), &n);
        return .{ .code = rc, .n = n };
    }
};

/// Transactional, activation-scoped KV state interface exposed inside `ActivationCtx`
/// when `state_mode == .managed_keyed`.
pub const KeyedStateVTable = extern struct {
    abi_size: u32 = @sizeOf(KeyedStateVTable),
    _pad: u32 = 0,
    get_batch: *const fn (ctx: *anyopaque, keys: [*]const KeySlice, out_vals: [*]ValSlice, count: u32) callconv(.c) ErrorCode,
    scan_range: ?*const fn (ctx: *anyopaque, start_key: KeySlice, end_key: KeySlice, limit: u32, out_entries: [*]KvEntry, out_count: *u32) callconv(.c) ErrorCode,
    write_batch_put: *const fn (ctx: *anyopaque, key: KeySlice, val: ValSlice) callconv(.c) ErrorCode,
    write_batch_del: *const fn (ctx: *anyopaque, key: KeySlice) callconv(.c) ErrorCode,
    commit_batch: *const fn (ctx: *anyopaque) callconv(.c) ErrorCode,
    abort_batch: *const fn (ctx: *anyopaque) callconv(.c) void,
};

pub const OperatorHostCtx = extern struct {
    abi_size: u32 = @sizeOf(OperatorHostCtx),
    operator_id: OperatorId = 0,
    domain_id: DomainId = 0,
    _pad: u32 = 0,
    node_id: NodeId = 0,
    host_ptr: ?*anyopaque = null,
    log_fn: ?*const fn (host_ptr: *anyopaque, level: u8, msg: [*]const u8, len: u32) callconv(.c) void = null,
};

pub const ActivationCtx = extern struct {
    abi_size: u32 = @sizeOf(ActivationCtx),
    _pad: u32 = 0,
    trace: TraceContext = .{},
    host_ptr: ?*anyopaque = null,
    emit_fn: *const fn (host_ptr: *anyopaque, port_id: PortId, item: *const Item) callconv(.c) ErrorCode,
    retain_payload_fn: ?*const fn (host_ptr: *anyopaque, payload: *const PayloadRef) callconv(.c) ErrorCode = null,
    release_payload_fn: ?*const fn (host_ptr: *anyopaque, payload: *const PayloadRef) callconv(.c) void = null,
    keyed_state_ptr: ?*anyopaque = null,
    keyed_state: ?*const KeyedStateVTable = null,

    pub fn emit(self: *const ActivationCtx, port_id: PortId, item: *const Item) ErrorCode {
        const hp = self.host_ptr orelse return .invalid_argument;
        return self.emit_fn(hp, port_id, item);
    }
};

/// Unified C-ABI operator VTable across L0–L3.
pub const OperatorVTable = extern struct {
    abi_size: u32 = @sizeOf(OperatorVTable),
    state_mode: StateMode = .stateless,
    _pad: [3]u8 = .{ 0, 0, 0 },

    init: *const fn (cfg: BufferHandle, host: *const OperatorHostCtx, out_instance: *?*anyopaque) callconv(.c) ErrorCode,
    on_input: *const fn (inst: *anyopaque, ctx: *const ActivationCtx, port_id: PortId, items: [*]const Item, count: u32, item_stride: u32) callconv(.c) ErrorCode,
    on_timer: ?*const fn (inst: *anyopaque, ctx: *const ActivationCtx, timer_id: u64, now_ns: u64) callconv(.c) ErrorCode,
    on_stream_event: ?*const fn (inst: *anyopaque, ctx: *const ActivationCtx, stream_id_lo: u64, stream_id_hi: u64, events: u32) callconv(.c) ErrorCode,
    snapshot_begin: ?*const fn (inst: *anyopaque, barrier: *const CheckpointBarrier, out_handle: *SnapshotHandle) callconv(.c) ErrorCode,
    snapshot_write: ?*const fn (handle: SnapshotHandle, writer: *ArtifactWriter) callconv(.c) ErrorCode,
    snapshot_release: ?*const fn (handle: SnapshotHandle) callconv(.c) void,
    on_checkpoint_complete: ?*const fn (inst: *anyopaque, checkpoint_id: u64) callconv(.c) ErrorCode,
    on_checkpoint_abort: ?*const fn (inst: *anyopaque, checkpoint_id: u64) callconv(.c) void,
    restore: ?*const fn (inst: *anyopaque, snapshot: *const SnapshotRef, reader: ?*ArtifactReader) callconv(.c) ErrorCode,
    deinit: *const fn (inst: *anyopaque) callconv(.c) void,
};

comptime {
    if (@sizeOf(usize) == 8) {
        std.debug.assert(@sizeOf(KeySlice) == 16);
        std.debug.assert(@sizeOf(ValSlice) == 16);
        std.debug.assert(@sizeOf(KvEntry) == 32);
    } else if (@sizeOf(usize) == 4) {
        std.debug.assert(@sizeOf(KeySlice) == 12);
        std.debug.assert(@sizeOf(ValSlice) == 12);
        std.debug.assert(@sizeOf(KvEntry) == 24);
    }
    std.debug.assert(@sizeOf(SnapshotRef) == 56);
}
