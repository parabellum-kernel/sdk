const std = @import("std");

pub const abi = struct {
    pub const errors = @import("abi/errors.zig");
    pub const ids = @import("abi/ids.zig");
    pub const hlc = @import("abi/hlc.zig");
    pub const trace = @import("abi/trace.zig");
    pub const profiler = @import("abi/profiler.zig");
    pub const buffer = @import("abi/buffer.zig");
    pub const stream = @import("abi/stream.zig");
    pub const item = @import("abi/item.zig");
    pub const descriptors = @import("abi/descriptors.zig");
    pub const diagnostics = @import("abi/diagnostics.zig");
    pub const telemetry = @import("abi/telemetry.zig");
    pub const v1_freeze_test = @import("abi/v1_freeze_test.zig");
};

pub const spi = struct {
    pub const operator = @import("spi/operator.zig");
    pub const driver = @import("spi/driver.zig");
    pub const backend = @import("spi/backend.zig");
    pub const cluster_store = @import("spi/cluster_store.zig");
    pub const interceptor = @import("spi/interceptor.zig");
};

pub const task = @import("task.zig");

test {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(abi);
    std.testing.refAllDecls(spi);
    std.testing.refAllDecls(task);
}
