const std = @import("std");
const ids = @import("ids.zig");
const trace_mod = @import("trace.zig");

pub const NodeId = ids.NodeId;
pub const TenantId = ids.TenantId;
pub const DomainId = ids.DomainId;
pub const OperatorId = ids.OperatorId;
pub const TraceContext = trace_mod.TraceContext;

/// Canonical `EventBus` topic names for neutral telemetry envelopes.
/// The engine publishes on these topics with a zero-cost fast-path when no subscribers exist;
/// external extensions (`otel`, `prometheus`, `trace_jsonl`, etc.) subscribe and serialize.
pub const Topics = struct {
    pub const METRICS: []const u8 = "telemetry.metrics";
    pub const SPANS: []const u8 = "telemetry.spans";
    pub const LOGS: []const u8 = "telemetry.logs";
    pub const QUERIES: []const u8 = "telemetry.queries";
};

/// C-ABI borrowed UTF-8/byte slice with identical 16-byte layout on 32-bit and 64-bit targets.
pub const StrView = extern struct {
    ptr: ?[*]const u8 = null,
    len: u64 = 0,

    pub fn fromSlice(slice: []const u8) StrView {
        return .{
            .ptr = if (slice.len == 0) null else slice.ptr,
            .len = slice.len,
        };
    }

    pub fn asSlice(self: StrView) []const u8 {
        if (self.len == 0 or self.ptr == null) return &.{};
        return self.ptr.?[0..@intCast(self.len)];
    }
};

/// Key/value attribute attached to a metric, span, or log envelope.
pub const TelemetryAttr_ABI = extern struct {
    key: StrView = .{},
    value: StrView = .{},
};

pub const MetricKind = enum(u8) {
    counter = 0,
    gauge = 1,
    histogram = 2,
};

/// Neutral C-ABI metric envelope published on `Topics.METRICS`.
pub const MetricEvent_ABI = extern struct {
    abi_size: u32 = @sizeOf(MetricEvent_ABI),
    kind: MetricKind = .counter,
    _pad: [3]u8 = .{ 0, 0, 0 },
    timestamp_ns: u64 = 0,
    value: f64 = 0,
    node_id: NodeId = 0,
    tenant_id: TenantId = 0,
    name: StrView = .{},
    unit: StrView = .{},
    attrs_ptr: ?[*]const TelemetryAttr_ABI = null,
    attrs_len: u64 = 0,
    trace: TraceContext = .{},

    pub fn attrs(self: MetricEvent_ABI) []const TelemetryAttr_ABI {
        if (self.attrs_len == 0 or self.attrs_ptr == null) return &.{};
        return self.attrs_ptr.?[0..@intCast(self.attrs_len)];
    }
};

pub const SpanKind = enum(u8) {
    internal = 0,
    server = 1,
    client = 2,
    producer = 3,
    consumer = 4,
};

pub const SpanStatus = enum(u8) {
    unset = 0,
    ok = 1,
    err = 2,
};

/// Neutral C-ABI distributed trace span envelope published on `Topics.SPANS`.
pub const SpanEvent_ABI = extern struct {
    abi_size: u32 = @sizeOf(SpanEvent_ABI),
    kind: SpanKind = .internal,
    status: SpanStatus = .unset,
    _pad: [2]u8 = .{ 0, 0 },
    start_time_ns: u64 = 0,
    end_time_ns: u64 = 0,
    parent_span_id: u64 = 0,
    node_id: NodeId = 0,
    tenant_id: TenantId = 0,
    name: StrView = .{},
    attrs_ptr: ?[*]const TelemetryAttr_ABI = null,
    attrs_len: u64 = 0,
    trace: TraceContext = .{},

    pub fn attrs(self: SpanEvent_ABI) []const TelemetryAttr_ABI {
        if (self.attrs_len == 0 or self.attrs_ptr == null) return &.{};
        return self.attrs_ptr.?[0..@intCast(self.attrs_len)];
    }
};

pub const LogLevel = enum(u8) {
    trace = 0,
    debug = 1,
    info = 2,
    warn = 3,
    err = 4,
    fatal = 5,
};

/// Neutral C-ABI structured log envelope published on `Topics.LOGS`.
pub const LogEvent_ABI = extern struct {
    abi_size: u32 = @sizeOf(LogEvent_ABI),
    level: LogLevel = .info,
    _pad: [3]u8 = .{ 0, 0, 0 },
    timestamp_ns: u64 = 0,
    node_id: NodeId = 0,
    tenant_id: TenantId = 0,
    operator_id: OperatorId = 0,
    domain_id: DomainId = 0,
    target: StrView = .{},
    body: StrView = .{},
    attrs_ptr: ?[*]const TelemetryAttr_ABI = null,
    attrs_len: u64 = 0,
    trace: TraceContext = .{},

    pub fn attrs(self: LogEvent_ABI) []const TelemetryAttr_ABI {
        if (self.attrs_len == 0 or self.attrs_ptr == null) return &.{};
        return self.attrs_ptr.?[0..@intCast(self.attrs_len)];
    }
};

/// Neutral C-ABI query telemetry envelope emitted by datasource drivers (e.g. `driver/sqlite`,
/// `driver/postgres`) using fingerprinted SQL (no raw literals).
pub const QueryTelemetryEvent_ABI = extern struct {
    abi_size: u32 = @sizeOf(QueryTelemetryEvent_ABI),
    ok: u8 = 1,
    _pad: [3]u8 = .{ 0, 0, 0 },
    system: StrView = .{},
    fingerprinted_sql: StrView = .{},
    duration_ns: u64 = 0,
    rows_affected: u64 = 0,
    timestamp_ns: u64 = 0,
    trace: TraceContext = .{},

    pub fn isOk(self: QueryTelemetryEvent_ABI) bool {
        return self.ok != 0;
    }
};

pub const QueryTelemetryFn = *const fn (ctx: ?*anyopaque, event: *const QueryTelemetryEvent_ABI) callconv(.c) void;
pub const MonotonicNsFn = *const fn (ctx: ?*anyopaque) callconv(.c) u64;

/// Host-injected telemetry and monotonic clock hooks passed to datasource drivers on init.
pub const DriverTelemetryHost = extern struct {
    abi_size: u32 = @sizeOf(DriverTelemetryHost),
    _pad: u32 = 0,
    ctx: ?*anyopaque = null,
    on_query_fn: ?QueryTelemetryFn = null,
    monotonic_ns_fn: ?MonotonicNsFn = null,

    pub fn emitQuery(self: *const DriverTelemetryHost, event: *const QueryTelemetryEvent_ABI) void {
        if (self.on_query_fn) |f| f(self.ctx, event);
    }

    pub fn nowNs(self: *const DriverTelemetryHost) u64 {
        if (self.monotonic_ns_fn) |f| return f(self.ctx);
        return 0;
    }
};

comptime {
    std.debug.assert(@sizeOf(StrView) == 16);
    std.debug.assert(@sizeOf(TelemetryAttr_ABI) == 32);
    std.debug.assert(@sizeOf(MetricEvent_ABI) == 120);
    std.debug.assert(@sizeOf(SpanEvent_ABI) == 112);
    std.debug.assert(@sizeOf(LogEvent_ABI) == 120);
    std.debug.assert(@sizeOf(QueryTelemetryEvent_ABI) == 96);
    if (@sizeOf(usize) == 8) {
        std.debug.assert(@sizeOf(DriverTelemetryHost) == 32);
    } else if (@sizeOf(usize) == 4) {
        std.debug.assert(@sizeOf(DriverTelemetryHost) == 20);
    }
}

test "Telemetry ABI envelopes and DriverTelemetryHost helpers" {
    const attrs = [_]TelemetryAttr_ABI{
        .{ .key = StrView.fromSlice("env"), .value = StrView.fromSlice("prod") },
    };
    const m = MetricEvent_ABI{
        .kind = .counter,
        .name = StrView.fromSlice("http.requests"),
        .unit = StrView.fromSlice("1"),
        .value = 42.0,
        .attrs_ptr = &attrs,
        .attrs_len = attrs.len,
    };
    try std.testing.expectEqualStrings("http.requests", m.name.asSlice());
    try std.testing.expectEqual(@as(usize, 1), m.attrs().len);
    try std.testing.expectEqualStrings("prod", m.attrs()[0].value.asSlice());

    const State = struct {
        seen: u32 = 0,
        last_rows: u64 = 0,
        fn onQuery(ctx: ?*anyopaque, ev: *const QueryTelemetryEvent_ABI) callconv(.c) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            self.seen += 1;
            self.last_rows = ev.rows_affected;
        }
        fn now(_: ?*anyopaque) callconv(.c) u64 {
            return 12345;
        }
    };
    var st = State{};
    const host = DriverTelemetryHost{
        .ctx = &st,
        .on_query_fn = State.onQuery,
        .monotonic_ns_fn = State.now,
    };
    try std.testing.expectEqual(@as(u64, 12345), host.nowNs());
    const q = QueryTelemetryEvent_ABI{
        .system = StrView.fromSlice("sqlite"),
        .fingerprinted_sql = StrView.fromSlice("SELECT * FROM users WHERE id = ?"),
        .duration_ns = 500,
        .rows_affected = 3,
        .ok = 1,
    };
    host.emitQuery(&q);
    try std.testing.expectEqual(@as(u32, 1), st.seen);
    try std.testing.expectEqual(@as(u64, 3), st.last_rows);
    try std.testing.expect(q.isOk());

    const empty_host = DriverTelemetryHost{};
    try std.testing.expectEqual(@as(u64, 0), empty_host.nowNs());
    empty_host.emitQuery(&q);
}
