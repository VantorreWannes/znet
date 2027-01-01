pub const std = @import("std");

const znet = @import("znet");

const WordPredictor = znet.IndexTokenPredictors.Ascii.Words.Large;
const Tokenizer = znet.StickyTokenEncoders.Ascii;

const alphabet = [_]u8{
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
    'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z',
    ' ',
};

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();

    var args = try init.minimal.args.iterateAllocator(allocator);
    defer args.deinit();

    const program_name = args.next() orelse return error.MissingProgramName;
    _ = program_name;
    const training_file_path = args.next() orelse return error.MissingTrainingFilePath;

    const cwd = std.Io.Dir.cwd();

    const data = try cwd.readFileAlloc(init.io, training_file_path, allocator, .unlimited);
    defer allocator.free(data);

    var predictor = WordPredictor.init();
    defer predictor.deinit(allocator);

    var tokenizer = try Tokenizer.init(allocator);
    defer tokenizer.deinit(allocator);

    var words = std.mem.splitScalar(u8, data, ' ');
    while (words.next()) |word| {
        const ids = try tokenizer.encodeAll(allocator, word);
        defer allocator.free(ids);
        try predictor.learn(allocator, ids);
    }

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    for (0..10) |_| {
        const ids = try predictor.predict(allocator, random, &alphabet);
        defer allocator.free(ids);
        const word = try tokenizer.decodeAll(allocator, ids);
        defer allocator.free(word);
        const score = try predictor.score(ids);
        std.debug.print("Word: {s}: Score {d}\n", .{ ids, score });
    }
}
