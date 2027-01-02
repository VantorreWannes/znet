const std = @import("std");
const counters = @import("counters.zig");
const luts = @import("luts.zig");
const hashers = @import("hashers.zig");

pub fn IndexIdPredictor(comptime Id: type, comptime Counter: type) type {
    const CounterList = std.ArrayList(Counter);

    return struct {
        const Self = @This();

        counters: CounterList,

        pub fn init() Self {
            return .{
                .counters = .empty,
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

        fn learnAt(self: *Self, allocator: std.mem.Allocator, id: Id, index: usize) !void {
            if (index >= self.counters.items.len) try self.growCounters(allocator);
            const counter = &self.counters.items[index];
            try counter.add(allocator, id);
        }

        pub fn learn(self: *Self, allocator: std.mem.Allocator, ids: []const Id, end_stream_id: Id) !void {
            const indexes = @max(ids.len, self.counters.items.len);
            for (0..indexes) |index| {
                const id = if (index < ids.len) ids[index] else end_stream_id;
                try self.learnAt(allocator, id, index);
            }
        }

        fn predictAt(self: *const Self, random: std.Random, allowed_ids: []const Id, index: usize) ?Id {
            const counter = &self.counters.items[index];
            return counter.weightedSample(random, allowed_ids);
        }

        pub fn predict(self: *const Self, allocator: std.mem.Allocator, random: std.Random, allowed_ids: []const Id, end_stream_id: Id) ![]Id {
            var ids: std.ArrayList(Id) = .empty;
            errdefer ids.deinit(allocator);
            const counters_count = self.counters.items.len;
            for (0..counters_count) |index| {
                const id = self.predictAt(random, allowed_ids, index) orelse end_stream_id;
                if (id == end_stream_id) break;
                try ids.append(allocator, id);
            }
            return ids.toOwnedSlice(allocator);
        }

        fn scoreAt(self: *const Self, comptime Score: type, id: Id, index: usize) Score {
            if (index < self.counters.items.len) {
                const counter = &self.counters.items[index];
                return counter.surprisal(Score, id);
            }
            return std.math.inf(Score);
        }

        pub fn score(self: *const Self, comptime Score: type, ids: []const Id) !f64 {
            var total: Score = 0.0;
            for (ids, 0..) |id, index| total += self.scoreAt(Score, id, index);
            const length: Score = @floatFromInt(@max(ids.len, 1));
            return total / length;
        }
    };
}

test "IndexTokenPredictor init + deinit" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = IndexIdPredictor(u16, Counter);

    var predictor = Predictor.init();
    defer predictor.deinit(allocator);
}

test "IndexTokenPredictor learn" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = IndexIdPredictor(u16, Counter);

    var predictor = Predictor.init();
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);
}

test "IndexTokenPredictor Predict" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = IndexIdPredictor(u16, Counter);

    var predictor = Predictor.init();
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);

    const allowed_ids = [_]u16{ 0, 1, 2, 3 };

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    const prediction = try predictor.predict(allocator, random, &allowed_ids, 4);
    defer allocator.free(prediction);
    try std.testing.expect(prediction.len <= 15);
}

test "IndexTokenPredictor scoreAt" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = IndexIdPredictor(u16, Counter);

    var predictor = Predictor.init();
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);

    try std.testing.expectApproxEqAbs(0.0, predictor.scoreAt(f32, 0, 0), 1e-6);
    try std.testing.expectApproxEqAbs(0.693147, predictor.scoreAt(f32, 1, 0), 1e-6);
    try std.testing.expectEqual(std.math.inf(f32), predictor.scoreAt(f32, 0, 5));
}

test "IndexTokenPredictor score" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = IndexIdPredictor(u16, Counter);

    var predictor = Predictor.init();
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);

    try std.testing.expectApproxEqAbs(0.0, try predictor.score(f64, &[_]u16{ 0, 1, 2, 2, 3 }), 1e-6);
    try std.testing.expectApproxEqAbs(0.138629, try predictor.score(f64, &[_]u16{ 1, 1, 2, 2, 3 }), 1e-6);
    try std.testing.expectEqual(std.math.inf(f64), try predictor.score(f64, &[_]u16{ 0, 1, 2, 2, 3, 0 }));
}

pub fn BiGramIdPredictor(comptime Id: type, comptime Counter: type) type {
    const Hash = usize;
    const IdHasher = hashers.NumberHasher(Id, Hash, 0);
    const CounterMap = luts.HashValueMap(Hash, Counter);

    return struct {
        const Self = @This();

        map: CounterMap,

        pub fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .map = try .init(allocator),
            };
        }

        pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            for (self.map.keys, self.map.data) |maybe_key, *counter| if (maybe_key) |_| counter.deinit(allocator);
            self.map.deinit(allocator);
            self.* = undefined;
        }

        fn initCounter(self: *Self, allocator: std.mem.Allocator, hash: Hash) !void {
            var counter = try Counter.init(allocator);
            errdefer counter.deinit(allocator);
            try self.map.set(allocator, hash, counter);
        }

        fn learnFrom(self: *Self, allocator: std.mem.Allocator, id: Id, previous: Id) !void {
            const hash = IdHasher.hash(previous);
            if (!self.map.contains(hash)) try self.initCounter(allocator, hash);
            var counter = self.map.getPtr(hash) orelse unreachable;
            try counter.add(allocator, id);
        }

        pub fn learn(self: *Self, allocator: std.mem.Allocator, ids: []const Id, end_stream_id: Id) !void {
            var previous: Id = end_stream_id;
            for (ids) |id| {
                try self.learnFrom(allocator, id, previous);
                previous = id;
            }
            try self.learnFrom(allocator, end_stream_id, previous);
        }

        fn predictFrom(self: *const Self, random: std.Random, allowed_ids: []const Id, previous: Id) !?Id {
            const hash = IdHasher.hash(previous);
            if (self.map.getPtr(hash)) |counter| {
                return counter.weightedSample(random, allowed_ids);
            }
            return error.UnknownTransition;
        }

        pub fn predict(self: *const Self, allocator: std.mem.Allocator, random: std.Random, allowed_ids: []const Id, end_stream_id: Id) ![]Id {
            var ids: std.ArrayList(Id) = .empty;
            errdefer ids.deinit(allocator);
            var previous: Id = end_stream_id;
            while (true) {
                const id = try self.predictFrom(random, allowed_ids, previous) orelse end_stream_id;
                if (id == end_stream_id) break;
                try ids.append(allocator, id);
                previous = id;
            }
            return ids.toOwnedSlice(allocator);
        }

        fn scoreFrom(self: *const Self, comptime Score: type, id: Id, previous: Id) Score {
            const hash = IdHasher.hash(previous);
            if (self.map.getPtr(hash)) |counter| {
                return counter.surprisal(Score, id);
            }
            return std.math.inf(Score);
        }

        pub fn score(self: *const Self, comptime Score: type, ids: []const Id, end_stream_id: Id) !f64 {
            var total: Score = 0.0;
            var previous: Id = end_stream_id;
            for (ids) |id| {
                total += self.scoreFrom(Score, id, previous);
                previous = id;
            }
            total += self.scoreFrom(Score, end_stream_id, previous);
            const length: Score = @floatFromInt(@max(ids.len, 1));
            return total / length;
        }
    };
}

test "BiGramIdPredictor init + deinit" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = BiGramIdPredictor(u16, Counter);

    var predictor = try Predictor.init(allocator);
    defer predictor.deinit(allocator);
}

test "BiGramIdPredictor learn" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = BiGramIdPredictor(u16, Counter);

    var predictor = try Predictor.init(allocator);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);
}

test "BiGramIdPredictor Predict" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = BiGramIdPredictor(u16, Counter);

    var predictor = try Predictor.init(allocator);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);

    const allowed_ids = [_]u16{ 0, 1, 2, 3 };

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    const prediction = try predictor.predict(allocator, random, &allowed_ids, 4);
    defer allocator.free(prediction);
    try std.testing.expect(prediction.len <= 15);
}

test "BiGramIdPredictor scoreFrom" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = BiGramIdPredictor(u16, Counter);

    var predictor = try Predictor.init(allocator);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);

    try std.testing.expectApproxEqAbs(0.0, predictor.scoreFrom(f32, 0, 4), 1e-6);
    try std.testing.expectApproxEqAbs(0.405465, predictor.scoreFrom(f32, 2, 2), 1e-6);
    try std.testing.expectApproxEqAbs(0.405465, predictor.scoreFrom(f32, 3, 2), 1e-6);
    try std.testing.expectApproxEqAbs(1.098612, predictor.scoreFrom(f32, 0, 2), 1e-6);
    try std.testing.expectEqual(std.math.inf(f32), predictor.scoreFrom(f32, 0, 99));
}

test "BiGramIdPredictor score" {
    const allocator = std.testing.allocator;

    const Counter = counters.CountCounter(u16, usize);

    const Predictor = BiGramIdPredictor(u16, Counter);

    var predictor = try Predictor.init(allocator);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, &[_]u16{ 0, 1, 2, 2, 3 }, 4);

    try std.testing.expectApproxEqAbs(0.162186, try predictor.score(f64, &[_]u16{ 0, 1, 2, 2, 3 }, 4), 1e-6);
    try std.testing.expectApproxEqAbs(0.274653, try predictor.score(f64, &[_]u16{ 0, 1, 2, 0 }, 4), 1e-6);
    try std.testing.expectEqual(std.math.inf(f64), try predictor.score(f64, &[_]u16{ 99, 0 }, 4));
}
