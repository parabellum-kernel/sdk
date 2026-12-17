const std = @import("std");

/// Options for registering an in-process (L0) Zig module linked against `parabellum_sdk`.
pub const ModuleOptions = struct {
    name: []const u8,
    root_source_file: std.Build.LazyPath,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    link_libc: bool = false,
};

/// Options for building a Parabellum plugin artifact (L1 `.so`/`.dylib`, static `.a`, or L2 `.wasm`).
pub const PluginOptions = struct {
    name: []const u8,
    root_source_file: std.Build.LazyPath,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    linkage: std.builtin.LinkMode = .dynamic,
    link_libc: bool = true,
};

fn resolveSdkModule(
    b: *std.Build,
    sdk_dep: *std.Build.Dependency,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
) *std.Build.Module {
    const dep_mod = sdk_dep.module("parabellum_sdk");
    if (dep_mod.resolved_target) |rt| {
        if (rt.result.cpu.arch == target.result.cpu.arch and
            rt.result.os.tag == target.result.os.tag and
            rt.result.abi == target.result.abi)
        {
            return dep_mod;
        }
    }
    return b.createModule(.{
        .root_source_file = sdk_dep.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
}

fn addModuleWithSdk(b: *std.Build, sdk_mod: *std.Build.Module, opts: ModuleOptions) *std.Build.Module {
    const mod = b.addModule(opts.name, .{
        .root_source_file = opts.root_source_file,
        .target = opts.target,
        .optimize = opts.optimize,
        .link_libc = opts.link_libc,
    });
    mod.addImport("parabellum_sdk", sdk_mod);
    return mod;
}

fn buildPluginArtifact(
    b: *std.Build,
    sdk_mod: *std.Build.Module,
    opts: PluginOptions,
    lib_name: []const u8,
    dynamic_manifest_symbol: []const u8,
    static_manifest_symbol: []const u8,
) *std.Build.Step.Compile {
    const is_wasm = opts.target.result.cpu.arch.isWasm();
    const is_static = opts.linkage == .static and !is_wasm;
    const link_libc = if (is_wasm and opts.target.result.os.tag == .freestanding) false else opts.link_libc;

    const mod = b.createModule(.{
        .root_source_file = opts.root_source_file,
        .target = opts.target,
        .optimize = opts.optimize,
        .link_libc = link_libc,
    });
    mod.addImport("parabellum_sdk", sdk_mod);

    const po = b.addOptions();
    po.addOption(bool, "static_archive", is_static);
    po.addOption(bool, "is_wasm", is_wasm);
    po.addOption([]const u8, "task_symbol", if (is_static) b.fmt("pb_task_{s}_vtable", .{opts.name}) else "pb_task_vtable");
    po.addOption([]const u8, "manifest_symbol", if (is_static) static_manifest_symbol else dynamic_manifest_symbol);
    mod.addOptions("plugin_options", po);

    if (is_wasm) {
        const exe = b.addExecutable(.{
            .name = lib_name,
            .root_module = mod,
        });
        exe.entry = .disabled;
        exe.rdynamic = true;
        return exe;
    }

    const lib = b.addLibrary(.{
        .linkage = opts.linkage,
        .name = lib_name,
        .root_module = mod,
    });
    if (is_static) {
        lib.bundle_compiler_rt = false;
    }
    return lib;
}

/// Registers an in-process (L0) Zig module that automatically imports `parabellum_sdk`.
pub fn addModule(b: *std.Build, sdk_dep: *std.Build.Dependency, opts: ModuleOptions) *std.Build.Module {
    return addModuleWithSdk(b, resolveSdkModule(b, sdk_dep, opts.target, opts.optimize), opts);
}

/// Builds a Task plugin against `parabellum_sdk`:
/// - Native `.dynamic` (default): L1 shared library (`lib<name>.so`/`.dylib`) exporting `pb_task_vtable`.
/// - Native `.static`: static archive (`lib<name>.a`) exporting `pb_task_<name>_vtable` via `plugin_options.task_symbol`.
/// - WebAssembly target (`wasm32`/`wasm64`): L2 reactor module (`<name>.wasm`) with `entry = .disabled` and `rdynamic = true`.
pub fn addTaskPlugin(b: *std.Build, sdk_dep: *std.Build.Dependency, opts: PluginOptions) *std.Build.Step.Compile {
    return buildPluginArtifact(
        b,
        resolveSdkModule(b, sdk_dep, opts.target, opts.optimize),
        opts,
        opts.name,
        "parabellum_module_manifest",
        b.fmt("parabellum_module_{s}_manifest", .{opts.name}),
    );
}

/// Builds a Datasource Driver plugin (`libdriver_<name>.so` or `.a`) against `parabellum_sdk`.
pub fn addDriverPlugin(b: *std.Build, sdk_dep: *std.Build.Dependency, opts: PluginOptions) *std.Build.Step.Compile {
    return buildPluginArtifact(
        b,
        resolveSdkModule(b, sdk_dep, opts.target, opts.optimize),
        opts,
        b.fmt("driver_{s}", .{opts.name}),
        "parabellum_driver_manifest",
        b.fmt("parabellum_driver_{s}_manifest", .{opts.name}),
    );
}

/// Builds a Kernel Extension plugin (`libext_<name>.so` or `.a`) against `parabellum_sdk`.
pub fn addExtensionPlugin(b: *std.Build, sdk_dep: *std.Build.Dependency, opts: PluginOptions) *std.Build.Step.Compile {
    return buildPluginArtifact(
        b,
        resolveSdkModule(b, sdk_dep, opts.target, opts.optimize),
        opts,
        b.fmt("ext_{s}", .{opts.name}),
        "parabellum_extension_manifest",
        b.fmt("parabellum_extension_{s}_manifest", .{opts.name}),
    );
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const sdk_mod = b.addModule("parabellum_sdk", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    const unit_tests = b.addTest(.{
        .root_module = sdk_mod,
    });

    const run_unit_tests = b.addRunArtifact(unit_tests);
    const test_step = b.step("test", "Run parabellum_sdk unit and plugin build tests");
    test_step.dependOn(&run_unit_tests.step);

    // Verify L1 dynamic (.so), static (.a), and L2 wasm task plugin builds + dlopen entrypoint lookup.
    const echo_so = buildPluginArtifact(
        b,
        sdk_mod,
        .{
            .name = "echo_task",
            .root_source_file = b.path("tests/echo_task_plugin.zig"),
            .target = target,
            .optimize = optimize,
            .linkage = .dynamic,
            .link_libc = false,
        },
        "echo_task",
        "parabellum_module_manifest",
        "parabellum_module_echo_task_manifest",
    );
    const echo_a = buildPluginArtifact(
        b,
        sdk_mod,
        .{
            .name = "echo_task",
            .root_source_file = b.path("tests/echo_task_plugin.zig"),
            .target = target,
            .optimize = optimize,
            .linkage = .static,
            .link_libc = false,
        },
        "echo_task",
        "parabellum_module_manifest",
        "parabellum_module_echo_task_manifest",
    );
    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .freestanding,
    });
    const wasm_sdk_mod = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = wasm_target,
        .optimize = .ReleaseSmall,
    });
    const echo_wasm = buildPluginArtifact(
        b,
        wasm_sdk_mod,
        .{
            .name = "echo_task",
            .root_source_file = b.path("tests/echo_task_plugin.zig"),
            .target = wasm_target,
            .optimize = .ReleaseSmall,
        },
        "echo_task",
        "parabellum_module_manifest",
        "parabellum_module_echo_task_manifest",
    );

    test_step.dependOn(&echo_a.step);
    test_step.dependOn(&echo_wasm.step);

    const dlopen_mod = b.createModule(.{
        .root_source_file = b.path("tests/dlopen_task_test.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    dlopen_mod.addImport("parabellum_sdk", sdk_mod);
    const dlopen_exe = b.addExecutable(.{
        .name = "dlopen_task_test",
        .root_module = dlopen_mod,
    });
    const run_dlopen = b.addRunArtifact(dlopen_exe);
    run_dlopen.addArtifactArg(echo_so);
    test_step.dependOn(&run_dlopen.step);
}
