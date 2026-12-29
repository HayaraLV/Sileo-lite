#import "CompressionSupport.h"
#import <zlib.h>
#import <bzlib.h>
#import <string.h>

SLCoalescedCompression SLDetectCompression(NSData *data) {
    const unsigned char *b = data.bytes;
    NSUInteger n = data.length;
    if (n >= 2 && b[0] == 0x1f && b[1] == 0x8b) return SLCoalescedCompressionGzip;
    if (n >= 3 && b[0] == 'B' && b[1] == 'Z' && b[2] == 'h') return SLCoalescedCompressionBzip2;
    if (n >= 6 && b[0] == 0xfd && b[1] == '7' && b[2] == 'z' && b[3] == 'X' && b[4] == 'Z' && b[5] == 0) return SLCoalescedCompressionXz;
    if (n >= 4 && b[0] == 0x28 && b[1] == 0xb5 && b[2] == 0x2f && b[3] == 0xfd) return SLCoalescedCompressionZstd;
    if (n == 0) return SLCoalescedCompressionUnknown;
    return SLCoalescedCompressionNone;
}

static NSData *SLGunzip(NSData *input, NSUInteger maxOutput) {
    if (input.length == 0 || maxOutput == 0) return nil;
    z_stream stream;
    memset(&stream, 0, sizeof(stream));
    if (inflateInit2(&stream, 16 + MAX_WBITS) != Z_OK) return nil;
    NSMutableData *output = [NSMutableData data];
    NSMutableData *chunk = [NSMutableData dataWithLength:64 * 1024];
    NSUInteger inputConsumed = 0;
    stream.avail_in = 0;
    int result = Z_OK;
    while (result != Z_STREAM_END) {
        if (stream.avail_in == 0 && inputConsumed < input.length) {
            NSUInteger remaining = input.length - inputConsumed;
            NSUInteger step = MIN(remaining, (NSUInteger)UINT_MAX);
            stream.next_in = (Bytef *)((const uint8_t *)input.bytes + inputConsumed);
            stream.avail_in = (uInt)step;
            inputConsumed += step;
        }
        stream.next_out = chunk.mutableBytes;
        stream.avail_out = (uInt)chunk.length;
        result = inflate(&stream, Z_NO_FLUSH);
        if (result != Z_OK && result != Z_STREAM_END) {
            inflateEnd(&stream);
            return nil;
        }
        NSUInteger produced = chunk.length - stream.avail_out;
        if (produced > 0) {
            if (output.length > maxOutput - produced) {
                inflateEnd(&stream);
                return nil;
            }
            [output appendBytes:chunk.bytes length:produced];
        }
        if (result != Z_STREAM_END && produced == 0 && stream.avail_in == 0 && inputConsumed >= input.length) {
            inflateEnd(&stream);
            return nil;
        }
    }
    inflateEnd(&stream);
    return output;
}

static NSData *SLBunzip2(NSData *input, NSUInteger maxOutput) {
    if (input.length == 0 || maxOutput == 0 || input.length > UINT_MAX) return nil;
    unsigned int written = (unsigned int)maxOutput;
    if (maxOutput > UINT_MAX) return nil;
    NSMutableData *output = [NSMutableData dataWithLength:maxOutput];
    int result = BZ2_bzBuffToBuffDecompress(output.mutableBytes, &written,
                                             (char *)input.bytes, (unsigned int)input.length,
                                             0, 0);
    if (result != BZ_OK) return nil;
    [output setLength:written];
    return output;
}

NSData * _Nullable SLDecompressData(NSData *data, SLCoalescedCompression kind, NSUInteger maxOutput) {
    @autoreleasepool {
        switch (kind) {
            case SLCoalescedCompressionGzip:
                return SLGunzip(data, maxOutput);
            case SLCoalescedCompressionBzip2:
                return SLBunzip2(data, maxOutput);
            case SLCoalescedCompressionNone:
                if (data.length > maxOutput) return nil;
                return [data copy];
            case SLCoalescedCompressionXz:
            case SLCoalescedCompressionZstd:
            default:
                return nil;
        }
    }
}
