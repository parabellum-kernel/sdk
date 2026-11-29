/// UNSTABLE (M0 — Rule of Three)
const std = @import("std");
const errors = @import("../abi/errors.zig");
const ids = @import("../abi/ids.zig");
const trace_mod = @import("../abi/trace.zig");

pub const ErrorCode = errors.ErrorCode;
pub const TenantId = ids.TenantId;
pub const WorkloadId = ids.WorkloadId;
pub const TraceContext = trace_mod.TraceContext;

pub const CallContext = struct {
    tenant_id: TenantId = 0,
    workload_id: WorkloadId = 0,
    trace: TraceContext = .{},
    method: []const u8 = "",
    subject: []const u8 = "",
    metadata: ?*anyopaque = null,
};

pub const NextFn = *const fn (ptr: *anyopaque, ctx: *CallContext) ErrorCode;

pub const Next = struct {
    ptr: *anyopaque,
    call_fn: NextFn,

    pub fn call(self: Next, ctx: *CallContext) ErrorCode {
        return self.call_fn(self.ptr, ctx);
    }
};

pub const Interceptor = struct {
    ptr: *anyopaque,
    invoke_fn: *const fn (ptr: *anyopaque, ctx: *CallContext, next: Next) ErrorCode,
};

/// Executes 0..N interceptors in order before invoking the terminal handler.
pub const InterceptorChain = struct {
    interceptors: []const Interceptor = &.{},

    pub fn execute(self: InterceptorChain, ctx: *CallContext, terminal: Next) ErrorCode {
        if (self.interceptors.len == 0) {
            return terminal.call(ctx);
        }
        var state = ChainState{
            .interceptors = self.interceptors,
            .index = 0,
            .terminal = terminal,
        };
        return state.step(ctx);
    }

    const ChainState = struct {
        interceptors: []const Interceptor,
        index: usize,
        terminal: Next,

        fn step(self: *ChainState, ctx: *CallContext) ErrorCode {
            if (self.index >= self.interceptors.len) {
                return self.terminal.call(ctx);
            }
            const cur = self.interceptors[self.index];
            self.index += 1;
            const next = Next{
                .ptr = self,
                .call_fn = stepFn,
            };
            return cur.invoke_fn(cur.ptr, ctx, next);
        }

        fn stepFn(ptr: *anyopaque, ctx: *CallContext) ErrorCode {
            const self: *ChainState = @ptrCast(@alignCast(ptr));
            return self.step(ctx);
        }
    };
};

test "InterceptorChain 0 interceptors direct pass-through" {
    const Terminal = struct {
        called: bool = false,
        fn call(ptr: *anyopaque, ctx: *CallContext) ErrorCode {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.called = true;
            _ = ctx;
            return .ok;
        }
    };

    var term = Terminal{};
    var ctx = CallContext{ .method = "ping" };
    const chain = InterceptorChain{};
    const rc = chain.execute(&ctx, .{ .ptr = &term, .call_fn = Terminal.call });
    try std.testing.expectEqual(ErrorCode.ok, rc);
    try std.testing.expect(term.called);
}

test "InterceptorChain 3 interceptors strict order and short-circuit abort" {
    const Log = struct {
        buf: [8]u8 = @splat(0),
        len: usize = 0,
        fn push(self: *@This(), c: u8) void {
            self.buf[self.len] = c;
            self.len += 1;
        }
        fn slice(self: *const @This()) []const u8 {
            return self.buf[0..self.len];
        }
    };

    const Mw = struct {
        tag: u8,
        abort_with: ?ErrorCode = null,
        log: *Log,
        fn invoke(ptr: *anyopaque, ctx: *CallContext, next: Next) ErrorCode {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            self.log.push(self.tag);
            if (self.abort_with) |err| return err;
            const rc = next.call(ctx);
            self.log.push(std.ascii.toUpper(self.tag));
            return rc;
        }
    };

    const Term = struct {
        log: *Log,
        fn call(ptr: *anyopaque, ctx: *CallContext) ErrorCode {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            _ = ctx;
            self.log.push('t');
            return .ok;
        }
    };

    // Pass-through through 3 interceptors: a -> b -> c -> t -> C -> B -> A
    var log1 = Log{};
    var m1 = Mw{ .tag = 'a', .log = &log1 };
    var m2 = Mw{ .tag = 'b', .log = &log1 };
    var m3 = Mw{ .tag = 'c', .log = &log1 };
    var term1 = Term{ .log = &log1 };
    const list1 = [_]Interceptor{
        .{ .ptr = &m1, .invoke_fn = Mw.invoke },
        .{ .ptr = &m2, .invoke_fn = Mw.invoke },
        .{ .ptr = &m3, .invoke_fn = Mw.invoke },
    };
    var ctx = CallContext{};
    const rc1 = (InterceptorChain{ .interceptors = &list1 }).execute(&ctx, .{ .ptr = &term1, .call_fn = Term.call });
    try std.testing.expectEqual(ErrorCode.ok, rc1);
    try std.testing.expectEqualStrings("abctCBA", log1.slice());

    // Short-circuit at m2: a -> b (abort) -> A
    var log2 = Log{};
    var s1 = Mw{ .tag = 'a', .log = &log2 };
    var s2 = Mw{ .tag = 'b', .abort_with = .revoked, .log = &log2 };
    var s3 = Mw{ .tag = 'c', .log = &log2 };
    var term2 = Term{ .log = &log2 };
    const list2 = [_]Interceptor{
        .{ .ptr = &s1, .invoke_fn = Mw.invoke },
        .{ .ptr = &s2, .invoke_fn = Mw.invoke },
        .{ .ptr = &s3, .invoke_fn = Mw.invoke },
    };
    const rc2 = (InterceptorChain{ .interceptors = &list2 }).execute(&ctx, .{ .ptr = &term2, .call_fn = Term.call });
    try std.testing.expectEqual(ErrorCode.revoked, rc2);
    try std.testing.expectEqualStrings("abA", log2.slice());
}
