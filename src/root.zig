const std = @import("std");
const helpers = @import("helpers.zig");
const hashers = @import("hashers.zig");
const luts = @import("luts.zig");
const encoders = @import("encoders.zig");
const counters = @import("counters.zig");
const predictors = @import("predictors.zig");

pub const Counters = struct {
    pub const Average = counters.AverageCounter;
    pub const Count = counters.CountCounter;
}; 
pub const IdPredictors = struct {
    pub const Index = predictors.IndexIdPredictor;
    pub const BiGram = predictors.BiGramIdPredictor;
}; 

test {
    std.testing.refAllDecls(helpers);
    std.testing.refAllDecls(hashers);
    std.testing.refAllDecls(luts);
    std.testing.refAllDecls(encoders);
    std.testing.refAllDecls(counters);
    std.testing.refAllDecls(predictors);
}
