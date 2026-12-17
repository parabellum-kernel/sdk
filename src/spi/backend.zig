/// UNSTABLE (M0 — Rule of Three)
const std = @import("std");
const errors = @import("../abi/errors.zig");
const ids = @import("../abi/ids.zig");
const trace_mod = @import("../abi/trace.zig");
const item_mod = @import("../abi/item.zig");
const desc_mod = @import("../abi/descriptors.zig");
const op_mod = @import("operator.zig");

pub const ErrorCode = errors.ErrorCode;
pub const OperatorId = ids.OperatorId;
pub const PortId = ids.PortId;
pub const TraceContext = trace_mod.TraceContext;
pub const Item = item_mod.Item;
pub const BackendDescriptor = desc_mod.BackendDescriptor;
pub const OperatorVTable = op_mod.OperatorVTable;
pub const ActivationCtx = op_mod.ActivationCtx;

pub const Ticket = u64;
pub const IslandHandle = u64;

pub const SubgraphSpecOpaque = opaque {};

pub const Activation = struct {
    operator_id: OperatorId,
    port_id: PortId,
    instance: ?*anyopaque = null,
    vtable: ?*const OperatorVTable = null,
    activation_ctx: *const ActivationCtx,
    items: [*]const Item,
    count: u32,
    item_stride: u32 = @sizeOf(Item),
    trace: TraceContext = .{},
};

pub const BatchActivation = struct {
    island: IslandHandle,
    activation_ctx: *const ActivationCtx,
    items: [*]const Item,
    count: u32,
    item_stride: u32 = @sizeOf(Item),
    trace: TraceContext = .{},
};

pub const BatchOutcome = extern struct {
    abi_size: u32 = @sizeOf(BatchOutcome),
    status: ErrorCode = .ok,
    failed_node_id: OperatorId = 0,
    completed_count: u32 = 0,
    outputs: ?[*]const Item = null,
    output_count: u32 = 0,
    output_stride: u32 = @sizeOf(Item),
};

pub const CompletionSink = struct {
    ptr: *anyopaque,
    on_complete_fn: *const fn (ptr: *anyopaque, ticket: Ticket, outcome: *const BatchOutcome) void,

    pub fn complete(self: CompletionSink, ticket: Ticket, outcome: *const BatchOutcome) void {
        self.on_complete_fn(self.ptr, ticket, outcome);
    }
};

pub const ExecutionBackend = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        describe: *const fn (ptr: *anyopaque) BackendDescriptor,
        submit: *const fn (ptr: *anyopaque, act: *const Activation, sink: *CompletionSink, out_ticket: *Ticket) ErrorCode,
        compile_island: ?*const fn (ptr: *anyopaque, island: *const SubgraphSpecOpaque, out_handle: *IslandHandle) ErrorCode,
        submit_batch: ?*const fn (ptr: *anyopaque, batch: *const BatchActivation, sink: *CompletionSink, out_ticket: *Ticket) ErrorCode,
        cancel: *const fn (ptr: *anyopaque, ticket: Ticket) void,
        pump: ?*const fn (ptr: *anyopaque, budget_ns: u64) void,
        deinit: *const fn (ptr: *anyopaque) void,
    };

    pub fn describe(self: ExecutionBackend) BackendDescriptor {
        return self.vtable.describe(self.ptr);
    }

    pub fn submit(self: ExecutionBackend, act: *const Activation, sink: *CompletionSink, out_ticket: *Ticket) ErrorCode {
        return self.vtable.submit(self.ptr, act, sink, out_ticket);
    }

    pub fn cancel(self: ExecutionBackend, ticket: Ticket) void {
        self.vtable.cancel(self.ptr, ticket);
    }

    pub fn pump(self: ExecutionBackend, budget_ns: u64) void {
        if (self.vtable.pump) |p| p(self.ptr, budget_ns);
    }
};
