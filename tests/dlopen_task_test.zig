const std = @import("std");
const sdk = @import("parabellum_sdk");

const Sink = struct {
    emitted: u32 = 0,
    last_port: sdk.task.PortId = 0,

    fn emit(ptr: *anyopaque, port_id: sdk.task.PortId, _: *const sdk.task.Item) callconv(.c) sdk.task.ErrorCode {
        const self: *@This() = @ptrCast(@alignCast(ptr));
        self.emitted += 1;
        self.last_port = port_id;
        return .ok;
    }
};

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const so_path = it.next() orelse return error.MissingPluginPath;

    var lib = try std.DynLib.open(so_path);
    defer lib.close();

    const get_vtable = lib.lookup(sdk.task.TaskVTableFn, sdk.task.ENTRYPOINT_SYMBOL) orelse
        return error.MissingEntrypointSymbol;

    const vt = get_vtable();
    if (vt.abi_size != @sizeOf(sdk.task.OperatorVTable)) return error.AbiSizeMismatch;
    if (vt.state_mode != .stateless) return error.UnexpectedStateMode;

    var inst: ?*anyopaque = null;
    if (vt.init(.{}, &.{}, &inst) != .ok) return error.InitFailed;
    defer vt.deinit(inst.?);

    var sink = Sink{};
    const ctx = sdk.task.ActivationCtx{ .host_ptr = &sink, .emit_fn = Sink.emit };
    const items = [_]sdk.task.Item{ .{}, .{} };
    if (vt.on_input(inst.?, &ctx, 7, &items, items.len, @sizeOf(sdk.task.Item)) != .ok) {
        return error.OnInputFailed;
    }
    if (sink.emitted != 2 or sink.last_port != 7) return error.UnexpectedEmitResult;
}
