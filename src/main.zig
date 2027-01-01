pub const std = @import("std");

const znet = @import("znet");

const WordPredictor = znet.IndexTokenPredictors.Ascii.Words.Small;

const alphabet = [_]u8{
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
    'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z',
    ' ',
};

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;

    var predictor = try WordPredictor.init(allocator, &alphabet);
    defer predictor.deinit(allocator);

    var args = try init.minimal.args.iterateAllocator(allocator);
    defer args.deinit();

    const program_name = args.next() orelse return error.MissingProgramName;
    _ = program_name;
    const training_file_path = args.next() orelse return error.MissingTrainingFilePath;

    const cwd = std.Io.Dir.cwd();
    const training_data = try cwd.readFileAlloc(init.io, training_file_path, allocator, .unlimited);
    defer allocator.free(training_data);
    var words = std.mem.splitScalar(u8, training_data, ' ');
    while (words.next()) |word| try predictor.learn(allocator, word);

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    for (0..10) |_| {
        const word = try predictor.predict(allocator, random);
        defer allocator.free(word);
        const score = try predictor.score(allocator, word);
        std.debug.print("Word: {s}: Score {d}\n", .{ word, score });
    }
}
