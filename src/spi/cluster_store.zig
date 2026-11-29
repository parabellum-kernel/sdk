/// UNSTABLE (M0 — Rule of Three)
const std = @import("std");
const errors = @import("../abi/errors.zig");
const ids = @import("../abi/ids.zig");

pub const ErrorCode = errors.ErrorCode;
pub const NodeId = ids.NodeId;
pub const FencingToken = ids.FencingToken;

pub const GroupId = [32]u8;

pub const Lease = extern struct {
    fencing_token: FencingToken = 0,
    owner_node: NodeId = 0,
    expires_at_ns: u64 = 0,
};

pub const WatchEvent = struct {
    revision: u64 = 0,
    key: []const u8,
    value: []const u8,
    deleted: bool = false,
};

pub const ClusterStore = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        create_group: *const fn (ptr: *anyopaque, group: GroupId) ErrorCode,
        propose: *const fn (ptr: *anyopaque, group: GroupId, key: []const u8, value: []const u8, fencing_token: FencingToken) ErrorCode,
        read: *const fn (ptr: *anyopaque, group: GroupId, key: []const u8, allocator: std.mem.Allocator, out_value: *?[]u8) ErrorCode,
        lease_acquire: *const fn (ptr: *anyopaque, group: GroupId, key: []const u8, owner: NodeId, ttl_ns: u64, out_lease: *Lease) ErrorCode,
        lease_renew: *const fn (ptr: *anyopaque, group: GroupId, key: []const u8, lease: *Lease, ttl_ns: u64) ErrorCode,
        lease_release: *const fn (ptr: *anyopaque, group: GroupId, key: []const u8, token: FencingToken) ErrorCode,
        deinit: *const fn (ptr: *anyopaque) void,
    };
};

comptime {
    std.debug.assert(@sizeOf(Lease) == 24);
}
