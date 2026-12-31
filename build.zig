const std = @import("std");

pub fn build(b: *std.Build) void {
    const cpu_target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Public library module
    const root_mod = b.addModule("znet", .{
        .root_source_file = b.path("src/root.zig"),
        .target = cpu_target,
        .optimize = optimize,
    });

    // Entry modules
    const main_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = cpu_target,
        .optimize = optimize,
        .imports = &.{.{ .name = "znet", .module = root_mod }},
    });

    // Artifacts
    const root_lib = b.addLibrary(.{
        .name = "znet",
        .linkage = .static,
        .root_module = root_mod,
    });

    const main_bin = b.addExecutable(.{
        .name = "znet",
        .root_module = main_mod,
    });

    const root_tests = b.addTest(.{
        .name = "root_tests",
        .root_module = root_mod,
    });

    // Install
    b.installArtifact(root_lib);
    b.installArtifact(main_bin);

    // Steps
    const run_cmd = b.addRunArtifact(main_bin);
    run_cmd.addPassthruArgs();
    run_cmd.step.dependOn(b.getInstallStep());
    b.step("run", "Run the app").dependOn(&run_cmd.step);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&b.addRunArtifact(root_tests).step);

    const docs_dir = b.addInstallDirectory(.{
        .source_dir = root_lib.getEmittedDocs(),
        .install_dir = .prefix,
        .install_subdir = "docs",
    });
    b.step("docs", "Install docs into zig-out/docs").dependOn(&docs_dir.step);
}
