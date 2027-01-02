pub const std = @import("std");

const znet = @import("znet");

const alphabet = [_]u8{
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
    'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z',
    ' ',
};

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;

    var args = try init.minimal.args.iterateAllocator(allocator);
    defer args.deinit();

    const program_name = args.next() orelse return error.MissingProgramName;
    _ = program_name;
    const training_file_path = args.next() orelse return error.MissingTrainingFilePath;

    const cwd = std.Io.Dir.cwd();

    const data = try cwd.readFileAlloc(init.io, training_file_path, allocator, .unlimited);
    defer allocator.free(data);

    const Counter = znet.Counters.Count(u8, u32);
    const Predictor = znet.IdPredictors.BiGram(u8, Counter);

    var predictor = try Predictor.init(allocator);
    defer predictor.deinit(allocator);

    const end_stream_id = ' ';

    var words = std.mem.tokenizeAny(u8, data, " \n\r\t");
    while (words.next()) |word| try predictor.learn(allocator, word, end_stream_id);

    var prng = std.Random.DefaultPrng.init(0);
    const random = prng.random();

    for (0..10) |_| {
        const word = try predictor.predict(allocator, random, &alphabet, end_stream_id);
        defer allocator.free(word);
        const score = try predictor.score(f64, word, end_stream_id);
        std.debug.print("Word: {s}; Score: {d}\n", .{word,score});
    }
}
