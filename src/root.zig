const std = @import("std");
const helpers = @import("helpers.zig");
const tokenizers = @import("tokenizers.zig");
const hashers = @import("hashers.zig");
const luts = @import("luts.zig");
const counters = @import("counters.zig");
const models = @import("models.zig");

pub const StickyTokenEncoders = struct {
    pub const Custom = tokenizers.StickyTokenEncoder;
    pub const Ascii = tokenizers.StickyTokenEncoder(u8, u8);
};

pub const IndexTokenPredictors = struct {
    pub const Custom = models.IndexTokenPredictor;
    pub const Ascii = struct {
        pub const Sentences = struct {
            pub const Small = models.IndexTokenPredictor(u8, u16, f16, '\n');
            pub const Medium = models.IndexTokenPredictor(u8, u32, f32, '\n');
            pub const Large = models.IndexTokenPredictor(u8, u64, f64, '\n');
        };
        pub const Words = struct {
            pub const Small = models.IndexTokenPredictor(u8, u16, f16, ' ');
            pub const Medium = models.IndexTokenPredictor(u8, u32, f32, ' ');
            pub const Large = models.IndexTokenPredictor(u8, u64, f64, ' ');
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
