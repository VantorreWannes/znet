const std = @import("std");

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