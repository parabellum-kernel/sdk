const sdk = @import("parabellum_sdk");
const plugin_options = @import("plugin_options");

pub fn echo(ctx: *const sdk.task.ActivationCtx, port_id: sdk.task.PortId, item: *const sdk.task.Item) sdk.task.ErrorCode {
    return ctx.emit(port_id, item);
}

comptime {
    sdk.task.exportStatelessTaskAs(plugin_options.task_symbol, echo);
}
