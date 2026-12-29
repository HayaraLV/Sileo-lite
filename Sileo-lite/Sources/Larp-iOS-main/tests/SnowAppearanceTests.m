#import "../lara/Customization/SnowAppearance.h"
#import <QuartzCore/QuartzCore.h>
#import <assert.h>
#import <math.h>

int main(void) {
    @autoreleasepool {
        CGPoint position; CGSize area;
        for (double height = 568; height <= 1400; height += 208) {
            assert(LarpSnowEmitterGeometry(393, height, true, &position, &area));
            assert(fabs(position.y - area.height / 2) < .001);
            assert(fabs(position.y + area.height / 2 - height) < .001);
            assert(area.width >= 393);
            assert(LarpSnowEmitterGeometry(393, height, false, &position, &area));
            assert(position.y < 0 && area.height == 0);
        }
        assert(!LarpSnowEmitterGeometry(NAN, 852, true, &position, &area));
        assert(!LarpSnowEmitterGeometry(393, 852, true, NULL, &area));
        unsigned configurations = 0;
        for (double height = 568; height <= 1400; height += 208) {
            for (double density = 8; density <= 40; density += 8) {
                for (double speed = 25; speed <= 120; speed += 19) {
                    NSArray *settings = LarpSnowCellSettings(height, density, 4, speed);
                    assert(settings.count == 2);
                    double maximumParticles = 0;
                    for (NSDictionary *values in settings) {
                        CAEmitterCell *cell = [CAEmitterCell emitterCell];
                        [cell setValuesForKeysWithDictionary:values];
                        assert(cell.birthRate > 0 && cell.lifetime > 0);
                        assert(1 + cell.alphaSpeed * (cell.lifetime + cell.lifetimeRange) > .7);
                        assert(cell.velocity > 0 && cell.velocityRange < cell.velocity);
                        assert(fabs(cell.emissionLongitude - M_PI_2) < 1e-5);
                        maximumParticles += cell.birthRate * (cell.lifetime + cell.lifetimeRange);
                    }
                    assert(maximumParticles <= 480.01);
                    configurations++;
                }
            }
        }
        assert(!LarpSnowCellSettings(800, NAN, 4, 55));
        assert(!LarpSnowCellSettings(800, 20, -1, 55));
        assert(!LarpSnowCellSettings(0, 20, 4, 55));
        assert(!LarpSnowCellSettings(800, 20, 4, INFINITY));
        CGImageRef image = LarpCreateSnowflakeImage();
        assert(image && CGImageGetWidth(image) == 32 && CGImageGetHeight(image) == 32);
        unsigned char pixels[32 * 32 * 4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef ctx = CGBitmapContextCreate(pixels, 32, 32, 8, 128, space,
            (CGBitmapInfo)(kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast));
        assert(ctx); CGContextDrawImage(ctx, CGRectMake(0, 0, 32, 32), image);
        unsigned occupied = 0;
        for (unsigned y = 0; y < 32; y++) for (unsigned x = 0; x < 32; x++) {
            unsigned char *p = pixels + (y * 32 + x) * 4;
            if (x < 4 || y < 4 || x >= 28 || y >= 28) assert(p[3] == 0);
            if (p[3]) { assert(p[0] == p[1] && p[1] == p[2]); occupied++; }
        }
        assert(occupied > 40 && occupied < 300);
        NSMutableArray *cells = [NSMutableArray array];
        for (NSDictionary *values in LarpSnowCellSettings(852, 20, 4, 55)) {
            CAEmitterCell *cell = [[CAEmitterCell alloc] init];
            [cell setValuesForKeysWithDictionary:values];
            cell.contents = (__bridge id)image;
            [cells addObject:cell];
        }
        CGImageRelease(image);
        CAEmitterLayer *snow = [[CAEmitterLayer alloc] init];
        snow.emitterCells = cells;
        snow.emitterShape = kCAEmitterLayerLine;
        assert(snow.emitterCells.count == 2 && ((CAEmitterCell *)snow.emitterCells[0]).contents);
        CALayer *home = [CALayer layer], *background = [CALayer layer], *icons = [CALayer layer];
        [home addSublayer:background]; [home addSublayer:icons];
        [home addSublayer:snow]; snow.zPosition = 1000;
        assert(home.sublayers.lastObject == snow && snow.zPosition > icons.zPosition);
        [snow removeFromSuperlayer]; snow.zPosition = 0;
        [home insertSublayer:snow below:icons];
        assert(home.sublayers[0] == background && home.sublayers[1] == snow && home.sublayers[2] == icons);
        double parentTime = [home convertTime:CACurrentMediaTime() fromLayer:nil];
        snow.beginTime = parentTime - 2;
        double elapsed = [snow convertTime:parentTime fromLayer:home];
        assert(isfinite(elapsed) && fabs(elapsed - 2) < .001);
        [snow removeFromSuperlayer];
        assert(home.sublayers.count == 2 && home.sublayers[0] == background && home.sublayers[1] == icons);
        CGContextRelease(ctx); CGColorSpaceRelease(space);
        printf("Snow passed: %u settings combinations, particle cap, valid native cells, transparent texture, layer order/removal, full-height spawn area and lifetime visibility.\n", configurations);
    }
}
