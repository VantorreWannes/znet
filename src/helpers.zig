const std = @import("std");

pub fn isFloat(comptime Type: type) bool {
    const info = @typeInfo(Type);
    return info == .float;
}

test isFloat {
    try std.testing.expect(isFloat(f16));
    try std.testing.expect(isFloat(f32));
    try std.testing.expect(isFloat(f64));
    try std.testing.expect(isFloat(f128));
}

pub fn isSupportedFloat(comptime Type: type) bool {
    if (!isFloat(Type)) return false;
    const size = @bitSizeOf(Type);
    return size == 32 or size == 64;
}

test isSupportedFloat {
    try std.testing.expect(!isSupportedFloat(f16));
    try std.testing.expect(isSupportedFloat(f32));
    try std.testing.expect(isSupportedFloat(f64));
    try std.testing.expect(!isSupportedFloat(f128));
    try std.testing.expect(!isSupportedFloat(u32));
    try std.testing.expect(!isSupportedFloat(i64));
}

pub fn isUnsignedInteger(comptime Type: type) bool {
    const info = @typeInfo(Type);
    return info == .int and info.int.signedness == .unsigned;
}

test isUnsignedInteger {
    try std.testing.expect(isUnsignedInteger(usize));
    try std.testing.expect(isUnsignedInteger(u1));
    try std.testing.expect(isUnsignedInteger(u8));
    try std.testing.expect(isUnsignedInteger(u64));
    try std.testing.expect(isUnsignedInteger(u0));
}

pub fn isZeroSizedInt(comptime Value: type) bool {
    return @bitSizeOf(Value) == 0;
}

test isZeroSizedInt {
    try std.testing.expect(!isZeroSizedInt(usize));
    try std.testing.expect(!isZeroSizedInt(u1));
    try std.testing.expect(!isZeroSizedInt(u8));
    try std.testing.expect(!isZeroSizedInt(u64));
    try std.testing.expect(isZeroSizedInt(u0));
}
