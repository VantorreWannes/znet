const std = @import("std");
const helpers = @import("helpers.zig");
const luts = @import("luts.zig");
const hashers = @import("hashers.zig");

pub fn CountCounter(comptime Value: type, comptime Count: type) type {
    if (!helpers.isUnsignedInteger(Value) or helpers.isZeroSizedInt(Value))
        @compileError("CountCounter requires a non-zero-sized unsigned integer Value type, got: " ++ @typeName(Value));
    if (!helpers.isUnsignedInteger(Count) or helpers.isZeroSizedInt(Count))
        @compileError("CountCounter requires a non-zero-sized unsigned integer Count type, got: " ++ @typeName(Count));

    const Hash = usize;
    const ValueHasher = hashers.NumberHasher(Value, Hash, 0);
    const ValueCountMap = luts.HashValueMap(Hash, Count);

    return struct {
        const Self = @This();

        map: ValueCountMap,
        items: usize,

        pub inline fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .map = try ValueCountMap.init(allocator),
                .items = 0,
            };
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            self.map.deinit(allocator);
            self.* = undefined;
        }

        pub fn add(self: *Self, allocator: std.mem.Allocator, value: Value) !void {
            const hash = ValueHasher.hash(value);
            if (self.map.get(hash)) |current_count| {
                try self.map.set(allocator, hash, current_count +| 1);
            } else try self.map.set(allocator, hash, 1);
            self.items += 1;
        }

        pub fn count(self: *const Self, value: Value) Count {
            const hash = ValueHasher.hash(value);
            return self.map.get(hash) orelse 0;
        }

        pub fn weightedSample(self: *const Self, random: std.Random, values: []const Value) ?Value {
            var selected: ?Value = null;
            var total_weight: Count = 0;
            for (values) |value| {
                const weight = self.count(value);
                if (weight <= 0) continue;
                total_weight += weight;
                const score = random.uintLessThan(Count, total_weight);
                if (score < weight) selected = value;
            }
            return selected;
        }

        pub fn surprisal(self: *const Self, comptime Surprisal: type, value: Value) Surprisal {
            comptime if (!helpers.isFloat(Surprisal)) @compileError("CountCounter requires a float Surprisal type, got: " ++ @typeName(Surprisal));
            if (self.items == 0) return std.math.inf(Surprisal);
            const value_count: Surprisal = @floatFromInt(self.count(value));
            const items: Surprisal = @floatFromInt(self.items);
            const probability = (value_count + 1) / (items + 1);
            return -@log(probability);
        }
    };
}

test "CountCounter init + deinit" {
    const allocator = std.testing.allocator;

    const Counter = CountCounter(usize, usize);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);
}

test "CountCounter add + count" {
    const allocator = std.testing.allocator;

    const Counter = CountCounter(usize, usize);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try std.testing.expectEqual(0, counter.count(0));
    try counter.add(allocator, 0);
    try std.testing.expectEqual(1, counter.count(0));
}

test "CountCounter weightedSample" {
    const allocator = std.testing.allocator;

    const Counter = CountCounter(usize, usize);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try counter.add(allocator, 0);
    try counter.add(allocator, 0);
    try counter.add(allocator, 1);

    var prng = std.Random.DefaultPrng.init(2);
    const random = prng.random();

    {
        const sample = counter.weightedSample(random, &[_]usize{ 0, 1 });
        try std.testing.expectEqual(0, sample);
    }
    {
        const sample = counter.weightedSample(random, &[_]usize{ 0, 1 });
        try std.testing.expectEqual(1, sample);
    }
    {
        const sample = counter.weightedSample(random, &[_]usize{ 0, 1 });
        try std.testing.expectEqual(0, sample);
    }
}
test "CountCounter surprisal" {
    const allocator = std.testing.allocator;

    const Counter = CountCounter(usize, usize);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try std.testing.expectEqual(std.math.inf(f32), counter.surprisal(f32, 0));

    try counter.add(allocator, 0);
    try std.testing.expectApproxEqAbs(0.0, counter.surprisal(f32, 0), 0.001);
    try std.testing.expectApproxEqAbs(0.6931472, counter.surprisal(f32, 1), 0.001);

    try counter.add(allocator, 1);
    try std.testing.expectApproxEqAbs(0.405465, counter.surprisal(f32, 0), 0.001);
    try std.testing.expectApproxEqAbs(1.098612, counter.surprisal(f32, 2), 0.001);
}

pub fn AverageCounter(comptime Value: type, comptime Average: type) type {
    if (!helpers.isUnsignedInteger(Value) or helpers.isZeroSizedInt(Value))
        @compileError("AverageCounter requires a non-zero-sized unsigned integer Value type, got: " ++ @typeName(Value));
    if (!helpers.isFloat(Average))
        @compileError("AverageCounter requires a float Average type, got: " ++ @typeName(Average));

    const Hash = usize;
    const ValueHasher = hashers.NumberHasher(Value, Hash, 0);
    const ValueAverageMap = luts.HashValueMap(Hash, Average);

    return struct {
        const Self = @This();

        map: ValueAverageMap,
        items: Average,

        pub inline fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .map = try ValueAverageMap.init(allocator),
                .items = 0.0,
            };
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            self.map.deinit(allocator);
            self.* = undefined;
        }

        pub fn add(self: *Self, allocator: std.mem.Allocator, value: Value) !void {
            const hash = ValueHasher.hash(value);
            const next_items = self.items + 1.0;
            const scale = self.items / next_items;
            for (self.map.keys, self.map.data) |maybe_key, *average_slot| {
                if (maybe_key) |key| {
                    if (key == hash) {
                        average_slot.* = (average_slot.* * next_items) / next_items;
                    } else {
                        average_slot.* = average_slot.* * scale;
                    }
                }
            }
            if (!self.map.contains(hash)) try self.map.set(allocator, hash, 1.0 / next_items);
            self.items += 1.0;
        }

        pub fn average(self: *const Self, value: Value) Average {
            const hash = ValueHasher.hash(value);
            return self.map.get(hash) orelse 0.0;
        }

        pub fn weightedSample(self: *const Self, random: std.Random, values: []const Value) ?Value {
            var selected: ?Value = null;
            var total_weight: Average = 0.0;
            for (values) |value| {
                const weight = self.average(value);
                if (weight <= 0.0) continue;
                total_weight += weight;
                const random_float = random.float(Average);
                const score = random_float * total_weight;
                if (score < weight) selected = value;
            }
            return selected;
        }

        pub fn surprisal(self: *const Self, comptime Surprisal: type, value: Value) Surprisal {
            comptime if (!helpers.isFloat(Surprisal)) @compileError("AverageCounter requires a float Surprisal type, got: " ++ @typeName(Surprisal));
            if (self.items == 0.0) return std.math.inf(Surprisal);
            const probability: Surprisal = @floatCast(self.average(value));
            const items: Surprisal = @floatCast(self.items);
            const smoothed = (probability * items + 1.0) / (items + 1.0);
            return -@log(smoothed);
        }
    };
}

test "AverageCounter init + deinit" {
    const allocator = std.testing.allocator;

    const Counter = AverageCounter(usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);
}

test "AverageCounter add + count" {
    const allocator = std.testing.allocator;

    const Counter = AverageCounter(usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try std.testing.expectEqual(0.0, counter.average(0));

    try counter.add(allocator, 0);
    try std.testing.expectEqual(1.0, counter.average(0));

    try counter.add(allocator, 1);
    try std.testing.expectEqual(0.5, counter.average(0));
    try std.testing.expectEqual(0.5, counter.average(1));
}

test "AverageCounter weightedSample" {
    const allocator = std.testing.allocator;

    const Counter = AverageCounter(usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try counter.add(allocator, 0);
    try counter.add(allocator, 0);
    try counter.add(allocator, 1);

    var prng = std.Random.DefaultPrng.init(2);
    const random = prng.random();

    {
        const sample = counter.weightedSample(random, &[_]usize{ 0, 1 });
        try std.testing.expectEqual(0, sample);
    }
    {
        const sample = counter.weightedSample(random, &[_]usize{ 0, 1 });
        try std.testing.expectEqual(1, sample);
    }
    {
        const sample = counter.weightedSample(random, &[_]usize{ 0, 1 });
        try std.testing.expectEqual(0, sample);
    }
}

test "AverageCounter surprisal" {
    const allocator = std.testing.allocator;

    const Counter = AverageCounter(usize, f32);

    var counter = try Counter.init(allocator);
    defer counter.deinit(allocator);

    try std.testing.expectEqual(std.math.inf(f32), counter.surprisal(f32, 0));

    try counter.add(allocator, 0);
    try std.testing.expectApproxEqAbs(0.0, counter.surprisal(f32, 0), 1e-6);
    try std.testing.expectApproxEqAbs(0.6931472, counter.surprisal(f32, 1), 1e-6);

    try counter.add(allocator, 1);
    try std.testing.expectApproxEqAbs(0.405465, counter.surprisal(f32, 0), 1e-6);
    try std.testing.expectApproxEqAbs(1.098612, counter.surprisal(f32, 2), 1e-6);
}
