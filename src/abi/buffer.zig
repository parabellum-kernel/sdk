const std = @import("std");

/// Physical or logical memory domain for a `BufferHandle`.
pub const MemoryDomain = enum(u8) {
    cpu_slice = 0,
    shm_fd = 1,
    dmabuf_fd = 2,
    vk_buffer = 3,
    vk_image = 4,
    device_buffer = 5,

    pub fn isHardware(self: MemoryDomain) bool {
        return switch (self) {
            .dmabuf_fd, .vk_buffer, .vk_image, .device_buffer => true,
            .cpu_slice, .shm_fd => false,
        };
    }

    pub fn bit(self: MemoryDomain) u32 {
        return @as(u32, 1) << @as(u5, @intCast(@intFromEnum(self)));
    }
};

/// Lifetime ownership semantics for a `BufferHandle`.
pub const Ownership = enum(u8) {
    borrowed = 0,
    owned = 1,
    leased = 2,
};

/// Synchronization fence/semaphore attached to a `BufferHandle`.
pub const SyncPoint = extern struct {
    kind: u8 = 0, // 0 = none, 1 = timeline_semaphore, 2 = event_fd, 3 = fence_fd
    _pad: [7]u8 = @splat(0),
    handle: u64 = 0,
    value: u64 = 0,

    pub const KIND_NONE: u8 = 0;
    pub const KIND_TIMELINE_SEMAPHORE: u8 = 1;
    pub const KIND_EVENT_FD: u8 = 2;
    pub const KIND_FENCE_FD: u8 = 3;
};

/// Optional domain-specific extension descriptor (DLPack, Vulkan, CUDA, etc.).
pub const DomainExt = extern struct {
    abi_size: u32 = @sizeOf(DomainExt),
    ext_kind: u32 = 0, // 0 = none, 1 = dlpack, 2 = vulkan, 3 = cuda, 4 = rocm, 5 = metal
    payload: [32]u8 = @splat(0),

    pub const EXT_NONE: u32 = 0;
    pub const EXT_DLPACK: u32 = 1;
    pub const EXT_VULKAN: u32 = 2;
    pub const EXT_CUDA: u32 = 3;
    pub const EXT_ROCM: u32 = 4;
    pub const EXT_METAL: u32 = 5;
};

/// Memory-domain-aware BufferHandle v2.
pub const BufferHandle = extern struct {
    abi_size: u32 = @sizeOf(BufferHandle),
    generation: u32 = 0,
    domain: MemoryDomain = .cpu_slice,
    ownership: Ownership = .borrowed,
    _pad: [2]u8 = .{ 0, 0 },
    flags: u32 = 0,
    ptr_or_fd: u64 = 0,
    offset: u64 = 0,
    len: u64 = 0,
    capacity: u64 = 0,
    done_sync: SyncPoint = .{},
    domain_ext_ptr: ?*const DomainExt = null,

    pub fn fromCpuSlice(slice: []const u8) BufferHandle {
        return .{
            .domain = .cpu_slice,
            .ownership = .borrowed,
            .ptr_or_fd = if (slice.len == 0) 0 else @intFromPtr(slice.ptr),
            .offset = 0,
            .len = slice.len,
            .capacity = slice.len,
        };
    }

    pub fn asCpuSlice(self: BufferHandle) ?[]const u8 {
        if (self.domain != .cpu_slice) return null;
        if (self.len == 0) return &.{};
        if (self.ptr_or_fd == 0) return null;
        const base: [*]const u8 = @ptrFromInt(self.ptr_or_fd);
        const start: usize = @intCast(self.offset);
        const length: usize = @intCast(self.len);
        return base[start .. start + length];
    }
};

comptime {
    std.debug.assert(@sizeOf(SyncPoint) == 24);
    std.debug.assert(@sizeOf(DomainExt) == 40);
    std.debug.assert(@offsetOf(BufferHandle, "ptr_or_fd") == 16);
    std.debug.assert(@offsetOf(BufferHandle, "done_sync") == 48);
}

test "BufferHandle cpu_slice round-trip and hardware check" {
    const msg = "parabellum";
    const bh = BufferHandle.fromCpuSlice(msg);
    try std.testing.expectEqualStrings(msg, bh.asCpuSlice().?);
    try std.testing.expect(!MemoryDomain.cpu_slice.isHardware());
    try std.testing.expect(!MemoryDomain.shm_fd.isHardware());
    try std.testing.expect(MemoryDomain.dmabuf_fd.isHardware());
    try std.testing.expect(MemoryDomain.vk_buffer.isHardware());

    const empty_bh = BufferHandle.fromCpuSlice(&.{});
    try std.testing.expectEqual(@as(usize, 0), empty_bh.asCpuSlice().?.len);

    var hw_bh = bh;
    hw_bh.domain = .dmabuf_fd;
    try std.testing.expectEqual(@as(?[]const u8, null), hw_bh.asCpuSlice());
}
