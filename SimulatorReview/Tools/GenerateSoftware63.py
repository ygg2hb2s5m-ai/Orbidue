#!/usr/bin/env python3
"""Build a Clang C++ CPU implementation of the same MSL carrier and point program.

Run python3 Tools/GenerateSoftware63.py from the project root to refresh the
guarded section of App/Simulator63.cpp. Pass a Metal input path and optional
standalone output path for offline comparisons with Fields63.h on the include path.
"""
import re
import sys
from pathlib import Path

PREFIX = r"""// Generated from Dust63.metal. Rebuild with GenerateSoftware63.py.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>

namespace {
using namespace std;
using uint=unsigned;
using float2=float __attribute__((ext_vector_type(2)));
using float3=float __attribute__((ext_vector_type(3)));
using float4=float __attribute__((ext_vector_type(4)));
using uchar4=unsigned char __attribute__((ext_vector_type(4)));

#ifndef M_PI_F
#define M_PI_F 3.14159265358979323846f
#endif
inline float2 vec2(float f){return float2{f,f};}
inline float2 vec2(float a,float b){return float2{a,b};}
inline float3 vec3(float2 a,float b){return float3{a.x,a.y,b};}
inline float3 vec3(float a,float b,float c){return float3{a,b,c};}
inline float4 vec4(float a,float b,float c,float d){return float4{a,b,c,d};}
inline float4 vec4(float2 a,float2 b){return float4{a.x,a.y,b.x,b.y};}
inline float4 vec4(float2 a,float b,float c){return float4{a.x,a.y,b,c};}
inline float4 vec4(float a,float2 b,float c){return float4{a,b.x,b.y,c};}
inline float4 vec4(float3 a,float b){return float4{a.x,a.y,a.z,b};}
inline float clamp(float x,float a,float b){return min(b,max(a,x));}
inline float2 clamp(float2 x,float a,float b){return vec2(clamp(x.x,a,b),clamp(x.y,a,b));}
inline float saturate(float t){return clamp(t,0.f,1.f);}
template<typename T> inline T mix(T a,T b,float x){return a+(b-a)*x;}
inline float smoothstep(float a,float b,float x){float f=saturate((x-a)/(b-a));return f*f*(3.f-2.f*f);}
inline float sign(float x){return x>0.f?1.f:x<0.f?-1.f:0.f;}
inline float dot(float2 x,float2 y){return x.x*y.x+x.y*y.y;}
inline float length(float2 x){return sqrt(dot(x,x));}
inline float2 abs(float2 x){return vec2(fabs(x.x),fabs(x.y));}
inline float2 normalize(float2 x){return x/length(x);}

#define float2(...) vec2(__VA_ARGS__)
#define float3(...) vec3(__VA_ARGS__)
#define float4(...) vec4(__VA_ARGS__)
#define thread
#define constant const
#define device
#define kernel static
#define vertex inline
#define fragment inline
"""

SUFFIX = r"""
#undef thread
#undef constant
#undef device
#undef kernel
#undef vertex
#undef fragment
#undef float2
#undef float3
#undef float4

static_assert(sizeof(Seed63)==80 && sizeof(Ray63)==128,"Seed / guide ABI mismatch");

// At the point centre the fragment is premultiplied RGBA. Convert to BGRA
// and blend on the fly without allocating a second floating-point surface.
inline void composite63(unsigned char *dst,float4 rgba) {
    if(rgba.w < 0.5f/255.0f) return;
    uchar4 bg;
    memcpy(&bg,dst,4);
    float4 pixel=rgba.bgra*255.0f+__builtin_convertvector(bg,float4)*(1.0f-rgba.w);
    uchar4 result=__builtin_convertvector(pixel+.5f,uchar4);
    memcpy(dst,&result,4);
}

inline void raster63(const Light63& v,unsigned char *pixels,int width,int height,int stride) {
    if(v.colour.w<=0.0f) return;
    const float cx=(v.position.x+1.0f)*(.5f*width);
    const float cy=(1.0f-v.position.y)*(.5f*height);
    const float r=.5f*v.size;
    const int left=max(0,int(cx-r+.5f)), right=min(width,int(cx+r+.5f));
    const int top=max(0,int(cy-r+.5f)), bottom=min(height,int(cy+r+.5f));
    const float inv=1.0f/v.size;
    for(int y=top;y<bottom;++y) {
        unsigned char *row=pixels+size_t(y)*stride;
        const float u=(float(y)+.5f-cy)*inv+.5f;
        for(int x=left;x<right;++x) {
            const float2 uv=vec2((float(x)+.5f-cx)*inv+.5f,u);
            composite63(row+4*x,light63(v,uv));
        }
    }
}
} // anonymous namespace

extern "C" void render63(const float *seeds,const float *params,unsigned char *pixels,
                         int width,int height,int strideBytes) {
    if(!pixels || width<=0 || height<=0 || strideBytes<=0 || width>strideBytes/4) return;
    if(width*4==strideBytes) memset(pixels,0,size_t(height)*strideBytes);
    else for(int y=0;y<height;++y) memset(pixels+size_t(y)*strideBytes,0,width*4);
    if(!seeds || !params) return;
    alignas(16) float4 p[9];
    memcpy(p,params,sizeof(p));
    if(!(p[7].w>=1 && p[7].w<=2100 && p[4].y>=1 && p[4].y<=48 &&
         p[0].x>0 && p[0].y>0 && p[7].x>=p[2].x && p[7].x<p[3].x)) return;
    const unsigned count=unsigned(p[7].w), lanes=unsigned(p[4].y);
    p[7].y=float(width)/(2.0f*p[0].x);
    for(unsigned i=0;i<count;++i) {
        // Dispatch one carrier at a time. Only the seed and the current ray
        // are live. Their stable cell index supplies every micrograin hash.
        Seed63 seed;
        Ray63 ray;
        memcpy(&seed,seeds+20*i,sizeof(seed));
        if(seed.clock.x>p[7].x) continue;
        guide63(&seed,&ray,p,0);
        if(ray.path.w<=.002f) continue;
        for(unsigned lane=0;lane<lanes;++lane)
            raster63(spark63(&ray,p,lane),pixels,width,height,strideBytes);
    }
}
"""

def generate(src):
    # The optional compositing pass at the end of the library is GPU-only.
    src = src.partition('\n#ifdef __METAL_VERSION__')[0].rstrip()+'\n'
    code = src.replace('#include <metal_stdlib>', '').replace('using namespace metal;', '')
    code = re.sub(r'\[\[[^\]]+\]\]', '', code)
    code = '\n'.join(line.rstrip() for line in code.split('\n'))
    if not all(entry in code for entry in ('kernel void guide63(', 'vertex Light63 spark63(', 'fragment float4 light63(')):
        raise ValueError('Metal entry points changed')
    return PREFIX + code + SUFFIX


if __name__ == '__main__':
    root = Path(__file__).resolve().parent.parent
    metal = Path(sys.argv[1]) if len(sys.argv)>1 else root/'App/Dust63.metal'
    dest = Path(sys.argv[2]) if len(sys.argv)>2 else metal.with_name('Simulator63.cpp')
    output = generate(metal.read_text(encoding='utf-8'))
    if dest.name == 'Simulator63.cpp':
        # Device and simulator share the handwritten mask builder below
        # this guard. Refuse to overwrite it if the file has been reorganised.
        existing = dest.read_text(encoding='utf-8')
        begin = existing.index('#if TARGET_OS_SIMULATOR\n') + len('#if TARGET_OS_SIMULATOR\n')
        end = existing.index('#endif\n#include <cstring>', begin)
        if 'void bakeMask63(' not in existing[end:]:
            raise ValueError('Simulator63.cpp mask builder missing')
        output = existing[:begin] + output + '\n' + existing[end:]
    dest.write_text(output, encoding='utf-8')
