/// UNSTABLE (M0 — Rule of Three)
const std = @import("std");
const errors = @import("../abi/errors.zig");
const item_mod = @import("../abi/item.zig");
const desc_mod = @import("../abi/descriptors.zig");
const diag_mod = @import("../abi/diagnostics.zig");
const telemetry_mod = @import("../abi/telemetry.zig");

pub const ErrorCode = errors.ErrorCode;
pub const CheckpointBarrier = item_mod.CheckpointBarrier;
pub const DriverDescriptor = desc_mod.DriverDescriptor;
pub const DiagnosticSink = diag_mod.DiagnosticSink;
pub const QueryTelemetryEvent_ABI = telemetry_mod.QueryTelemetryEvent_ABI;
pub const QueryTelemetryFn = telemetry_mod.QueryTelemetryFn;
pub const MonotonicNsFn = telemetry_mod.MonotonicNsFn;
pub const DriverTelemetryHost = telemetry_mod.DriverTelemetryHost;

pub const DriveStatus = enum(u8) {
    idle = 0,
    progressed = 1,
    completed = 2,
    failed = 3,
};

pub const ShutdownMode = enum(u8) {
    graceful = 0,
    immediate = 1,
};

pub const PlanViewOpaque = opaque {};
pub const PlanDiffOpaque = opaque {};
pub const ChannelBindingsOpaque = opaque {};
pub const BackendBindingsOpaque = opaque {};
pub const DriverHostCtxOpaque = opaque {};

pub const ExecutionDriver = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        describe: *const fn (ptr: *anyopaque) DriverDescriptor,
        validate_plan: ?*const fn (ptr: *anyopaque, plan: *const PlanViewOpaque, diag: *DiagnosticSink) ErrorCode,
        bind: *const fn (
            ptr: *anyopaque,
            plan: *const PlanViewOpaque,
            ports: *ChannelBindingsOpaque,
            backends: *const BackendBindingsOpaque,
            host: *const DriverHostCtxOpaque,
        ) ErrorCode,
        drive: *const fn (ptr: *anyopaque, budget_ns: u64) DriveStatus,
        apply_epoch: *const fn (ptr: *anyopaque, diff: *const PlanDiffOpaque) ErrorCode,
        checkpoint: *const fn (ptr: *anyopaque, barrier: CheckpointBarrier) ErrorCode,
        shutdown: *const fn (ptr: *anyopaque, mode: ShutdownMode) void,
    };

    pub fn describe(self: ExecutionDriver) DriverDescriptor {
        return self.vtable.describe(self.ptr);
    }

    pub fn drive(self: ExecutionDriver, budget_ns: u64) DriveStatus {
        return self.vtable.drive(self.ptr, budget_ns);
    }

    pub fn shutdown(self: ExecutionDriver, mode: ShutdownMode) void {
        self.vtable.shutdown(self.ptr, mode);
    }
};
