const std = @import("std");
const ids = @import("ids.zig");
pub const NodeId = ids.NodeId;

pub const DeterminismClass = enum(u8) {
    nondeterministic = 0,
    tolerance_bounded = 1,
    bit_exact = 2,
};

pub const IsolationLevel = enum(u8) {
    L0 = 0,
    L1 = 1,
    L2 = 2,
    L3 = 3,
};

pub const PluginTrust = enum(u8) {
    untrusted = 0,
    verified = 1,
    first_party = 2,

    pub fn minIsolation(self: PluginTrust) IsolationLevel {
        return switch (self) {
            .first_party => .L0,
            .verified => .L1,
            .untrusted => .L2,
        };
    }
};

pub const NodeTrust = enum(u8) {
    edge = 0,
    standard = 1,
    trusted = 2,
};

pub const NetworkMode = enum(u8) {
    isolated = 0,
    ingress = 1,
    egress = 2,
    duplex = 3,

    /// Returns true if `ceiling` permits `requested`.
    pub fn allows(ceiling: NetworkMode, requested: NetworkMode) bool {
        return switch (ceiling) {
            .isolated => requested == .isolated,
            .ingress => requested == .isolated or requested == .ingress,
            .egress => requested == .isolated or requested == .egress,
            .duplex => true,
        };
    }
};

pub const DatasourceRole = enum(u8) {
    source = 0,
    sink = 1,
    duplex = 2,
};

pub const CaptureLevel = enum(u8) {
    off = 0,
    meta = 1,
    headers_redacted = 2,
    full = 3,
};

pub const CaptureWireMode = enum(u8) {
    off = 0,
    auto = 1,
    required = 2,
};

pub const GraphShape = enum(u8) {
    dag_only = 0,
    bounded_cycles = 1,
    arbitrary_cycles = 2,
};

pub const MutationBarrier = enum(u8) {
    immutable = 0,
    between_runs = 1,
    tick_boundary = 2,
    quiescent_point = 3,
};

pub const BackendLocality = enum(u8) {
    node_local = 0,
    remote = 1,
};

pub const SemVer = extern struct {
    major: u16 = 0,
    minor: u16 = 1,
    patch: u16 = 0,
    _pad: u16 = 0,
};

// Explicit integer bitmask namespaces (no packed structs in C-ABI extern structs).

pub const RoutingModeBits = struct {
    pub const DIRECTED: u16 = 1 << 0;
    pub const TYPE_DRIVEN: u16 = 1 << 1;
    pub const DYNAMIC_PUBSUB: u16 = 1 << 2;
    pub const GUARDED_FSM: u16 = 1 << 3;
};

pub const PartitionPolicyBits = struct {
    pub const KEY_PARTITIONED: u8 = 1 << 0;
    pub const RANGE_PARTITIONED: u8 = 1 << 1;
    pub const ROUND_ROBIN: u8 = 1 << 2;
    pub const BROADCAST: u8 = 1 << 3;
    pub const LEAST_LOADED: u8 = 1 << 4;
};

pub const OperatorLifecycleBits = struct {
    pub const STATELESS: u8 = 1 << 0;
    pub const OPAQUE_STATEFUL: u8 = 1 << 1;
    pub const MANAGED_KEYED_STATEFUL: u8 = 1 << 2;
    pub const ACTOR_ISOLATED: u8 = 1 << 3;
};

pub const ActivationGranularityBits = struct {
    pub const SINGLE_ITEM: u8 = 1 << 0;
    pub const MICRO_BATCH: u8 = 1 << 1;
    pub const ISLAND_BATCH: u8 = 1 << 2;
    pub const CLOCK_TICK: u8 = 1 << 3;
};

pub const CheckpointModeBits = struct {
    pub const NONE: u8 = 1 << 0;
    pub const PER_STEP: u8 = 1 << 1;
    pub const BARRIER_ALIGNED: u8 = 1 << 2;
    pub const BARRIER_UNALIGNED: u8 = 1 << 3;
    pub const TICK_SNAPSHOT: u8 = 1 << 4;
};

pub const DemandProtocolBits = struct {
    pub const PUSH_CREDIT: u8 = 1 << 0;
    pub const PULL_DEMAND: u8 = 1 << 1;
};

pub const OverflowPolicyBits = struct {
    pub const BOUNDED_BLOCK: u8 = 1 << 0;
    pub const DROP_OLDEST: u8 = 1 << 1;
    pub const LATEST_ONLY: u8 = 1 << 2;
};

pub const DeliveryClassBits = struct {
    pub const LOCAL: u8 = 1 << 0;
    pub const LOSSY: u8 = 1 << 1;
    pub const DURABLE: u8 = 1 << 2;
};

pub const BackendLocalityBits = struct {
    pub const NODE_LOCAL: u8 = 1 << 0;
    pub const REMOTE: u8 = 1 << 1;
};

pub const BackendFeatureBits = struct {
    pub const ASYNC_FENCE: u16 = 1 << 0;
    pub const CANCELLATION: u16 = 1 << 1;
    pub const ISLAND_COMPILE: u16 = 1 << 2;
};

pub const IslandErrorModeBits = struct {
    pub const ATOMIC: u8 = 1 << 0;
    pub const PARTIAL_COMPLETION: u8 = 1 << 1;
};

pub const StreamTransportBits = struct {
    pub const SHM_RING: u8 = 1 << 0;
    pub const RUNNER_UDS: u8 = 1 << 1;
    pub const NODELINK_MUX: u8 = 1 << 2;
};

pub const StreamCaps = extern struct {
    ownership: u8 = 0,
    durability: u8 = 0,
    integrity: u8 = 0,
    directions: u8 = 0,
    io_models: u8 = 0,
    priorities: u8 = 0,
    supported_integrity_algs: u16 = 0,

    pub const OWNERSHIP_EXCLUSIVE_1TO1: u8 = 1 << 0;
    pub const OWNERSHIP_SHARED_1TON: u8 = 1 << 1;

    pub const DURABILITY_EPHEMERAL: u8 = 1 << 0;
    pub const DURABILITY_REPLAY_PRODUCER: u8 = 1 << 1;
    pub const DURABILITY_TEE_TO_CAS: u8 = 1 << 2;

    pub const INTEGRITY_NONE: u8 = 1 << 0;
    pub const INTEGRITY_LINEAR_EOF: u8 = 1 << 1;
    pub const INTEGRITY_INCREMENTAL_TREE: u8 = 1 << 2;

    pub const DIR_UNI: u8 = 1 << 0;
    pub const DIR_BIDI: u8 = 1 << 1;

    pub const IO_ASYNC_POLL: u8 = 1 << 0;
    pub const IO_BLOCKING_SYNC: u8 = 1 << 1;

    pub const PRIO_INTERACTIVE: u8 = 1 << 0;
    pub const PRIO_BULK: u8 = 1 << 1;
};

/// POD descriptor advertised by every `ExecutionDriver`.
pub const DriverDescriptor = extern struct {
    abi_size: u32 = @sizeOf(DriverDescriptor),
    id: [64]u8 = @splat(0),
    paradigm: [32]u8 = @splat(0),
    version: SemVer = .{},
    topology: TopologyCaps = .{},
    execution: ExecutionCaps = .{},
    channels: ChannelCaps = .{},
    backend_reqs: BackendReqs = .{},

    pub const TopologyCaps = extern struct {
        graph_shape: GraphShape = .dag_only,
        mutation_barrier: MutationBarrier = .immutable,
        routing_modes: u16 = 0,
        partition_policies: u8 = 0,
        supports_island_fusion: u8 = 0,
    };

    pub const ExecutionCaps = extern struct {
        operator_lifecycles: u8 = 0,
        activation_granularity: u8 = 0,
        determinism_ceiling: DeterminismClass = .bit_exact,
        checkpoint_modes: u8 = 0,
        zero_alloc_hotpath: u8 = 0,
        _pad: u8 = 0,
    };

    pub const ChannelCaps = extern struct {
        demand_protocols: u8 = 0,
        overflow_policies: u8 = 0,
        delivery_classes: u8 = 0,
        _pad: u8 = 0,
        stream_caps: StreamCaps = .{},
    };

    pub const BackendReqs = extern struct {
        allowed_locality: u8 = 0,
        _pad: u8 = 0,
        required_features: u16 = 0,
        _pad2: u32 = 0,
        max_dispatch_latency_ns: u64 = 0,
    };
};

/// POD descriptor advertised by every `ExecutionBackend`.
pub const BackendDescriptor = extern struct {
    abi_size: u32 = @sizeOf(BackendDescriptor),
    id: [64]u8 = @splat(0),
    locality: BackendLocality = .node_local,
    isolation_level: IsolationLevel = .L0,
    determinism: DeterminismClass = .bit_exact,
    supports_islands: u8 = 0,
    island_error_modes: u8 = 0,
    supported_activations: u8 = 0,
    supported_stream_transports: u8 = 0,
    _pad: u8 = 0,
    features: u16 = 0,
    runner_protocol_version: u16 = 0,
    memory_domains_in: u32 = 0,
    memory_domains_out: u32 = 0,
    max_ipc_latency_ns: u64 = 0,
    device_affinity: u64 = 0,
};

/// Control-plane / Placer node capability advertisement.
pub const NodeCapabilities = struct {
    node_id: NodeId = 0,
    roles_mask: u32 = 0,
    node_trust: NodeTrust = .standard,
    residency_tags: []const []const u8 = &.{},
    drivers: []const DriverDescriptor = &.{},
    backends: []const BackendDescriptor = &.{},
    stream_verifiers: []const []const u8 = &.{},
    collective_backends: []const []const u8 = &.{},
    has_capture_wire_l2_l4: bool = false,
    has_capture_attribution_cgroup: bool = false,
};

/// Reads a versioned C-ABI struct from `src_bytes` fail-closed:
/// copies at most `min(src_bytes.len, src_abi_size, @sizeOf(T))` bytes,
/// zero-fills any tail fields, and sets `out.abi_size = @sizeOf(T)`.
pub fn copyFailClosed(comptime T: type, src_bytes: []const u8) T {
    var out: T = std.mem.zeroes(T);
    if (src_bytes.len >= @sizeOf(u32)) {
        const src_abi_size = std.mem.bytesToValue(u32, src_bytes[0..4]);
        const copy_len = @min(src_bytes.len, @min(@as(usize, src_abi_size), @sizeOf(T)));
        const out_bytes = std.mem.asBytes(&out);
        @memcpy(out_bytes[0..copy_len], src_bytes[0..copy_len]);
    }
    out.abi_size = @sizeOf(T);
    return out;
}

comptime {
    std.debug.assert(@sizeOf(SemVer) == 8);
    std.debug.assert(@sizeOf(StreamCaps) == 8);
    std.debug.assert(@sizeOf(DriverDescriptor.TopologyCaps) == 6);
    std.debug.assert(@sizeOf(DriverDescriptor.ExecutionCaps) == 6);
    std.debug.assert(@sizeOf(DriverDescriptor.ChannelCaps) == 12);
    std.debug.assert(@sizeOf(DriverDescriptor.BackendReqs) == 16);
    std.debug.assert(@offsetOf(DriverDescriptor, "id") == 4);
    std.debug.assert(@offsetOf(BackendDescriptor, "id") == 4);
    std.debug.assert(@offsetOf(BackendDescriptor, "max_ipc_latency_ns") == 88);
}

test "copyFailClosed zero-fills truncated DriverDescriptor tail" {
    var full = DriverDescriptor{
        .id = ids.fixedString(64, "parabellum.graph_batch"),
        .paradigm = ids.fixedString(32, "graph_batch"),
        .topology = .{
            .graph_shape = .bounded_cycles,
            .routing_modes = RoutingModeBits.DIRECTED | RoutingModeBits.GUARDED_FSM,
            .supports_island_fusion = 1,
        },
        .backend_reqs = .{
            .allowed_locality = BackendLocalityBits.NODE_LOCAL,
            .max_dispatch_latency_ns = 5000,
        },
    };
    // Simulate an older/smaller descriptor truncated before backend_reqs
    const trunc_len = @offsetOf(DriverDescriptor, "backend_reqs");
    full.abi_size = trunc_len;

    const raw = std.mem.asBytes(&full)[0..trunc_len];
    const decoded = copyFailClosed(DriverDescriptor, raw);

    try std.testing.expectEqual(@as(u32, @sizeOf(DriverDescriptor)), decoded.abi_size);
    try std.testing.expectEqualStrings("parabellum.graph_batch", ids.fixedStringSlice(&decoded.id));
    try std.testing.expectEqual(GraphShape.bounded_cycles, decoded.topology.graph_shape);
    try std.testing.expectEqual(@as(u8, 1), decoded.topology.supports_island_fusion);
    // Tail fields beyond trunc_len must be zeroed (fail-closed)
    try std.testing.expectEqual(@as(u8, 0), decoded.backend_reqs.allowed_locality);
    try std.testing.expectEqual(@as(u64, 0), decoded.backend_reqs.max_dispatch_latency_ns);
}

test "NetworkMode.allows full 16-entry truth table" {
    const modes = std.enums.values(NetworkMode);
    for (modes) |ceiling| {
        for (modes) |req| {
            const expected: bool = switch (ceiling) {
                .isolated => req == .isolated,
                .ingress => req == .isolated or req == .ingress,
                .egress => req == .isolated or req == .egress,
                .duplex => true,
            };
            try std.testing.expectEqual(expected, ceiling.allows(req));
        }
    }
}

test "PluginTrust.minIsolation mapping" {
    try std.testing.expectEqual(IsolationLevel.L0, PluginTrust.first_party.minIsolation());
    try std.testing.expectEqual(IsolationLevel.L1, PluginTrust.verified.minIsolation());
    try std.testing.expectEqual(IsolationLevel.L2, PluginTrust.untrusted.minIsolation());
}
