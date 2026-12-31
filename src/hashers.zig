const std = @import("std");
const helpers = @import("helpers.zig");

pub fn NumberHasher(comptime Data: type, comptime Hash: type, comptime seed: Data) type {
    if (!helpers.isUnsignedInteger(Data) or helpers.isZeroSizedInt(Data))
        @compileError("NumberHasher requires a non-zero-sized unsigned integer Data type, got: " ++ @typeName(Data));
    if (!helpers.isUnsignedInteger(Hash) or helpers.isZeroSizedInt(Hash))
        @compileError("NumberHasher requires a non-zero-sized unsigned integer Hash type, got: " ++ @typeName(Hash));

    const hash_size = @bitSizeOf(Hash);
    const data_size = @bitSizeOf(Data);
    const Work = if (hash_size > data_size) Hash else Data;
    const work_size = @bitSizeOf(Work);

    return struct {
        const CONSTANT: Work = @intCast(fibonacciConstant(work_size));
        const SEED: Work = @intCast(seed);

        const MULTIPLIER = (CONSTANT ^ SEED) | 1;
        const SHIFT = work_size - hash_size;

        pub inline fn hash(data: Data) Hash {
            return @truncate((@as(Work, data) *% MULTIPLIER) >> SHIFT);
        }

        fn fibonacciConstant(comptime bits: comptime_int) comptime_int {
            const target: comptime_int = 5 << (2 * (bits - 1));
            var x: comptime_int = @as(comptime_int, 1) << (bits + 1);
            while (true) {
                const next = (x + target / x) >> 1;
                if (next >= x) break;
                x = next;
            }
            return (x - (@as(comptime_int, 1) << (bits - 1))) | 1;
        }
    };
}

test NumberHasher {
    {
        const Hasher = NumberHasher(u32, u64, 0);
        try std.testing.expectEqual(0, Hasher.hash(0));
        try std.testing.expectEqual(11400714819323198485, Hasher.hash(1));
    }
    {
        const Hasher = NumberHasher(u64, u32, 0);
        try std.testing.expectEqual(0, Hasher.hash(0));
        try std.testing.expectEqual(2654435769, Hasher.hash(1));
    }
}
