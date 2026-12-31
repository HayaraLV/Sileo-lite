#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "../lara/Customization/ClockArtwork.h"
#import <assert.h>
#import <math.h>
#import <ImageIO/ImageIO.h>

static NSData *ReadRGBA(CGImageRef image) {
    size_t width=CGImageGetWidth(image),height=CGImageGetHeight(image);
    NSMutableData *data=[NSMutableData dataWithLength:width*height*4];
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx=CGBitmapContextCreate(data.mutableBytes,width,height,8,width*4,space,
        (CGBitmapInfo)(kCGBitmapByteOrder32Big|kCGImageAlphaPremultipliedLast));
    assert(ctx);CGContextDrawImage(ctx,CGRectMake(0,0,width,height),image);
    CGContextRelease(ctx);CGColorSpaceRelease(space);return data;
}
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        unsigned char pixels[]={0,0,0,255, 64,64,64,255, 128,128,128,255,
                                255,255,255,255, 32,32,32,128, 0,0,0,0};
        CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef ctx=CGBitmapContextCreate(pixels,6,1,8,24,space,
            (CGBitmapInfo)(kCGBitmapByteOrder32Big|kCGImageAlphaPremultipliedLast));
        assert(ctx);CGImageRef original=CGBitmapContextCreateImage(ctx);
        CGImageRef tinted=LaraClockTintImage(original,0.1,0.8,0.3);assert(tinted);
        NSData *before=ReadRGBA(original),*after=ReadRGBA(tinted);
        const unsigned char *a=before.bytes,*b=after.bytes;
        for(unsigned i=0;i<6;i++) {
            assert(a[i*4+3]==b[i*4+3]);
            if(!a[i*4+3])continue;
            double source=(.30*a[i*4]+.59*a[i*4+1]+.11*a[i*4+2])/a[i*4+3];
            double output=(.30*b[i*4]+.59*b[i*4+1]+.11*b[i*4+2])/b[i*4+3];
            assert(fabs(source-output)<0.012);
        }
        assert(b[0]==0&&b[1]==0&&b[2]==0);
        assert(b[12]==255&&b[13]==255&&b[14]==255);
        assert(b[5]>b[4]&&b[5]>b[6]);
        assert(b[20]==0&&b[21]==0&&b[22]==0&&b[23]==0);
        assert([before isEqual:ReadRGBA(original)]); // input artwork stays intact
        assert(!LaraClockTintImage(original,-1,0,0));
        CGImageRelease(tinted);CGImageRelease(original);CGContextRelease(ctx);CGColorSpaceRelease(space);
        assert(argc == 2);
        NSString *assetRoot = [NSString stringWithUTF8String:argv[1]];
        unsigned assets = 0, frames = 0;
        for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:assetRoot error:nil]) {
            if (![name hasSuffix:@".gif"]) continue;
            NSURL *url = [NSURL fileURLWithPath:[assetRoot stringByAppendingPathComponent:name]];
            CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
            assert(source && CGImageSourceGetCount(source));
            for (size_t frame = 0; frame < CGImageSourceGetCount(source); frame++) {
                CGImageRef input = CGImageSourceCreateImageAtIndex(source, frame, NULL);
                CGImageRef output = LaraClockTintImage(input, 0.9, 0.2, 0.7);
                assert(output && CGImageGetWidth(input) == CGImageGetWidth(output));
                assert(CGImageGetHeight(input) == CGImageGetHeight(output));
                NSData *inputData = ReadRGBA(input), *outputData = ReadRGBA(output);
                assert(inputData.length == outputData.length);
                const unsigned char *inBytes = inputData.bytes, *outBytes = outputData.bytes;
                for (NSUInteger pixel = 0; pixel < inputData.length; pixel += 4)
                    assert(inBytes[pixel + 3] == outBytes[pixel + 3]);
                CGImageRelease(input); CGImageRelease(output); frames++;
            }
            CFRelease(source); assets++;
        }
        assert(assets == 22);
        printf("Artwork coverage: %u GIFs, %u frames; dimensions and alpha preserved.\n", assets, frames);
        puts("Clock tint passed: shading, black/white details, hue, exact alpha, transparent background, immutable input, invalid-color rejection.");
    }
    return 0;
}
