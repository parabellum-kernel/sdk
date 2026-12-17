const std = @import("std");
const errors = @import("abi/errors.zig");
const ids = @import("abi/ids.zig");
const item_mod = @import("abi/item.zig");
const buffer_mod = @import("abi/buffer.zig");
const desc = @import("abi/descriptors.zig");
const op_mod = @import("spi/operator.zig");

pub const ErrorCode = errors.ErrorCode;
pub const OperatorId = ids.OperatorId;
pub const PortId = ids.PortId;
pub const Item = item_mod.Item;
pub const BufferHandle = buffer_mod.BufferHandle;
pub const IsolationLevel = desc.IsolationLevel;
pub const PluginTrust = desc.PluginTrust;
pub const NetworkMode = desc.NetworkMode;
pub const DeterminismClass = desc.DeterminismClass;
pub const BackendLocality = desc.BackendLocality;
pub const StateMode = op_mod.StateMode;
pub const OperatorVTable = op_mod.OperatorVTable;
pub const OperatorHostCtx = op_mod.OperatorHostCtx;
pub const ActivationCtx = op_mod.ActivationCtx;

/// Default C-ABI symbol exported by L1 dynamic task plugins (`.so`/`.dylib`)
/// and resolved by `pb-runner` via `dlsym` prior to child confinement.
pub const ENTRYPOINT_SYMBOL: [:0]const u8 = "pb_task_vtable";

/// Signature of the C-ABI entrypoint symbol returning a task's static `OperatorVTable`.
pub const TaskVTableFn = *const fn () callconv(.c) *const OperatorVTable;

/// Execution artifacts available for a task across isolation tiers (L0–L3).
/// A single `TaskSpec` may provide one or more artifacts so the host/engine can swap
/// backends (e.g. L0 in-process in dev, L2 WASM/OCI or L3 K8s in prod) without changing task code.
pub const TaskArtifacts = struct {
    /// L0 in-process (or L1 native runner) C-ABI operator VTable.
    vtable: ?*const OperatorVTable = null,
    /// Optional pre-initialized operator instance for L0/stateless execution.
    instance: ?*anyopaque = null,
    /// L1 OS process executable/command for isolated runner execution.
    os_command: ?[]const u8 = null,
    /// L2 compiled WebAssembly module bytes.
    wasm_module: ?[]const u8 = null,
    /// L2 OCI container image (Podman/Docker) or L3 Kubernetes container image.
    oci_image: ?[]const u8 = null,
};

/// Declarative task specification decoupled from where/how it runs.
pub const TaskSpec = struct {
    id: OperatorId,
    name: []const u8,
    trust: PluginTrust = .first_party,
    state_mode: StateMode = .stateless,
    isolation_min: IsolationLevel = .L0,
    network_mode: NetworkMode = .isolated,
    determinism: DeterminismClass = .nondeterministic,
    artifacts: TaskArtifacts = .{},

    /// Returns the fail-closed effective minimum isolation level (Annex D, A12):
    /// `max(task.isolation_min, task.trust.minIsolation(), policy_min)`.
    pub fn effectiveIsolationMin(self: TaskSpec, policy_min: IsolationLevel) IsolationLevel {
        var req = self.isolation_min;
        const trust_min = self.trust.minIsolation();
        if (@intFromEnum(trust_min) > @intFromEnum(req)) req = trust_min;
        if (@intFromEnum(policy_min) > @intFromEnum(req)) req = policy_min;
        return req;
    }
};

/// Caller/pipeline execution policy controlling backend selection for a task.
pub const ExecutionPolicy = struct {
    isolation_min: IsolationLevel = .L0,
    /// Optional exact backend ID override (e.g. `"parabellum.oci"`). Still validated against A12/artifacts.
    preferred_backend_id: ?[]const u8 = null,
    /// Optional locality filter (`node_local` or `remote`).
    required_locality: ?BackendLocality = null,
    /// If true (default), a backend with strictly stronger isolation than required may be chosen.
    allow_higher_isolation: bool = true,
    /// Optional IPC latency ceiling in nanoseconds (`0` = unbounded).
    max_ipc_latency_ns: u64 = 0,
};

var stateless_sentinel: u8 = 0;

/// Returns a non-null sentinel pointer suitable as `instance` for tasks created with `defineStatelessTask`.
pub fn statelessInstance() *anyopaque {
    return @ptrCast(&stateless_sentinel);
}

/// Generates a C-ABI `OperatorVTable` from a pure Zig stateless item handler.
/// Iterates batches safely using `item_stride` for fail-closed `Item` tail evolution.
pub fn defineStatelessTask(
    comptime on_item_fn: *const fn (ctx: *const ActivationCtx, port_id: PortId, item: *const Item) ErrorCode,
) OperatorVTable {
    const Adapter = struct {
        fn initImpl(_: BufferHandle, _: *const OperatorHostCtx, out_instance: *?*anyopaque) callconv(.c) ErrorCode {
            out_instance.* = statelessInstance();
            return .ok;
        }

        fn onInputImpl(
            _: *anyopaque,
            ctx: *const ActivationCtx,
            port_id: PortId,
            items: [*]const Item,
            count: u32,
            item_stride: u32,
        ) callconv(.c) ErrorCode {
            const base: [*]const u8 = @ptrCast(items);
            const stride: usize = if (item_stride == 0) @sizeOf(Item) else item_stride;
            var i: u32 = 0;
            while (i < count) : (i += 1) {
                const it: *const Item = @ptrCast(@alignCast(base + @as(usize, i) * stride));
                const rc = on_item_fn(ctx, port_id, it);
                if (rc != .ok) return rc;
            }
            return .ok;
        }

        fn deinitImpl(_: *anyopaque) callconv(.c) void {}
    };

    return .{
        .state_mode = .stateless,
        .init = Adapter.initImpl,
        .on_input = Adapter.onInputImpl,
        .on_timer = null,
        .on_stream_event = null,
        .snapshot_begin = null,
        .snapshot_write = null,
        .snapshot_release = null,
        .on_checkpoint_complete = null,
        .on_checkpoint_abort = null,
        .restore = null,
        .deinit = Adapter.deinitImpl,
    };
}

/// Generates a C-ABI `OperatorVTable` from a Zig struct `Impl`.
///
/// Expected declarations on `Impl`:
/// - `pub fn init(cfg: BufferHandle, host: *const OperatorHostCtx) anyerror!*Impl`
/// - `pub fn onInput(self: *Impl, ctx: *const ActivationCtx, port_id: PortId, item: *const Item) ErrorCode`
/// - `pub fn deinit(self: *Impl) void`
/// Optional declarations:
/// - `pub const state_mode: StateMode` (defaults to `.opaque_blob`)
/// - `pub fn onTimer(self: *Impl, ctx: *const ActivationCtx, timer_id: u64, now_ns: u64) ErrorCode`
pub fn defineTask(comptime Impl: type) OperatorVTable {
    const mode: StateMode = if (@hasDecl(Impl, "state_mode")) Impl.state_mode else .opaque_blob;

    const Adapter = struct {
        fn initImpl(cfg: BufferHandle, host: *const OperatorHostCtx, out_instance: *?*anyopaque) callconv(.c) ErrorCode {
            const inst = Impl.init(cfg, host) catch |err| return switch (err) {
                error.OutOfMemory => .resource_exhausted,
                else => .invalid_argument,
            };
            out_instance.* = @ptrCast(inst);
            return .ok;
        }

        fn onInputImpl(
            inst_ptr: *anyopaque,
            ctx: *const ActivationCtx,
            port_id: PortId,
            items: [*]const Item,
            count: u32,
            item_stride: u32,
        ) callconv(.c) ErrorCode {
            const self: *Impl = @ptrCast(@alignCast(inst_ptr));
            const base: [*]const u8 = @ptrCast(items);
            const stride: usize = if (item_stride == 0) @sizeOf(Item) else item_stride;
            var i: u32 = 0;
            while (i < count) : (i += 1) {
                const it: *const Item = @ptrCast(@alignCast(base + @as(usize, i) * stride));
                const rc = self.onInput(ctx, port_id, it);
                if (rc != .ok) return rc;
            }
            return .ok;
        }

        fn onTimerImpl(inst_ptr: *anyopaque, ctx: *const ActivationCtx, timer_id: u64, now_ns: u64) callconv(.c) ErrorCode {
            const self: *Impl = @ptrCast(@alignCast(inst_ptr));
            return self.onTimer(ctx, timer_id, now_ns);
        }

        fn deinitImpl(inst_ptr: *anyopaque) callconv(.c) void {
            const self: *Impl = @ptrCast(@alignCast(inst_ptr));
            self.deinit();
        }
    };

    return .{
        .state_mode = mode,
        .init = Adapter.initImpl,
        .on_input = Adapter.onInputImpl,
        .on_timer = if (@hasDecl(Impl, "onTimer")) Adapter.onTimerImpl else null,
        .on_stream_event = null,
        .snapshot_begin = null,
        .snapshot_write = null,
        .snapshot_release = null,
        .on_checkpoint_complete = null,
        .on_checkpoint_abort = null,
        .restore = null,
        .deinit = Adapter.deinitImpl,
    };
}

/// Exports a static C-ABI `OperatorVTable` under `symbol` with signature `TaskVTableFn`.
/// Must be called from a `comptime` block in the plugin's root source file.
pub fn exportVTableAs(comptime symbol: []const u8, comptime vtable: OperatorVTable) void {
    const Entry = struct {
        const table: OperatorVTable = vtable;

        fn get() callconv(.c) *const OperatorVTable {
            return &table;
        }
    };
    @export(&Entry.get, .{ .name = symbol, .linkage = .strong });
}

/// Exports a stateless task handler under the standard `pb_task_vtable` C-ABI symbol.
/// Must be called from a `comptime` block in the plugin's root source file.
pub fn exportStatelessTask(
    comptime on_item_fn: *const fn (ctx: *const ActivationCtx, port_id: PortId, item: *const Item) ErrorCode,
) void {
    exportStatelessTaskAs(ENTRYPOINT_SYMBOL, on_item_fn);
}

/// Exports a stateless task handler under a custom C-ABI symbol (e.g. `plugin_options.task_symbol`
/// for static archives containing multiple task plugins without symbol collisions).
pub fn exportStatelessTaskAs(
    comptime symbol: []const u8,
    comptime on_item_fn: *const fn (ctx: *const ActivationCtx, port_id: PortId, item: *const Item) ErrorCode,
) void {
    exportVTableAs(symbol, defineStatelessTask(on_item_fn));
}

/// Exports a stateful task `Impl` (matching `defineTask`) under the standard `pb_task_vtable` C-ABI symbol.
/// Must be called from a `comptime` block in the plugin's root source file.
pub fn exportTask(comptime Impl: type) void {
    exportTaskAs(ENTRYPOINT_SYMBOL, Impl);
}

/// Exports a stateful task `Impl` under a custom C-ABI symbol (e.g. `plugin_options.task_symbol`
/// for static archives containing multiple task plugins without symbol collisions).
pub fn exportTaskAs(comptime symbol: []const u8, comptime Impl: type) void {
    exportVTableAs(symbol, defineTask(Impl));
}

test "TaskSpec.effectiveIsolationMin enforces A12 maximum across task, trust, and policy" {
    const t_untrusted = TaskSpec{ .id = 1, .name = "plugin", .trust = .untrusted, .isolation_min = .L0 };
    try std.testing.expectEqual(IsolationLevel.L2, t_untrusted.effectiveIsolationMin(.L0));
    try std.testing.expectEqual(IsolationLevel.L3, t_untrusted.effectiveIsolationMin(.L3));

    const t_first = TaskSpec{ .id = 2, .name = "core", .trust = .first_party, .isolation_min = .L1 };
    try std.testing.expectEqual(IsolationLevel.L1, t_first.effectiveIsolationMin(.L0));
    try std.testing.expectEqual(IsolationLevel.L2, t_first.effectiveIsolationMin(.L2));
}

test "defineStatelessTask and defineTask generate working C-ABI OperatorVTables" {
    const Sink = struct {
        emitted: u32 = 0,
        fn emit(ptr: *anyopaque, _: PortId, _: *const Item) callconv(.c) ErrorCode {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.emitted += 1;
            return .ok;
        }
    };
    const Handler = struct {
        fn run(ctx: *const ActivationCtx, port_id: PortId, item: *const Item) ErrorCode {
            return ctx.emit(port_id, item);
        }
    };

    var sink = Sink{};
    const act_ctx = ActivationCtx{ .host_ptr = &sink, .emit_fn = Sink.emit };
    const vt = defineStatelessTask(Handler.run);
    var inst: ?*anyopaque = null;
    try std.testing.expectEqual(ErrorCode.ok, vt.init(.{}, &.{}, &inst));
    defer vt.deinit(inst.?);

    const items = [_]Item{ .{}, .{} };
    try std.testing.expectEqual(ErrorCode.ok, vt.on_input(inst.?, &act_ctx, 0, &items, items.len, @sizeOf(Item)));
    try std.testing.expectEqual(@as(u32, 2), sink.emitted);

    const Counter = struct {
        pub const state_mode: StateMode = .opaque_blob;
        seen: u32 = 0,
        fn init(_: BufferHandle, host: *const OperatorHostCtx) anyerror!*@This() {
            const ptr: *@This() = @ptrCast(@alignCast(host.host_ptr.?));
            return ptr;
        }
        fn onInput(self: *@This(), _: *const ActivationCtx, _: PortId, _: *const Item) ErrorCode {
            self.seen += 1;
            return .ok;
        }
        fn deinit(_: *@This()) void {}
    };
    var counter = Counter{};
    const vt2 = defineTask(Counter);
    var inst2: ?*anyopaque = null;
    try std.testing.expectEqual(ErrorCode.ok, vt2.init(.{}, &.{ .host_ptr = &counter }, &inst2));
    try std.testing.expectEqual(ErrorCode.ok, vt2.on_input(inst2.?, &act_ctx, 0, &items, items.len, @sizeOf(Item)));
    try std.testing.expectEqual(@as(u32, 2), counter.seen);
}

test "exportStatelessTaskAs and exportTaskAs emit callable C-ABI symbols" {
    const Stateless = struct {
        fn run(_: *const ActivationCtx, _: PortId, _: *const Item) ErrorCode {
            return .ok;
        }
    };
    const Stateful = struct {
        var hits: u32 = 0;
        var dummy: u8 = 0;
        fn init(_: BufferHandle, _: *const OperatorHostCtx) anyerror!*@This() {
            return @ptrCast(&dummy);
        }
        fn onInput(_: *@This(), _: *const ActivationCtx, _: PortId, _: *const Item) ErrorCode {
            hits += 1;
            return .ok;
        }
        fn deinit(_: *@This()) void {}
    };

    comptime {
        exportStatelessTaskAs("pb_sdk_test_stateless_vtable", Stateless.run);
        exportTaskAs("pb_sdk_test_stateful_vtable", Stateful);
    }

    const get_stateless = @extern(TaskVTableFn, .{ .name = "pb_sdk_test_stateless_vtable" });
    const get_stateful = @extern(TaskVTableFn, .{ .name = "pb_sdk_test_stateful_vtable" });

    const vt_s = get_stateless();
    try std.testing.expectEqual(@as(u32, @sizeOf(OperatorVTable)), vt_s.abi_size);
    try std.testing.expectEqual(StateMode.stateless, vt_s.state_mode);

    const vt_f = get_stateful();
    try std.testing.expectEqual(@as(u32, @sizeOf(OperatorVTable)), vt_f.abi_size);
    try std.testing.expectEqual(StateMode.opaque_blob, vt_f.state_mode);

    const NoopSink = struct {
        fn emit(_: *anyopaque, _: PortId, _: *const Item) callconv(.c) ErrorCode {
            return .ok;
        }
    };
    const act = ActivationCtx{ .emit_fn = NoopSink.emit };
    var inst: ?*anyopaque = null;
    try std.testing.expectEqual(ErrorCode.ok, vt_f.init(.{}, &.{}, &inst));
    defer vt_f.deinit(inst.?);
    const items = [_]Item{.{}};
    Stateful.hits = 0;
    try std.testing.expectEqual(ErrorCode.ok, vt_f.on_input(inst.?, &act, 0, &items, items.len, @sizeOf(Item)));
    try std.testing.expectEqual(@as(u32, 1), Stateful.hits);
}
