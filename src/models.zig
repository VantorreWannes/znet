const std = @import("std");
const helpers = @import("helpers.zig");
const counters = @import("counters.zig");
const tokenizers = @import("tokenizers.zig");

pub fn IndexTokenPredictor(comptime Token: type, comptime Id: type, comptime Count: type, comptime Weight: type, comptime end_stream_token: Token, comptime token_limit: usize) type {
    const Tokenizer = tokenizers.StickyTokenEncoder(Token, Id);
    const IndexCounter = counters.ValueCounter(Id, Count, Weight);

    return struct {
        const Self = @This();

        tokenizer: Tokenizer,
        index_counters: []IndexCounter,
        alphabet_ids: []Id,

        fn initIndexCounters(allocator: std.mem.Allocator) ![]IndexCounter {
            var index_counters_list = try std.ArrayList(IndexCounter).initCapacity(allocator, token_limit);
            errdefer index_counters_list.deinit(allocator);
            errdefer for (index_counters_list.items) |*counter| counter.deinit(allocator);
            for (0..token_limit) |_| {
                const counter = try IndexCounter.init(allocator);
                index_counters_list.appendAssumeCapacity(counter);
            }
            return try index_counters_list.toOwnedSlice(allocator);
        }

        fn initAlphabetIds(allocator: std.mem.Allocator, tokenizer: *Tokenizer, alphabet: []const Token) ![]Id {
            const ids = try allocator.alloc(Id, alphabet.len);
            errdefer allocator.free(ids);
            for (alphabet, ids) |token, *id| id.* = try tokenizer.encode(allocator, token);
            return ids;
        }

        pub inline fn init(allocator: std.mem.Allocator, alphabet: []const Token) !Self {
            const index_counters_slice = try initIndexCounters(allocator);
            errdefer allocator.free(index_counters_slice);
            errdefer for (index_counters_slice) |*counter| counter.deinit(allocator);
            var tokenizer = try Tokenizer.init(allocator);
            errdefer tokenizer.deinit(allocator);
            const alphabet_ids = try initAlphabetIds(allocator, &tokenizer, alphabet);
            errdefer allocator.free(alphabet_ids);
            return .{ .index_counters = index_counters_slice, .tokenizer = tokenizer, .alphabet_ids = alphabet_ids };
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            for (self.index_counters) |*counter| counter.deinit(allocator);
            allocator.free(self.index_counters);
            self.tokenizer.deinit(allocator);
            allocator.free(self.alphabet_ids);
            self.* = undefined;
        }

        pub fn learn(self: *Self, allocator: std.mem.Allocator, tokens: []const Token) !void {
            for (0..token_limit) |index| {
                const token = if (index < tokens.len) tokens[index] else end_stream_token;
                const id = try self.tokenizer.encode(allocator, token);
                try self.index_counters[index].track(allocator, id);
            }
        }

        pub fn predict(self: *Self, allocator: std.mem.Allocator, random: std.Random) ![]Token {
            var tokens = try std.ArrayList(Token).initCapacity(allocator, token_limit);
            errdefer tokens.deinit(allocator);
            for (0..token_limit) |index| {
                const id = try self.index_counters[index].weightedRandomValue(allocator, random, self.alphabet_ids);
                const token = try self.tokenizer.decode(id);
                if (token == end_stream_token) break;
                try tokens.append(allocator, token);
            }
            return try tokens.toOwnedSlice(allocator);
        }

        pub fn score(self: *Self, allocator: std.mem.Allocator, tokens: []Token) !Weight {
            std.debug.assert(tokens.len <= token_limit);
            std.debug.assert(tokens.len != 0);
            var total: Weight = 0.0;
            for (tokens, 0..) |token, index| {
                const id = try self.tokenizer.encode(allocator, token);
                const counter = self.index_counters[index];
                const perplexity = counter.perplexity(id);
                total += perplexity;
            }
            const length: Weight = @floatFromInt(tokens.len);
            return total / length;
        }
    };
}

test "IndexTokenPredictor init + deinit" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u8, u16, f16, '\n', 10);

    const alphabet = [_]u8{ 'H', 'E', 'L', 'O' };

    var predictor = try Predictor.init(allocator, &alphabet);
    defer predictor.deinit(allocator);
}
test "IndexTokenPredictor learn" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u8, u16, f16, '\n', 10);

    const alphabet = [_]u8{ 'H', 'E', 'L', 'O' };

    var predictor = try Predictor.init(allocator, &alphabet);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, "HELLO");
    try predictor.learn(allocator, "HELLOHELLO");
    try predictor.learn(allocator, "HELLOHELLOHELL");
    try predictor.learn(allocator, "");
}

test "IndexTokenPredictor predict" {
    const allocator = std.testing.allocator;

    const Predictor = IndexTokenPredictor(u8, u8, u16, f16, '\n', 10);

    const alphabet = [_]u8{ 'H', 'E', 'L', 'O' };

    var predictor = try Predictor.init(allocator, &alphabet);
    defer predictor.deinit(allocator);

    try predictor.learn(allocator, "HELLO");

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    const predicted = try predictor.predict(allocator, random);
    defer allocator.free(predicted);

    try std.testing.expect(predicted.len <= 10);
    for (predicted) |token| {
        try std.testing.expect(token != '\n');
        try std.testing.expect(std.mem.indexOfScalar(u8, &alphabet, token) != null);
    }
}

// pub fn BigramTokenPredictor(comptime Token: type, comptime Id: type, comptime Count: type, comptime Weight: type, comptime end_stream_token: Token, comptime token_limit: usize) type {
//     const Tokenizer = tokenizers.StickyTokenEncoder(Token, Id);
//     const IndexCounter = counters.ValueCounter(Id, Count, Weight);
//
//     return struct {
//         const Self = @This();
//
//         tokenizer: Tokenizer,
//         index_counters: []IndexCounter,
//         alphabet_ids: []Id,
//
//         fn initIndexCounters(allocator: std.mem.Allocator) ![]IndexCounter {
//             var index_counters_list = try std.ArrayList(IndexCounter).initCapacity(allocator, token_limit);
//             errdefer index_counters_list.deinit(allocator);
//             errdefer for (index_counters_list.items) |*counter| counter.deinit(allocator);
//             for (0..token_limit) |_| {
//                 const counter = try IndexCounter.init(allocator);
//                 index_counters_list.appendAssumeCapacity(counter);
//             }
//             return try index_counters_list.toOwnedSlice(allocator);
//         }
//
//         fn initAlphabetIds(allocator: std.mem.Allocator, tokenizer: *Tokenizer, alphabet: []const Token) ![]Id {
//             const ids = try allocator.alloc(Id, alphabet.len);
//             errdefer allocator.free(ids);
//             for (alphabet, ids) |token, *id| id.* = try tokenizer.encode(allocator, token);
//             return ids;
//         }
//
//         pub inline fn init(allocator: std.mem.Allocator, alphabet: []const Token) !Self {
//             const index_counters_slice = try initIndexCounters(allocator);
//             errdefer allocator.free(index_counters_slice);
//             errdefer for (index_counters_slice) |*counter| counter.deinit(allocator);
//             var tokenizer = try Tokenizer.init(allocator);
//             errdefer tokenizer.deinit(allocator);
//             const alphabet_ids = try initAlphabetIds(allocator, &tokenizer, alphabet);
//             errdefer allocator.free(alphabet_ids);
//             return .{ .index_counters = index_counters_slice, .tokenizer = tokenizer, .alphabet_ids = alphabet_ids };
//         }
//
//         pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) void {
//             for (self.index_counters) |*counter| counter.deinit(allocator);
//             allocator.free(self.index_counters);
//             self.tokenizer.deinit(allocator);
//             allocator.free(self.alphabet_ids);
//             self.* = undefined;
//         }
//
//         pub fn learn(self: *Self, allocator: std.mem.Allocator, tokens: []const Token) !void {
//             for (0..token_limit) |index| {
//                 const token = if (index < tokens.len) tokens[index] else end_stream_token;
//                 const id = try self.tokenizer.encode(allocator, token);
//                 try self.index_counters[index].track(allocator, id);
//             }
//         }
//
//         pub fn predict(self: *Self, allocator: std.mem.Allocator, random: std.Random) ![]Token {
//             var tokens = try std.ArrayList(Token).initCapacity(allocator, token_limit);
//             errdefer tokens.deinit(allocator);
//             for (0..token_limit) |index| {
//                 const id = try self.index_counters[index].weightedRandomValue(allocator, random, self.alphabet_ids);
//                 const token = try self.tokenizer.decode(id);
//                 if (token == end_stream_token) break;
//                 try tokens.append(allocator, token);
//             }
//             return try tokens.toOwnedSlice(allocator);
//         }
//     };
// }
//
// test "IndexTokenPredictor init + deinit" {
//     const allocator = std.testing.allocator;
//
//     const Predictor = IndexTokenPredictor(u8, u8, u16, f16, '\n', 10);
//
//     const alphabet = [_]u8{ 'H', 'E', 'L', 'O' };
//
//     var predictor = try Predictor.init(allocator, &alphabet);
//     defer predictor.deinit(allocator);
// }
// test "IndexTokenPredictor learn" {
//     const allocator = std.testing.allocator;
//
//     const Predictor = IndexTokenPredictor(u8, u8, u16, f16, '\n', 10);
//
//     const alphabet = [_]u8{ 'H', 'E', 'L', 'O' };
//
//     var predictor = try Predictor.init(allocator, &alphabet);
//     defer predictor.deinit(allocator);
//
//     try predictor.learn(allocator, "HELLO");
//     try predictor.learn(allocator, "HELLOHELLO");
//     try predictor.learn(allocator, "HELLOHELLOHELL");
//     try predictor.learn(allocator, "");
// }
//
// test "IndexTokenPredictor predict" {
//     const allocator = std.testing.allocator;
//
//     const Predictor = IndexTokenPredictor(u8, u8, u16, f16, '\n', 10);
//
//     const alphabet = [_]u8{ 'H', 'E', 'L', 'O' };
//
//     var predictor = try Predictor.init(allocator, &alphabet);
//     defer predictor.deinit(allocator);
//
//     try predictor.learn(allocator, "HELLO");
//
//     var prng = std.Random.DefaultPrng.init(0);
//     const random = prng.random();
//
//     const predicted = try predictor.predict(allocator, random);
//     defer allocator.free(predicted);
//
//     try std.testing.expect(predicted.len <= 10);
//     for (predicted) |token| {
//         try std.testing.expect(token != '\n');
//         try std.testing.expect(std.mem.indexOfScalar(u8, &alphabet, token) != null);
//     }
// }
