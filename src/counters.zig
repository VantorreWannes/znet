const std = @import("std");
const helpers = @import("helpers.zig");
const luts = @import("luts.zig");
const hashers = @import("hashers.zig");

pub fn ValueCounter(comptime Value: type, comptime Count: type, comptime Probability: type) type {
    if (!helpers.isUnsignedInteger(Value) or helpers.isZeroSizedInt(Value))
        @compileError("ValueCounter requires a non-zero-sized unsigned integer Value type, got: " ++ @typeName(Value));
    if (!helpers.isUnsignedInteger(Count) or helpers.isZeroSizedInt(Count))
        @compileError("ValueCounter requires a non-zero-sized unsigned integer Count type, got: " ++ @typeName(Count));
    if (!helpers.isFloat(Probability))
        @compileError("ValueCounter requires a float Probability type, got: " ++ @typeName(Probability));

    const Hash = usize;
    if (@bitSizeOf(Value) > @bitSizeOf(Hash))
        @compileError("ValueCounter requires Value to fit in usize, got: " ++ @typeName(Value));
    const ValueHasher = hashers.NumberHasher(Value, Hash, 0);
    const ValueCountMap = luts.HashValueMap(Hash, Count);

    return struct {
        const Self = @This();

        map: ValueCountMap,
        total: usize,

        pub inline fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .map = try ValueCountMap.init(allocator),
                .total = 0,
            };
        }

        pub inline fn items(self: *const Self) usize {
            return self.total;
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            self.map.deinit(allocator);
            self.* = undefined;
        }

        pub fn track(self: *Self, allocator: std.mem.Allocator, value: Value) !void {
            const hash = ValueHasher.hash(value);
            if (self.map.get(hash)) |count| {
                if (count == std.math.maxInt(Count)) return error.CountOverflow;
                try self.map.set(allocator, hash, count + 1);
            } else {
                try self.map.set(allocator, hash, 1);
            }
            self.total += 1;
        }

        pub fn valueCount(self: *const Self, value: Value) Count {
            const hash = ValueHasher.hash(value);
            return self.map.get(hash) orelse 0;
        }

        pub fn countProbability(self: *const Self, count: Count) Probability {
            const total = self.items();
            if (total == 0) return 0.0;
            const float_count = @as(Probability, @floatFromInt(count));
            const float_items = @as(Probability, @floatFromInt(total));
            return float_count / float_items;
        }

        pub fn weightedRandomValue(self: *const Self, allocator: std.mem.Allocator, random: std.Random, values: []const Value) !?Value {
            if (values.len == 0) return error.EmptyValues;
            const proportions = try allocator.alloc(Probability, values.len);
            defer allocator.free(proportions);
            var total: Probability = 0.0;
            for (values, proportions) |value, *proportion| {
                const weight: Probability = @floatFromInt(self.valueCount(value));
                proportion.* = weight;
                total += weight;
            }
            if (total == 0.0) return null;
            const index = random.weightedIndex(Probability, proportions);
            return values[index];
        }

        pub fn perplexity(self: *const Self, value: Value) Probability {
            const total = self.items();
            if (total == 0) return std.math.inf(Probability);
            const float_count = @as(Probability, @floatFromInt(self.valueCount(value))) + 1.0;
            const float_items = @as(Probability, @floatFromInt(total));
            const probability = @min(float_count / float_items, 1.0);
            return -@log(probability);
        }
    };
}

test "TokenIdEncoder init + deinit" {
    const allocator = std.testing.allocator;

    const Counter = ValueCounter(usize, usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);
}

test "TokenIdEncoder track + items" {
    const allocator = std.testing.allocator;

    const Counter = ValueCounter(usize, usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try std.testing.expectEqual(0, counter.items());
    try counter.track(allocator, 0);
    try std.testing.expectEqual(1, counter.items());
}

test "TokenIdEncoder idCount" {
    const allocator = std.testing.allocator;

    const Counter = ValueCounter(usize, usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try counter.track(allocator, 0);
    try counter.track(allocator, 0);
    try counter.track(allocator, 1);

    try std.testing.expectEqual(2, counter.valueCount(0));
    try std.testing.expectEqual(1, counter.valueCount(1));
    try std.testing.expectEqual(0, counter.valueCount(2));
}

test "TokenIdEncoder countProbability" {
    const allocator = std.testing.allocator;

    const Counter = ValueCounter(usize, usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try counter.track(allocator, 0);
    try counter.track(allocator, 0);
    try counter.track(allocator, 1);

    {
        const count = counter.valueCount(0);
        try std.testing.expectApproxEqRel(0.666, counter.countProbability(count), 0.01);
    }
    {
        const count = counter.valueCount(1);
        try std.testing.expectApproxEqRel(0.333, counter.countProbability(count), 0.01);
    }
    {
        const count = counter.valueCount(2);
        try std.testing.expectApproxEqRel(0.0, counter.countProbability(count), 0.01);
    }
}

test "TokenIdEncoder weightedValueSample" {
    const allocator = std.testing.allocator;

    const Counter = ValueCounter(usize, usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try counter.track(allocator, 0);
    try counter.track(allocator, 0);
    try counter.track(allocator, 1);

    var prng = std.Random.DefaultPrng.init(1);
    const random = prng.random();

    const values = [_]usize{ 0, 1 };

    {
        const value = try counter.weightedRandomValue(allocator, random, &values);
        try std.testing.expectEqual(0, value);
    }
    {
        const value = try counter.weightedRandomValue(allocator, random, &values);
        try std.testing.expectEqual(1, value);
    }
    {
        const value = try counter.weightedRandomValue(allocator, random, &values);
        try std.testing.expectEqual(0, value);
    }
}

test "TokenIdEncoder perplexity" {
    const allocator = std.testing.allocator;

    const Counter = ValueCounter(usize, usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try counter.track(allocator, 0);
    try counter.track(allocator, 0);
    try counter.track(allocator, 1);

    {
        const perplexity = counter.perplexity(0);
        try std.testing.expectApproxEqRel(0.0, perplexity, 0.01);
    }
    {
        const perplexity = counter.perplexity(1);
        try std.testing.expectApproxEqRel(0.40546507, perplexity, 0.01);
    }
    {
        const perplexity = counter.perplexity(2);
        try std.testing.expectApproxEqRel(1.0986123, perplexity, 0.01);
    }
}
