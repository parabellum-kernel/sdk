const std = @import("std");
const ids = @import("ids.zig");
pub const NodeId = ids.NodeId;

/// Hybrid Logical Clock timestamp for causal ordering across nodes.
pub const HlcTimestamp = extern struct {
    physical_ns: u64 = 0,
    logical: u32 = 0,
    _pad: u32 = 0,
    node_id: NodeId = 0,

    pub fn order(a: HlcTimestamp, b: HlcTimestamp) std.math.Order {
        if (a.physical_ns != b.physical_ns) return std.math.order(a.physical_ns, b.physical_ns);
        if (a.logical != b.logical) return std.math.order(a.logical, b.logical);
        return std.math.order(a.node_id, b.node_id);
    }

    pub fn tickLocal(last: HlcTimestamp, now_ns: u64, node_id: NodeId) HlcTimestamp {
        if (now_ns > last.physical_ns) {
            return .{ .physical_ns = now_ns, .logical = 0, .node_id = node_id };
        }
        return .{ .physical_ns = last.physical_ns, .logical = last.logical +| 1, .node_id = node_id };
    }

    pub fn receiveRemote(last: HlcTimestamp, remote: HlcTimestamp, now_ns: u64, node_id: NodeId) HlcTimestamp {
        const max_phys = @max(now_ns, @max(last.physical_ns, remote.physical_ns));
        const next_logical: u32 = if (max_phys == last.physical_ns and max_phys == remote.physical_ns)
            @max(last.logical, remote.logical) +| 1
        else if (max_phys == last.physical_ns)
            last.logical +| 1
        else if (max_phys == remote.physical_ns)
            remote.logical +| 1
        else
            0;
        return .{ .physical_ns = max_phys, .logical = next_logical, .node_id = node_id };
    }
};

comptime {
    std.debug.assert(@sizeOf(HlcTimestamp) == 24);
    std.debug.assert(@offsetOf(HlcTimestamp, "logical") == 8);
    std.debug.assert(@offsetOf(HlcTimestamp, "node_id") == 16);
}

test "HlcTimestamp monotonicity on local regression and remote receive" {
    const t0 = HlcTimestamp{ .physical_ns = 1000, .logical = 0, .node_id = 1 };
    // Clock regression: now_ns < last.physical_ns
    const t1 = HlcTimestamp.tickLocal(t0, 900, 1);
    try std.testing.expectEqual(@as(u64, 1000), t1.physical_ns);
    try std.testing.expectEqual(@as(u32, 1), t1.logical);
    try std.testing.expectEqual(std.math.Order.gt, HlcTimestamp.order(t1, t0));

    // Clock advances
    const t2 = HlcTimestamp.tickLocal(t1, 1200, 1);
    try std.testing.expectEqual(@as(u64, 1200), t2.physical_ns);
    try std.testing.expectEqual(@as(u32, 0), t2.logical);
    try std.testing.expectEqual(std.math.Order.gt, HlcTimestamp.order(t2, t1));

    // Receive remote with equal physical_ns and higher logical
    const remote = HlcTimestamp{ .physical_ns = 1200, .logical = 5, .node_id = 2 };
    const t3 = HlcTimestamp.receiveRemote(t2, remote, 1100, 1);
    try std.testing.expectEqual(@as(u64, 1200), t3.physical_ns);
    try std.testing.expectEqual(@as(u32, 6), t3.logical);
    try std.testing.expectEqual(std.math.Order.gt, HlcTimestamp.order(t3, t2));
    try std.testing.expectEqual(std.math.Order.gt, HlcTimestamp.order(t3, remote));

    // Receive remote when local physical_ns is ahead of both
    const t4 = HlcTimestamp.receiveRemote(t3, remote, 2000, 1);
    try std.testing.expectEqual(@as(u64, 2000), t4.physical_ns);
    try std.testing.expectEqual(@as(u32, 0), t4.logical);
    try std.testing.expectEqual(std.math.Order.gt, HlcTimestamp.order(t4, t3));
}
