// https://github.com/LIJI32/SameBoy/blob/master/Core/gb.h
const std = @import("std");
const c = @import("sameboy_model");

const GB_gameboy = opaque {};

extern fn GB_init(gb: *GB_gameboy, model: c.GB_model_t) callconv(.c) *GB_gameboy;

extern fn GB_load_boot_rom_from_buffer(gb: *GB_gameboy, buffer: [*]const u8, size: usize) callconv(.c) void;

extern fn GB_load_rom_from_buffer(gb: *GB_gameboy, buffer: [*]const u8, size: usize) callconv(.c) void;

/// Advances the emulator and returns elapsed ticks.
extern fn GB_run(gb: *GB_gameboy) callconv(.c) c_uint;

extern fn GB_alloc() callconv(.c) *GB_gameboy;
extern fn GB_dealloc(gb: *GB_gameboy) callconv(.c) void;

extern fn GB_set_rendering_disabled(
    gb: *GB_gameboy,
    disabled: bool,
) callconv(.c) void;

pub const Model = enum(c.GB_model_t) {
    dmg_b = c.GB_MODEL_DMG_B,
};

/// The fields follow the order of SameBoy's `GB_registers_t`.
pub const Registers = extern struct { af: u16, bc: u16, de: u16, hl: u16, sp: u16, pc: u16 };

extern fn GB_get_registers(gb: *GB_gameboy) callconv(.c) *Registers;

/// Reads a byte without the side effects of a CPU read.
extern fn GB_safe_read_memory(gb: *GB_gameboy, addr: u16) callconv(.c) u8;

/// The keys follow the order of SameBoy's `GB_key_t`.
pub const Key = enum(c_uint) { right, left, up, down, a, b, select, start };

extern fn GB_set_key_state(gb: *GB_gameboy, key: Key, pressed: bool) callconv(.c) void;

extern fn GB_set_emulate_joypad_bouncing(gb: *GB_gameboy, emulate: bool) callconv(.c) void;

/// The sound channels follow the order of SameBoy's `GB_channel_t`.
pub const Channel = enum(c_uint) { pulse_1, pulse_2, wave, noise };

/// Returns the 11 bits that set the pitch of a pulse or wave channel.
extern fn GB_get_channel_period(gb: *GB_gameboy, channel: Channel) callconv(.c) u16;

/// The second argument is the vblank type, which no callback here reads.
const Vblank = *const fn (*GB_gameboy, c_uint) callconv(.c) void;

/// SameBoy calls `callback` at the start of every vertical blank, even with rendering disabled.
extern fn GB_set_vblank_callback(gb: *GB_gameboy, callback: ?Vblank) callconv(.c) void;

/// SameBoy calls `callback` to turn a color into the 32 bits that it stores in a pixel.
const RgbEncode = *const fn (*GB_gameboy, r: u8, g: u8, b: u8) callconv(.c) Rgba8;

extern fn GB_set_rgb_encode_callback(gb: *GB_gameboy, callback: ?RgbEncode) callconv(.c) void;

/// SameBoy draws every line into `output`, which holds one pixel per screen dot.
extern fn GB_set_pixels_output(gb: *GB_gameboy, output: [*]Rgba8) callconv(.c) void;

/// A color with four channels of 8 bits each. The console has no alpha, so every color is opaque.
///
/// The fields fill the number from the low bits up. On a little-endian machine, the bytes in memory
/// are red, green, blue and alpha, the order that an HTML canvas reads.
///
/// It is packed because SameBoy's C code handles a pixel as a `uint32_t`.
/// C may return an `extern struct` in another way than a number, and WebAssembly does.
pub const Rgba8 = packed struct(u32) { r: u8, g: u8, b: u8, a: u8 = 0xFF };

/// The picture that the emulator draws.
pub const Screen = struct {
    pub const width = 160;
    pub const height = 144;

    /// The rows run from top to bottom. The screen is black until the emulator draws.
    pixels: [height][width]Rgba8 = @splat(@splat(.{ .r = 0, .g = 0, .b = 0 })),
};

/// Counts the frames that the emulator has finished.
pub const FrameCounter = struct { frame_count: u64 = 0 };

pub const Gb = struct {
    gb: *GB_gameboy,

    pub fn init(model: Model) Gb {
        const gb = GB_init(GB_alloc(), @backingInt(model));
        GB_set_rendering_disabled(gb, true);
        GB_set_emulate_joypad_bouncing(gb, false);
        return .{
            .gb = gb,
        };
    }

    pub fn loadBootRom(self: *Gb, data: []const u8) void {
        GB_load_boot_rom_from_buffer(self.gb, data.ptr, data.len);
    }

    pub fn loadRom(self: *Gb, data: []const u8) void {
        GB_load_rom_from_buffer(self.gb, data.ptr, data.len);
    }

    pub fn deinit(self: *Gb) void {
        GB_dealloc(self.gb);
    }

    pub fn run(self: *Gb) u64 {
        return GB_run(self.gb);
    }

    pub fn attachSerialCapture(self: *Gb, capture: *SerialCapture) void {
        GB_set_user_data(self.gb, capture);
        GB_set_serial_transfer_bit_start_callback(self.gb, serialBitStart);
        GB_set_serial_transfer_bit_end_callback(self.gb, serialBitEnd);
    }

    /// The registers change with every `run`, but the pointer stays valid.
    pub fn getRegisters(self: *Gb) *const Registers {
        return GB_get_registers(self.gb);
    }

    /// Reads the byte at `addr` without side effects.
    pub fn readMemory(self: *Gb, addr: u16) u8 {
        return GB_safe_read_memory(self.gb, addr);
    }

    /// Reads the word at `addr`, low byte first, without side effects.
    pub fn readWord(self: *Gb, addr: u16) u16 {
        const low: u16 = self.readMemory(addr);
        const high: u16 = self.readMemory(addr +% 1);
        return high << 8 | low;
    }

    /// Returns the pitch setting that a pulse or wave channel plays, which the CPU can't read back.
    pub fn getPitchSetting(self: *Gb, channel: Channel) u16 {
        return GB_get_channel_period(self.gb, channel);
    }

    /// The key stays pressed or released until the next call.
    pub fn setKeyPressed(self: *Gb, key: Key, pressed: bool) void {
        GB_set_key_state(self.gb, key, pressed);
    }

    /// Adds 1 to `counter.frame_count` at the start of every vertical blank.
    /// The counter takes the same user-data slot as `attachSerialCapture`, so attach one or the other.
    pub fn attachFrameCounter(self: *Gb, counter: *FrameCounter) void {
        GB_set_user_data(self.gb, counter);
        GB_set_vblank_callback(self.gb, countFrame);
    }

    /// Draws every frame into `screen` from now on. Without a screen the emulator skips the drawing.
    pub fn attachScreen(self: *Gb, screen: *Screen) void {
        GB_set_pixels_output(self.gb, &screen.pixels[0]);
        GB_set_rgb_encode_callback(self.gb, encodeRgba8);
        GB_set_rendering_disabled(self.gb, false);
    }
};

/// SameBoy calls this once for each shade when `attachScreen` runs, then copies the results into the pixels.
fn encodeRgba8(_: *GB_gameboy, r: u8, g: u8, b: u8) callconv(.c) Rgba8 {
    return .{ .r = r, .g = g, .b = b };
}

/// SameBoy calls this at the start of every vertical blank.
fn countFrame(raw_gb: *GB_gameboy, _: c_uint) callconv(.c) void {
    const counter: *FrameCounter = @ptrCast(@alignCast(GB_get_user_data(raw_gb).?));
    counter.frame_count += 1;
}

pub const SerialCapture = struct {
    byte: u8 = 0,
    completed_bits: u8 = 0,

    pub fn takeByte(self: *SerialCapture) ?u8 {
        if (self.completed_bits < 8) {
            return null;
        }
        const byte = self.byte;
        self.byte = 0;
        self.completed_bits = 0;
        return byte;
    }
};

const SerialStart = *const fn (*GB_gameboy, bool) callconv(.c) void;
const SerialEnd = *const fn (*GB_gameboy) callconv(.c) bool;

/// Sets the callback for when a serial transfer bit starts.
extern fn GB_set_serial_transfer_bit_start_callback(gb: *GB_gameboy, callback: ?SerialStart) callconv(.c) void;

/// Sets the callback for when a serial transfer bit ends.
extern fn GB_set_serial_transfer_bit_end_callback(gb: *GB_gameboy, callback: ?SerialEnd) callconv(.c) void;

/// Stores a pointer on the emulator instance.
extern fn GB_set_user_data(gb: *GB_gameboy, data: ?*anyopaque) callconv(.c) void;

/// Retrieves the pointer previously stored on the emulator instance.
extern fn GB_get_user_data(gb: *GB_gameboy) callconv(.c) ?*anyopaque;

/// This callback presents an outgoing bit.
fn serialBitStart(raw_gb: *GB_gameboy, bit: bool) callconv(.c) void {
    const capture: *SerialCapture = @ptrCast(@alignCast(GB_get_user_data(raw_gb).?));
    if (capture.completed_bits < 8) {
        capture.byte = (capture.byte << 1) | @as(u8, @intFromBool(bit));
    }
}

/// This callback marks the completion of a bit transferred.
/// Returns an incoming serial bit to the GB, idle high signal.
fn serialBitEnd(raw_gb: *GB_gameboy) callconv(.c) bool {
    const capture: *SerialCapture = @ptrCast(@alignCast(GB_get_user_data(raw_gb).?));
    if (capture.completed_bits < 8) {
        capture.completed_bits += 1;
    }
    return true;
}

test "SameBoy creates and frees a DGM instance" {
    var gb = Gb.init(.dmg_b);
    defer gb.deinit();
}

test "the boot ROM sets the stack pointer first" {
    var gb = Gb.init(.dmg_b);
    defer gb.deinit();
    gb.loadBootRom(@embedFile("dmg_boot.bin"));

    // The first instruction is `ld sp, $FFFE`, three bytes long.
    try std.testing.expectEqual(0x31, gb.readMemory(0x0000));
    try std.testing.expectEqual(0xFFFE, gb.readWord(0x0001));
    _ = gb.run();
    try std.testing.expectEqual(0xFFFE, gb.getRegisters().sp);
    try std.testing.expectEqual(0x0003, gb.getRegisters().pc);
}

test "a frame lasts 140448 ticks" {
    var gb = Gb.init(.dmg_b);
    defer gb.deinit();
    gb.loadBootRom(@embedFile("dmg_boot.bin"));
    var counter: FrameCounter = .{};
    gb.attachFrameCounter(&counter);

    // The tick limits end the loops when the counter never counts.
    var ticks: u64 = 0;
    while (counter.frame_count < 10 and ticks < 20 * 140448) ticks += gb.run();
    const start = ticks;
    while (counter.frame_count < 20 and ticks < 40 * 140448) ticks += gb.run();

    // Ten frames, give or take one instruction at each end.
    try std.testing.expectApproxEqAbs(10.0 * 140448.0, @as(f64, @floatFromInt(ticks - start)), 48.0);
}

test "the screen shows the logo of the ROM in black on white" {
    // The game starts at 0x0100 and jumps to itself. Its logo is one black bar.
    var rom: [0x8000]u8 = @splat(0);
    rom[0x0100..0x0102].* = .{ 0x18, 0xFE };
    @memset(rom[0x0104..0x0134], 0xFF);

    var gb = Gb.init(.dmg_b);
    defer gb.deinit();
    gb.loadBootRom(@embedFile("dmg_boot.bin"));
    gb.loadRom(&rom);
    var screen: Screen = .{};
    gb.attachScreen(&screen);

    // The boot ROM scrolls the logo to the middle of the screen, and the game leaves it there.
    var ticks: u64 = 0;
    while (ticks < 400 * 140448) ticks += gb.run();

    const white: Rgba8 = .{ .r = 0xFF, .g = 0xFF, .b = 0xFF };
    const black: Rgba8 = .{ .r = 0, .g = 0, .b = 0 };
    try std.testing.expectEqual(white, screen.pixels[0][0]);
    try std.testing.expectEqual(black, screen.pixels[Screen.height / 2][Screen.width / 2]);
}

test "the bytes of a color are red, green, blue and alpha" {
    const orange: Rgba8 = .{ .r = 0xFF, .g = 0x80, .b = 0x00 };
    try std.testing.expectEqualSlices(u8, &.{ 0xFF, 0x80, 0x00, 0xFF }, std.mem.asBytes(&orange));
}
