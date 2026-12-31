#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, SLCoalescedCompression) {
    SLCoalescedCompressionUnknown = 0,
    SLCoalescedCompressionNone = 1,
    SLCoalescedCompressionGzip = 2,
    SLCoalescedCompressionBzip2 = 3,
    SLCoalescedCompressionXz = 4,
    SLCoalescedCompressionZstd = 5
};

/// Identifies a compression stream from its magic bytes.
SLCoalescedCompression SLDetectCompression(NSData *data);

/// Decompresses gzip (RFC 1952), bzip2, or an uncompressed stream.
/// Returns nil for xz/zstd, corrupt input, or output larger than maxOutput.
/// Deliberately has no NSError out-parameter: callers map failure to a typed
/// error without crossing extra autoreleasing pointers on arm64e.
NSData * _Nullable SLDecompressData(NSData *data, SLCoalescedCompression kind, NSUInteger maxOutput);

NS_ASSUME_NONNULL_END
