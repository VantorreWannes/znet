const std = @import("std");
const helpers = @import("helpers.zig");
const counters = @import("counters.zig");
const tokenizers = @import("tokenizers.zig");
const luts = @import("luts.zig");

pub fn IndexTokenPredictor(comptime Id: type, comptime Count: type, comptime Weight: type) type {
    const Counter = counters.ValueCounter(Id, Count, Weight);
    const CounterList = std.ArrayList(Counter);

    return struct {
        const Self = @This();

        counters: CounterList,
        end_stream_id: Id,

        pub fn init(end_stream_id: Id) Self {
            return .{
                .counters = .empty,
                .end_stream_id = end_stream_id,
            };
        }

        pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            for (self.counters.items) |*counter| counter.deinit(allocator);
            self.counters.deinit(allocator);
            self.* = undefined;
        }

        fn growCounters(self: *Self, allocator: std.mem.Allocator) !void {
            var counter = try Counter.init(allocator);
            errdefer counter.deinit(allocator);
            try self.counters.append(allocator, counter);
        }

        pub fn learn(self: *Self, allocator: std.mem.Allocator, ids: []const Id) !void {
            const length = @max(self.counters.items.len, ids.len);
            for (0..length) |index| {
                const id = if (index < ids.len) ids[index] else self.end_stream_id;
                if (index >= self.counters.items.len) try self.growCounters(allocator);
                const counter = &self.counters.items[index];
                try counter.track(allocator, id);
            }
        }

        pub fn predict(self: *const Self, allocator: std.mem.Allocator, random: std.Random, allowed_ids: []const Id) ![]Id {
            var ids: std.ArrayList(Id) = .empty;
            errdefer ids.deinit(allocator);
            for (self.counters.items) |*counter| {
                const id = try counter.weightedRandomValue(allocator, random, allowed_ids) orelse self.end_stream_id;
                if (id == self.end_stream_id) break;
                try ids.append(allocator, id);
            }
            return try ids.toOwnedSlice(allocator);
        }

        pub fn score(self: *const Self, ids: []const Id) !Weight {
            if (ids.len > self.counters.items.len) return error.SequenceTooLong;
            var total: Weight = 0.0;
            for (ids, 0..) |id, index| {
                const counter = &self.counters.items[index];
                const perplexity = counter.perplexity(id);
                total += perplexity;
            }
            const length: Weight = @floatFromInt(@max(ids.len, 1));
            return total / length;
        }
    };
}

test "IndexTokenPredictor init + deinit" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u16, f32);

    var predictor = Predictor.init(4);
    defer predictor.deinit(allocator);
}

test "IndexTokenPredictor learn" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u16, f32);

    var predictor = Predictor.init(4);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3, 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3, 0, 1, 2, 2, 3, 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{});
}

test "IndexTokenPredictor Predict" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u16, f32);

    var predictor = Predictor.init(4);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3, 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3, 0, 1, 2, 2, 3, 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{});

    const allowed_ids = [_]u8{ 0, 1, 2, 3, 4 };

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    const prediction = try predictor.predict(allocator, random, &allowed_ids);
    defer allocator.free(prediction);
    try std.testing.expect(prediction.len <= 15);
}

test "IndexTokenPredictor Score" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u16, f32);

    var predictor = Predictor.init(4);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3, 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{ 0, 1, 2, 2, 3, 0, 1, 2, 2, 3, 0, 1, 2, 2, 3 });
    try predictor.learn(allocator, &[_]u8{});

    {
        const score = try predictor.score(&[_]u8{ 0, 1, 2, 2, 3 });
        try std.testing.expectApproxEqRel(0.0, score, 0.01);
    }

    {
        const score = try predictor.score(&[_]u8{1});
        try std.testing.expectApproxEqRel(1.3862944, score, 0.01);
    }

    {
        const score = try predictor.score(&[_]u8{ 0, 2 });
        try std.testing.expectApproxEqRel(0.6931472, score, 0.01);
    }
}
