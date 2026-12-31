const std = @import("std");
const helpers = @import("helpers.zig");
const tokenizers = @import("tokenizers.zig");
const hashers = @import("hashers.zig");

test {
    std.testing.refAllDecls(helpers);
    std.testing.refAllDecls(tokenizers);
    std.testing.refAllDecls(hashers);
}
