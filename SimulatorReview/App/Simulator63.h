#ifndef ORBIDUE_BRIDGE_63
#define ORBIDUE_BRIDGE_63
#include <TargetConditionals.h>
void expandMask76(const unsigned char *alpha, unsigned char *rgba);
void bakeAlpha68(const float *grid,float lift,float sweep,unsigned char *mask);
void bakeMask63(const float *grid,float lift,float sweep,unsigned char *mask);
#if TARGET_OS_SIMULATOR
void render63(const float *,const float *,unsigned char *,int,int,int);
#endif

#if TARGET_OS_SIMULATOR && defined(__OBJC__)
#import <Foundation/Foundation.h>
// Metal's presentation callback is absent in some simulator SDKs.
// Observe it only on runtimes which actually expose the public selectors.
@protocol OrbiduePresentation63 <NSObject>
- (void)addPresentedHandler:(void (^ _Nonnull)(id<OrbiduePresentation63> _Nonnull))handler;
@property(nonatomic, readonly) CFTimeInterval presentedTime;
@end
static inline void observe63(id _Nonnull object, void (^ _Nonnull report)(double)) {
    id<OrbiduePresentation63> drawable = object;
    if (![drawable respondsToSelector:@selector(addPresentedHandler:)] ||
        ![drawable respondsToSelector:@selector(presentedTime)]) return;
    [drawable addPresentedHandler:^(id<OrbiduePresentation63> shown) {
        if (shown.presentedTime > 0) report(shown.presentedTime);
    }];
}
#endif
#endif
