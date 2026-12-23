# zsameboy

Zig bindings for the core of [SameBoy](https://github.com/LIJI32/SameBoy), a Game Boy emulator.

## Use

Add the package to `build.zig.zon`:

```sh
zig fetch --save git+https://github.com/Fahien/zsameboy
```

Import its module in `build.zig`:

```zig
const zsameboy = b.dependency("zsameboy", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("sameboy", zsameboy.module("zsameboy"));
```

Run a game for one second:

```zig
const sameboy = @import("sameboy");

pub fn main() void {
    var gb = sameboy.Gb.init(.dmg_b);
    defer gb.deinit();
    gb.loadBootRom(@embedFile("dmg_boot.bin"));
    gb.loadRom(@embedFile("game.gb"));

    var counter: sameboy.FrameCounter = .{};
    gb.attachFrameCounter(&counter);
    while (counter.frame_count < 60) _ = gb.run();
}
```

`src/dmg_boot.bin` is SameBoy's own boot ROM for the original Game Boy.
For WebAssembly, pick the target `wasm32-wasi`, because the core needs a libc.

## Test

`zig build test` runs the tests.

## License

MIT, see [LICENSE](LICENSE). SameBoy and its boot ROM have [their own license](src/SameBoy-LICENSE).
