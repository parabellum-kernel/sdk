const std = @import("std");

pub const Severity = enum(u8) {
    error_fatal,
    warning,
    info,
};

pub const ConstraintKind = enum(u16) {
    topology_shape,
    routing_mode,
    partitioning_stateful,
    channel_flow_or_delivery,
    stream_spec_unsupported,
    blocking_stream_io,
    operator_state_mode,
    determinism_ceiling,
    checkpoint_mode_or_domain,
    backend_locality_or_latency,
    island_fusion_semantics,
    memory_domain_colocation,
    schema_mismatch,
    security_trust_or_isolation,
    node_residency_or_capture,
    mutation_barrier_violation,
};

pub const SubjectKind = enum(u8) {
    plan,
    node,
    edge,
    port,
    island,
    host_node,
};

pub const Diagnostic = struct {
    rule_id: []const u8,
    severity: Severity,
    kind: ConstraintKind,
    subject_kind: SubjectKind,
    subject_id: []const u8,
    required: []const u8,
    provided: []const u8,
    hint: []const u8,
};

pub const DiagnosticSink = struct {
    ptr: *anyopaque,
    emit_fn: *const fn (ptr: *anyopaque, diag: *const Diagnostic) void,
    error_count: u32 = 0,

    pub fn emit(self: *DiagnosticSink, diag: *const Diagnostic) void {
        if (diag.severity == .error_fatal) self.error_count += 1;
        self.emit_fn(self.ptr, diag);
    }
};

/// Built-in collecting sink for tests and CLI diagnostics.
pub const CollectingSink = struct {
    allocator: std.mem.Allocator,
    items: std.ArrayListUnmanaged(Diagnostic) = .empty,
    oom: bool = false,

    pub fn init(allocator: std.mem.Allocator) CollectingSink {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *CollectingSink) void {
        self.items.deinit(self.allocator);
    }

    pub fn sink(self: *CollectingSink) DiagnosticSink {
        return .{
            .ptr = self,
            .emit_fn = emitImpl,
        };
    }

    fn emitImpl(ptr: *anyopaque, diag: *const Diagnostic) void {
        const self: *CollectingSink = @ptrCast(@alignCast(ptr));
        self.items.append(self.allocator, diag.*) catch {
            self.oom = true;
        };
    }
};

test "DiagnosticSink counts error_fatal and ignores warning/info" {
    var collector = CollectingSink.init(std.testing.allocator);
    defer collector.deinit();

    var s = collector.sink();

    s.emit(&.{
        .rule_id = "R2",
        .severity = .error_fatal,
        .kind = .partitioning_stateful,
        .subject_kind = .edge,
        .subject_id = "e1",
        .required = "key_partitioned",
        .provided = "round_robin",
        .hint = "use key_partitioned",
    });
    s.emit(&.{
        .rule_id = "R3",
        .severity = .warning,
        .kind = .island_fusion_semantics,
        .subject_kind = .island,
        .subject_id = "i0",
        .required = "atomic",
        .provided = "best_effort",
        .hint = "defused node",
    });
    s.emit(&.{
        .rule_id = "A1",
        .severity = .info,
        .kind = .topology_shape,
        .subject_kind = .plan,
        .subject_id = "p0",
        .required = "dag_only",
        .provided = "dag_only",
        .hint = "ok",
    });
    s.emit(&.{
        .rule_id = "A11",
        .severity = .error_fatal,
        .kind = .blocking_stream_io,
        .subject_kind = .port,
        .subject_id = "p1",
        .required = "async_poll",
        .provided = "blocking_sync",
        .hint = "enable blocking_sync",
    });

    try std.testing.expectEqual(@as(u32, 2), s.error_count);
    try std.testing.expectEqual(@as(usize, 4), collector.items.items.len);
    try std.testing.expect(!collector.oom);
}
