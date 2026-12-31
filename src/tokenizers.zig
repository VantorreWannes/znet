const std = @import("std");
const helpers = @import("helpers.zig");
const luts = @import("luts.zig");
const hashers = @import("hashers.zig");

pub fn TokenIdEncoder(comptime Token: type, comptime Id: type) type {
    if (!helpers.isUnsignedInteger(Token) or helpers.isZeroSizedInt(Token))
        @compileError("TokenIdEncoder requires a non-zero-sized unsigned integer Token type, got: " ++ @typeName(Token));
    if (!helpers.isUnsignedInteger(Id) or helpers.isZeroSizedInt(Id))
        @compileError("TokenIdEncoder requires a non-zero-sized unsigned integer Id type, got: " ++ @typeName(Id));

    const Hash = usize;
    const TokenHasher = hashers.NumberHasher(Token, Hash, 0);
    const IdHasher = hashers.NumberHasher(Id, Hash, 0);
    const TokenIdMap = luts.HashValueMap(Hash, Id);
    const IdTokenMap = luts.HashValueMap(Hash, Token);

    return struct {
        const Self = @This();

        token_id_map: TokenIdMap,
        id_token_map: IdTokenMap,

        pub inline fn init(allocator: std.mem.Allocator) !Self {
            return .{
                .token_id_map = try TokenIdMap.init(allocator),
                .id_token_map = try IdTokenMap.init(allocator),
            };
        }

        pub inline fn count(self: *const Self) usize {
            return self.token_id_map.count;
        }

        pub inline fn deinit(self: *Self, allocator: std.mem.Allocator) !Self {
            self.token_id_map.deinit(allocator);
            self.id_token_map.deinit(allocator);
            self.* = undefined;
        }

        pub fn learn(self: *Self, allocator: std.mem.Allocator, token: Token) !void {
            const id = self.count();
            {
                const hash = IdHasher.hash(id);
                try self.id_token_map.set(allocator, hash, token);
            }
            {
                const hash = TokenHasher.hash(token);
                try self.token_id_map.set(allocator, hash, id);
            }
        }

        pub fn encode(self: *Self, allocator: std.mem.Allocator, token: Token) !Id {
            const hash = TokenHasher.hash(token);
            if (self.token_id_map.get(hash)) |id| return id;
            try self.learn(allocator, token);
            return self.token_id_map.get(hash) orelse unreachable;
        }

        pub fn decode(self: *Self, id: Id) !Token {
            const hash = IdHasher.hash(id);
            return self.id_token_map.get(hash) orelse error.UnknownId;
        }
    };
}
