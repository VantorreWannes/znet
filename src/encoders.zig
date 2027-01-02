const std = @import("std");
const helpers = @import("helpers.zig");
const luts = @import("luts.zig");
const hashers = @import("hashers.zig");

pub fn StickyTokenEncoder(comptime Token: type, comptime Id: type) type {
    if (!helpers.isUnsignedInteger(Token) or helpers.isZeroSizedInt(Token))
        @compileError("TokenIdEncoder requires a non-zero-sized unsigned integer Token type, got: " ++ @typeName(Token));
    if (!helpers.isUnsignedInteger(Id) or helpers.isZeroSizedInt(Id))
        @compileError("TokenIdEncoder requires a non-zero-sized unsigned integer Id type, got: " ++ @typeName(Id));

    const Hash = usize;
    if (@bitSizeOf(Token) > @bitSizeOf(Hash))
        @compileError("StickyTokenEncoder requires Token to fit in usize, got: " ++ @typeName(Token));
    if (@bitSizeOf(Id) > @bitSizeOf(Hash))
        @compileError("StickyTokenEncoder requires Id to fit in usize, got: " ++ @typeName(Id));
    const TokenHasher = hashers.NumberHasher(Token, Hash, 0);
    const IdHasher = hashers.NumberHasher(Id, Hash, 0);
    const TokenIdMap = luts.HashValueMap(Hash, Id);
    const IdTokenMap = luts.HashValueMap(Hash, Token);

    return struct {
        const Self = @This();

        token_id_map: TokenIdMap,
        id_token_map: IdTokenMap,

        pub inline fn init(allocator: std.mem.Allocator) !Self {
            return try Self.initWithCapacity(allocator, 0);
        }

        pub inline fn initWithCapacity(allocator: std.mem.Allocator, capacity: usize) !Self {
            return .{
                .token_id_map = try TokenIdMap.initWithCapacity(allocator, capacity),
                .id_token_map = try IdTokenMap.initWithCapacity(allocator, capacity),
            };
        }

        pub inline fn len(self: *const Self) usize {
            return self.token_id_map.count;
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            self.token_id_map.deinit(allocator);
            self.id_token_map.deinit(allocator);
            self.* = undefined;
        }

        pub fn learn(self: *Self, allocator: std.mem.Allocator, token: Token) !void {
            const token_hash = TokenHasher.hash(token);
            if (self.token_id_map.contains(token_hash)) return;
            if (self.len() > std.math.maxInt(Id)) return error.VocabularyFull;
            const id: Id = @intCast(self.len());
            const id_hash = IdHasher.hash(id);
            try self.id_token_map.set(allocator, id_hash, token);
            try self.token_id_map.set(allocator, token_hash, id);
        }

        pub fn learnAll(self: *Self, allocator: std.mem.Allocator, tokens: []const Token) !void {
            for (tokens) |token| try self.learn(allocator, token);
        }

        pub fn encode(self: *Self, allocator: std.mem.Allocator, token: Token) !Id {
            const hash = TokenHasher.hash(token);
            if (self.token_id_map.get(hash)) |id| return id;
            try self.learn(allocator, token);
            return self.token_id_map.get(hash) orelse unreachable;
        }

        pub fn encodeAll(self: *Self, allocator: std.mem.Allocator, tokens: []const Token) ![]Id {
            const ids = try allocator.alloc(Id, tokens.len);
            errdefer allocator.free(ids);
            for (tokens, ids) |token, *id| id.* = try self.encode(allocator, token);
            return ids;
        }

        pub fn decode(self: *Self, id: Id) !Token {
            const hash = IdHasher.hash(id);
            return self.id_token_map.get(hash) orelse error.UnknownId;
        }

        pub fn decodeAll(self: *Self, allocator: std.mem.Allocator, ids: []const Id) ![]Token {
            const tokens = try allocator.alloc(Token, ids.len);
            errdefer allocator.free(tokens);
            for (ids, tokens) |id, *token| token.* = try self.decode(id);
            return tokens;
        }
    };
}

test "TokenIdEncoder init + deinit" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);
}

test "TokenIdEncoder learn + len" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);

    try std.testing.expectEqual(0, encoder.len());
    try encoder.learn(allocator, 0);
    try std.testing.expectEqual(1, encoder.len());
}

test "TokenIdEncoder encode" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);

    {
        const id = try encoder.encode(allocator, 1);
        try std.testing.expectEqual(0, id);
    }

    {
        const id = try encoder.encode(allocator, 0);
        try std.testing.expectEqual(1, id);
    }
}

test "TokenIdEncoder decode" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);

    try encoder.learn(allocator, 1);
    try encoder.learn(allocator, 0);

    {
        const token = try encoder.decode(1);
        try std.testing.expectEqual(0, token);
    }

    {
        const token = try encoder.decode(0);
        try std.testing.expectEqual(1, token);
    }
}

test "TokenIdEncoder learnAll" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);

    try encoder.learnAll(allocator, &[_]u32{0, 1});

    const ids = try encoder.encodeAll(allocator, &[_]u32{ 1, 0, 0 });
    defer allocator.free(ids);

    try std.testing.expectEqualSlices(usize, &[_]usize{ 1, 0, 0 }, ids);
}

test "TokenIdEncoder encodeAll" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);

    try encoder.learn(allocator, 1);
    try encoder.learn(allocator, 0);

    const ids = try encoder.encodeAll(allocator, &[_]u32{ 0, 1, 1 });
    defer allocator.free(ids);

    try std.testing.expectEqualSlices(usize, &[_]usize{ 1, 0, 0 }, ids);
}

test "TokenIdEncoder decodeAll" {
    const allocator = std.testing.allocator;

    const Encoder = StickyTokenEncoder(u32, usize);

    var encoder = try Encoder.init(allocator);
    defer encoder.deinit(allocator);

    try encoder.learn(allocator, 1);
    try encoder.learn(allocator, 0);

    const tokens = try encoder.decodeAll(allocator, &[_]usize{ 0, 1, 1 });
    defer allocator.free(tokens);

    try std.testing.expectEqualSlices(u32, &[_]u32{ 1, 0, 0 }, tokens);
}
