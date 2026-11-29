const std = @import("std");

/// Exact 64-byte cache-line-aligned TLS SeqLock ABI for continuous profiling
/// (eBPF/perf stack walkers read this lock-free via `generation`).
pub const ProfilerContext = extern struct {
    abi_version: u16 = 1,
    flags: u16 = 0,
    /// SeqLock counter: odd = writer active, even = consistent snapshot.
    generation: u32 = 0,
    node_id: u64 = 0,
    tenant_id: u64 = 0,
    domain_id: u32 = 0,
    operator_id: u32 = 0,
    job_id_lo: u64 = 0,
    job_id_hi: u64 = 0,
    _pad: [16]u8 = @splat(0),
};

comptime {
    std.debug.assert(@sizeOf(ProfilerContext) == 64);
    std.debug.assert(@offsetOf(ProfilerContext, "generation") == 4);
    std.debug.assert(@offsetOf(ProfilerContext, "node_id") == 8);
    std.debug.assert(@offsetOf(ProfilerContext, "tenant_id") == 16);
    std.debug.assert(@offsetOf(ProfilerContext, "domain_id") == 24);
    std.debug.assert(@offsetOf(ProfilerContext, "operator_id") == 28);
    std.debug.assert(@offsetOf(ProfilerContext, "job_id_lo") == 32);
    std.debug.assert(@offsetOf(ProfilerContext, "job_id_hi") == 40);
}

test "ProfilerContext default layout" {
    const ctx = ProfilerContext{};
    try std.testing.expectEqual(@as(u16, 1), ctx.abi_version);
    try std.testing.expectEqual(@as(u32, 0), ctx.generation);
}
