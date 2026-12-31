const std = @import("std");
const helpers = @import("helpers.zig");
const luts = @import("luts.zig");
const hashers = @import("hashers.zig");

pub fn ValueCounter(comptime Value: type, comptime Count: type) type {
    if (!helpers.isUnsignedInteger(Value) or helpers.isZeroSizedInt(Value))
        @compileError("ValueCounter requires a non-zero-sized unsigned integer Value type, got: " ++ @typeName(Value));
    if (!helpers.isUnsignedInteger(Count) or helpers.isZeroSizedInt(Count))
        @compileError("ValueCounter requires a non-zero-sized unsigned integer Count type, got: " ++ @typeName(Count));

    const Hash = usize;
    const ValueHasher = hashers.NumberHasher(Value, Hash, 0);
    const ValueCountMap = luts.HashValueMap(Hash, Count);

    return struct {
        const Self = @This();

        map: ValueCountMap,

        pub inline fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .map = try ValueCountMap.init(allocator),
            };
        }

        pub inline fn len(self: *const Self) usize {
            return self.map.count;
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) !Self {
            self.map.deinit(allocator);
            self.* = undefined;
        }

        pub fn add(self: *Self, allocator: std.mem.Allocator, value: Value) !void {
            const hash = ValueHasher.hash(value);
            if (self.map.get(hash)) |current| try self.map.set(allocator, hash, current + 1);
            try self.map.set(allocator, hash, 1);
        }

        pub fn idCount(self: *const Self, value: Value) Count {
            const hash = ValueHasher.hash(value);
            return self.map.get(hash) orelse 0;
        }

        pub fn countProbability(self: *const Self, count: Count) f64 {
            return if (self.len() > 0) @as(f64, @floatFromInt(count)) / self.len() else 0.0;
        }

        pub fn probabilityNegativeLog(probability: f64) Count {
            return -@log(probability + 1);
        }

        pub fn allNegativeLogProbabilities(self: *const Self, allocator: std.mem.Allocator) []f64 {
            const negative_log_probabilities = try std.ArrayList(Value).initCapacity(allocator, self.map.count);
            errdefer negative_log_probabilities.deinit(allocator);
            for (self.map.keys, self.map.data) |maybe_key, count| {
                if (maybe_key) {
                    const probability = self.countProbability(count);
                    const negative_log_probability = probabilityNegativeLog(probability);
                    try negative_log_probabilities.append(allocator, negative_log_probability);
                }
            }
            return try negative_log_probabilities.toOwnedSlice(allocator);
        }
    };
}
