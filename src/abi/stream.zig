const std = @import("std");

pub const StreamDirection = enum(u8) {
    read_only = 0,
    write_only = 1,
    bidi = 2,
};

pub const StreamIoModel = enum(u8) {
    async_poll = 0,
    blocking_sync = 1,
};

pub const StreamIntegrity = enum(u8) {
    none = 0,
    linear_eof = 1,
    incremental_tree = 2,
};

pub const IntegrityAlg = enum(u8) {
    unspecified_default = 0,
    sha256_linear = 1,
    blake3_linear = 2,
    blake3_bao = 3,
    merkle_sha256 = 4,
    custom_spi = 15,
};

pub const StreamTransport = enum(u8) {
    shm_ring = 0,
    runner_uds = 1,
    nodelink_mux = 2,
};

pub const StreamOwnership = enum(u8) {
    exclusive_1to1 = 0,
    shared_1toN = 1,
};

pub const StreamDurability = enum(u8) {
    ephemeral = 0,
    replay_producer = 1,
    tee_to_cas = 2,
};

pub const StreamPriority = enum(u8) {
    interactive = 0,
    bulk = 1,
};

/// Bitmask constants for `on_stream_event`.
pub const StreamEvents = struct {
    pub const READABLE: u32 = 1 << 0;
    pub const WRITABLE: u32 = 1 << 1;
    pub const EOS: u32 = 1 << 2;
    pub const CANCELLED: u32 = 1 << 3;
    pub const ABORTED: u32 = 1 << 4;
};

/// Versioned C-ABI stream handle carried inside `PayloadRef.stream_ref`.
pub const StreamHandle = extern struct {
    abi_size: u32 = @sizeOf(StreamHandle),
    generation: u32 = 0,
    stream_id_lo: u64 = 0,
    stream_id_hi: u64 = 0,
    origin_node: u64 = 0,
    /// Packed flags:
    /// - bits 0..1: direction (2 bits)
    /// - bit 2: io_model (1 bit)
    /// - bits 3..4: integrity (2 bits)
    /// - bits 5..8: integrity_alg (4 bits)
    /// - bits 9..10: transport (2 bits)
    /// - bits 11..31: reserved (must be 0)
    flags: u32 = 0,
    _pad: u32 = 0,
    transport_desc: u64 = 0,

    pub const UnpackedFlags = struct {
        direction: StreamDirection,
        io_model: StreamIoModel,
        integrity: StreamIntegrity,
        integrity_alg: IntegrityAlg,
        transport: StreamTransport,
    };

    pub fn packFlags(
        direction: StreamDirection,
        io_model: StreamIoModel,
        integrity: StreamIntegrity,
        integrity_alg: IntegrityAlg,
        transport: StreamTransport,
    ) u32 {
        var f: u32 = 0;
        f |= (@as(u32, @intFromEnum(direction)) & 0x3) << 0;
        f |= (@as(u32, @intFromEnum(io_model)) & 0x1) << 2;
        f |= (@as(u32, @intFromEnum(integrity)) & 0x3) << 3;
        f |= (@as(u32, @intFromEnum(integrity_alg)) & 0xF) << 5;
        f |= (@as(u32, @intFromEnum(transport)) & 0x3) << 9;
        return f;
    }

    pub fn unpackFlags(flags: u32) ?UnpackedFlags {
        const dir_raw: u8 = @intCast((flags >> 0) & 0x3);
        const io_raw: u8 = @intCast((flags >> 2) & 0x1);
        const int_raw: u8 = @intCast((flags >> 3) & 0x3);
        const alg_raw: u8 = @intCast((flags >> 5) & 0xF);
        const tr_raw: u8 = @intCast((flags >> 9) & 0x3);

        const direction = std.enums.fromInt(StreamDirection, dir_raw) orelse return null;
        const io_model = std.enums.fromInt(StreamIoModel, io_raw) orelse return null;
        const integrity = std.enums.fromInt(StreamIntegrity, int_raw) orelse return null;
        const integrity_alg = std.enums.fromInt(IntegrityAlg, alg_raw) orelse return null;
        const transport = std.enums.fromInt(StreamTransport, tr_raw) orelse return null;

        return .{
            .direction = direction,
            .io_model = io_model,
            .integrity = integrity,
            .integrity_alg = integrity_alg,
            .transport = transport,
        };
    }
};

/// Declarative stream specification negotiated in Pre-Flight (Annex B §2.2, Annex D A10).
pub const StreamSpec = extern struct {
    abi_size: u32 = @sizeOf(StreamSpec),
    direction: StreamDirection = .read_only,
    ownership: StreamOwnership = .exclusive_1to1,
    durability: StreamDurability = .ephemeral,
    integrity: StreamIntegrity = .none,
    integrity_alg: IntegrityAlg = .unspecified_default,
    io_model: StreamIoModel = .async_poll,
    priority: StreamPriority = .bulk,
    transport: StreamTransport = .shm_ring,
    custom_verifier_id: [32]u8 = @splat(0),
    chunk_size_bytes: u32 = 0,
    ring_capacity_bytes: u32 = 0,
};

comptime {
    std.debug.assert(@sizeOf(StreamHandle) == 48);
    std.debug.assert(@offsetOf(StreamHandle, "flags") == 32);
    std.debug.assert(@offsetOf(StreamHandle, "transport_desc") == 40);
    std.debug.assert(@sizeOf(StreamSpec) == 52);
}

test "StreamHandle packFlags and unpackFlags round-trip for all enum values" {
    const dirs = std.enums.values(StreamDirection);
    const ios = std.enums.values(StreamIoModel);
    const ints = std.enums.values(StreamIntegrity);
    const algs = std.enums.values(IntegrityAlg);
    const trs = std.enums.values(StreamTransport);

    for (dirs) |d| {
        for (ios) |io| {
            for (ints) |integ| {
                for (algs) |alg| {
                    for (trs) |tr| {
                        const packed_val = StreamHandle.packFlags(d, io, integ, alg, tr);
                        const unpacked = StreamHandle.unpackFlags(packed_val).?;
                        try std.testing.expectEqual(d, unpacked.direction);
                        try std.testing.expectEqual(io, unpacked.io_model);
                        try std.testing.expectEqual(integ, unpacked.integrity);
                        try std.testing.expectEqual(alg, unpacked.integrity_alg);
                        try std.testing.expectEqual(tr, unpacked.transport);
                    }
                }
            }
        }
    }
}
