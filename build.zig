const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const sameboy_dep = b.dependency("sameboy", .{});

    // The core emulates every tick, so it stays fast in a debug build too.
    const core = b.addLibrary(.{
        .name = "sameboy-core",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = target,
            .optimize = .ReleaseFast,
            .link_libc = true,
        }),
    });
    core.root_module.addCSourceFiles(.{
        .root = sameboy_dep.path("Core"),
        .files = &.{
            "apu.c",
            "camera.c",
            "display.c",
            "gb.c",
            "joypad.c",
            "mbc.c",
            "memory.c",
            "printer.c",
            "random.c",
            "rumble.c",
            "save_state.c",
            "sgb.c",
            "sm83_cpu.c",
            "timing.c",
            "workboy.c",
        },
        .flags = &.{
            "-std=gnu11",
            "-D_GNU_SOURCE",
            "-DGB_INTERNAL",
            "-DGB_VERSION=\"1.0.3\"",
            "-DGB_DISABLE_DEBUGGER",
            "-DGB_DISABLE_REWIND",
            "-DGB_DISABLE_CHEATS",
            "-DGB_DISABLE_CHEAT_SEARCH",
            "-DGB_DISABLE_TIMEKEEPING",
        },
    });

    const models = b.addTranslateC(.{
        .root_source_file = sameboy_dep.path("Core/model.h"),
        .target = target,
        .optimize = .Debug,
    });

    const module = b.addModule("zsameboy", .{
        .root_source_file = b.path("src/zsameboy.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    module.linkLibrary(core);
    module.linkSystemLibrary("m", .{});
    module.addImport("sameboy_model", models.createModule());

    const tests = b.addTest(.{ .root_module = module });
    b.step("test", "Run tests").dependOn(&b.addRunArtifact(tests).step);
}
