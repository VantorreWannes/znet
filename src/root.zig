const std = @import("std");
const helpers = @import("helpers.zig");
const tokenizers = @import("tokenizers.zig");
const hashers = @import("hashers.zig");
const luts = @import("luts.zig");
const counters = @import("counters.zig");
const models = @import("models.zig");

pub const IndexTokenPredictors = struct {
    pub const Custom = models.IndexTokenPredictor;
    pub const Ascii = struct {
        pub const Sentences = struct {
            pub const Small = models.IndexTokenPredictor(u8, u8, u16, f32, '\n', 512);
            pub const Medium = models.IndexTokenPredictor(u8, u8, u32, f32, '\n', 1024);
            pub const Large = models.IndexTokenPredictor(u8, u8, u64, f64, '\n', 2048);
        };
        pub const Words = struct {
            pub const Small = models.IndexTokenPredictor(u8, u8, u16, f32, ' ', 32);
            pub const Medium = models.IndexTokenPredictor(u8, u8, u32, f32, ' ', 64);
            pub const Large = models.IndexTokenPredictor(u8, u8, u64, f64, ' ', 128);
        };
    };
};

test {
    std.testing.refAllDecls(helpers);
    std.testing.refAllDecls(tokenizers);
    std.testing.refAllDecls(hashers);
    std.testing.refAllDecls(luts);
    std.testing.refAllDecls(counters);
    std.testing.refAllDecls(models);
}
