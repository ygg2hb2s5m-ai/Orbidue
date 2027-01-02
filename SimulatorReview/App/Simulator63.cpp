#include <TargetConditionals.h>
#if TARGET_OS_SIMULATOR
// Generated from Dust63.metal. Rebuild with GenerateSoftware63.py.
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


#include "Fields63.h"

// Shared with the host. Geometry is measured in points (W,H are half extents).
// The compute pass evaluates each authored field once per carrier, amortising
// its trigonometry over every micrograin in its cell.
struct Seed63 {
    float4 xyuv, orbit, wind, clock, paint;
};
struct Ray63 {
    float4 base;       // lifted cell centre, local width and height
    float4 path;       // projected displacement, magnification, exposure
    float4 motion;     // velocity, streamline curl
    float4 colour;     // released colour, luminance
    float4 pigment;    // mixed surface tint, radius multiplier
    float4 rim;        // photon front strength, radius, age, time to extinction
    float4 brush;      // geometry, direction, tail, drift scale
    float4 grain;      // cell index, normalized trail axis, flare
};
inline float3 rgb63(uint c) {
    return float3(float((c>>16u)&255u),float((c>>8u)&255u),float(c&255u))/255.0f;
}
inline float score63(float ms,float4 clock,float end) {
    const float rate=560.0f/(clock.z-clock.x);
    if(ms<=clock.z) return 160.0f+max(0.0f,ms-clock.x)*rate;
    const float u=saturate((ms-clock.z)/(end-clock.z));
    return 720.0f+330.0f*ease45(u)+rate*(end-clock.z)*u*(1.0f-u)*(1.0f-u);
}

inline float4 face63(float ms,constant float4* p) {
    const float f=saturate(ms/p[2].y);
    if(p[4].z>0.0f) {
        const float up=ease45(f);
        return float4(p[1].xy-float2(0,4.0f*up),float2(1.0f+.025f*up));
    }
    const float a=1.0f-f, q=a*a*a;
    const float breath=1.0f+(p[3].z>0.0f?-.046f:.025f)*sin(M_PI_F*f);
    return float4(p[1].xy+p[5].xy*q,(1.0f+(p[5].zw-1.0f)*q)*breath);
}
inline float shoulder63(float x,float bound) {
    const float k=fabs(x)/bound-.68f;
    return k<=0.0f?x:sign(x)*bound*(.68f+.32f*k/(.32f+k));
}
inline void table63(thread Grain& g,thread const Scene& s,int theme,float t,
                    bool ambient,float2 centre,bool flyby) {
    const float flow=ease45(t/.58f);
    if(!ambient) {
        switch(theme/12) {
        case 0:
            g.X+=.18f*s.W*flow*(g.X/s.W-.7f*g.y/s.h);
            g.Y+=(.085f*g.X-.16f*g.Y)*flow;
            break;
        case 1:
            g.X+=flow*(.09f*g.X+.09f*s.W*g.jitter);
            g.Y-=flow*(.10f*g.Y+.108f*s.H*(1.0f-.46f*g.jitter));
            break;
        case 2:
            g.X+=flow*(s.W-centre.x);
            g.Y=g.Y*(1.0f-.28f*flow)+flow*(s.H-centre.y);
            break;
        case 3:
            g.X+=flow*(.26f*g.X+.12f*s.W*sin(g.phase+2.0f*t));
            g.Y+=flow*(.09f*s.H*sin(5.0f*g.u+t*3.0f+g.twirl)-.19f*g.Y);
            break;
        case 4:
            g.X+=flow*(.24f*g.X-.21f*g.Y);
            g.Y+=flow*(.095f*g.X-.25f*g.Y);
            break;
        default: {
            const float dx=g.X-g.x,dy=g.Y-g.y;
            g.Y+=flyby?flow*((theme==65?.364f:-.364f)*dx-dy)*.79f:-.22f*flow*dy;
            g.X+=.12f*flow*dx;
        }
        }
    }
    g.z*=1.0f+.25f*flow;
}

// Evaluate in absolute time, including the differential used by ion trails.
// No cross-frame reads. A skipped drawable or reused buffer cannot teleport
// a particle to a stale guide from a previous deletion.
inline float3 position63(thread const Seed63& a,thread Grain& g,thread const Scene& s,
                         float ms,constant float4* p) {
    const float age=max(0.0f,ms-a.clock.x);
    const float u=saturate(age/(p[3].x-a.clock.x));
    const float cue=score63(ms,p[2],p[3].x);
    const int theme=int(p[4].x);
    const bool ambient=a.clock.w>0.0f,table=p[4].z>0.0f;
    const float t=ambient?u:1.0f-pow(1.0f-u,p[3].y);
    const float4 face=face63(ms,p);
    if(ambient) {
        const float time=1.0f-pow(1.0f-u,2.7f);
        const float z=.26f*g.twirl*time,angle=g.phase+2.0f*t;
        const float2 drift=a.xyuv.xy*(1.0f-time)+p[0].xy*(1.0f+z)*
            (a.paint.zw*time+.19f*sin(M_PI_F*t)*float2(cos(angle),sin(angle)));
        g.X=drift.x; g.Y=drift.y; g.z=s.fov*z;
        g.power=(.82f+.23f*cos(8.0f*t+g.phase))*(theme==35?.86f*(1.0f-t):1.0f);
        g.zoom=.79f+.34f*g.speed;
        g.kind=0u;
    } else {
        authored(theme,s,g,t,cue);
        // The authored gravity path owns the entire pose once the blend
        // reaches zero. Skip a second well, turn and pull for both position
        // samples, including the very dense bipolar jet. The tail sample
        // evaluates its own time so it can still lie inside the blend.
        if(p[3].z>0.0f && t<.52f) {
            const float join=1.0f-ease45(t/.52f);
            const float2 well=p[1].zw, offset=well*(1.0f-ease45((cue-160.0f)/560.0f));
            const float2 d=a.xyuv.xy-well;
            const float angle=t*(theme==35?.72f:2.3f+g.speed*.7f);
            const float2 arc=d*cos(angle)+float2(-d.y,d.x)*sin(angle);
            const float2 pull=offset+arc*(1.0f-t*.82f);
            const float2 q=mix(float2(g.X,g.Y),pull,join)+(well-offset)*join*(1.0f-ease45(t/.23f));
            g.X=q.x; g.Y=q.y;
        }
    }
    if(table) table63(g,s,theme,t,ambient,face.xy,p[4].w>0.0f);
    g.z=max(-s.fov*.815f,g.z);
    const float scale=s.fov/(s.fov+g.z);
    float2 screen=face.xy+float2(g.X,g.Y)*scale*face.zw;
    if(table) {
        const float2 d=screen-p[0].xy;
        const float2 fit=float2(shoulder63(d.x,s.W*.94f),shoulder63(d.y,s.H*.84f));
        screen+=ease45(t/.38f)*(fit-d);
    }
    return float3(mix(face.xy+a.xyuv.xy*face.zw,screen,ease45(age/76.0f)),scale);
}

kernel void guide63(device const Seed63* seeds ,
                    device Ray63* rays ,
                    constant float4* p ,
                    uint i ) {
    if(i>=uint(p[7].w)) return;
    const Seed63 a=seeds[i];
    const float ms=p[7].x,age=ms-a.clock.x,end=p[3].x,release=p[2].w;
    Ray63 ray={};
    if(age<0.0f || ms>=end) { rays[i]=ray; return; }
    const bool ambient=a.clock.w>0.0f,gravity=p[3].z>0.0f,comet=p[3].w>0.0f;
    const bool table=p[4].z>0.0f,standard=p[7].z>0.0f;
    const Scene s={p[0].x,p[0].y,p[0].z,p[0].w,max(320.0f,p[0].z*1.19f)};
    Grain g={a.xyuv.x,a.xyuv.y,a.xyuv.z,a.xyuv.w,
             a.orbit.x,a.orbit.y,a.orbit.z,a.orbit.w,
             a.wind.x,a.wind.y,a.wind.z,a.wind.w,a.xyuv.x<0.0f?-1.0f:1.0f,
             uint(a.clock.y),a.clock.z>0.0f,
             a.xyuv.x,a.xyuv.y,0.0f,1.0f,1.0f,uint(a.paint.y),uint(p[6].w)};
    Grain earlier=g;
    const float3 screen=position63(a,g,s,ms,p);
    const float tail=saturate((ms-release)/(end-release));
    const bool linger=g.flare || g.z<-.16f*s.fov || comet || gravity;
    float exposure=(1.0f-ease45(linger?pow(tail,1.35f):tail))*saturate(g.power*
        (.32f+.85f*g.energy+(g.flare?.3f:0.0f)+.31f*max(0.0f,1.0f-age/70.0f))/
        (1.0f+max(0.0f,g.z/s.fov)*1.4f));
    exposure*=(1.0f-(table?.36f:.58f)*ease45(tail/.55f))*(ambient?.65f:1.0f);
    if(!table) {
        const float bottom=ease45((screen.y-2.0f*s.H+(standard?174.0f:122.0f))/64.0f);
        const float rail=standard?0.0f:ease45((screen.x-2.0f*s.W+115.0f)/54.0f);
        exposure*=1.0f-.82f*ease45((ms-release)/180.0f)*max(bottom,rail);
    }
    // Use the vertex visibility test before evaluating the second trajectory.
    // In particular, eclipse dust and each bead of the rim go dark at
    // different times, well before the last near-field glints disappear.
    if(exposure<=.002f) { rays[i]=ray; return; }
    const float4 face=face63(ms,p);
    const float2 origin=face.xy+face.zw*a.xyuv.xy;
    const float dt=min(age,comet && ms>release?52.0f:16.667f);
    const float2 before=position63(a,earlier,s,ms-dt,p).xy;
    const float2 velocity=clamp((screen.xy-before)*(16.667f/max(1.0f,dt))*ease45(age/76.0f),-10.0f,10.0f);
    const float time=ms*.002f;
    const float2 n=a.xyuv.xy*.033f+screen.xy*.006f;
    const float2 curl=float2(cos(n.y*1.68f+time+.86f*sin(n.x+time)),-sin(n.x*1.27f-time));
    const float3 pigment=rgb63(uint(a.paint.x));
    const float3 colour=ambient?(g.flare?rgb63(uint(p[6].z)):mix(rgb63(uint(p[6].x)),rgb63(g.tint),.38f)):rgb63(g.tint);
    const float front=table?(ms-p[2].z-20.0f)/360.0f:(ms-release+6.0f)/300.0f;
    const float pulse=gravity && int(p[4].x)!=35?sin(M_PI_F*saturate(front)):0.0f;
    const float radius=table?s.W*(.05f+.7f*front):s.w*(.041f+.25f*front);
    const float2 spacing=face.zw*sqrt((s.w*s.h)/p[7].w);
    ray.base=float4(origin,spacing);
    ray.path=float4(screen.xy-origin,screen.z,exposure);
    ray.motion=float4(velocity,curl);
    ray.colour=float4(mix(pigment,colour,ease45(age/76.0f)),g.energy);
    // All lanes in this carrier sample the same source colour. Compute
    // it once rather than fetching and unpacking the seed in every vertex.
    const float3 surface=mix(pigment,rgb63(uint(a.paint.y)),.59f-.29f*g.energy);
    ray.pigment=float4(surface,g.zoom);
    ray.rim=float4(pulse*pulse,radius,age,end-a.clock.x);
    ray.brush=float4(float(g.kind),g.phase+g.twirl*ms*.008f,p[8].y,gravity?.52f:comet?.81f:1.0f);
    const float2 axis=dot(velocity,velocity)>.01f?normalize(velocity):float2(1.0f,0.0f);
    ray.grain=float4(float(g.index),axis,g.flare?1.0f:0.0f);
    rays[i]=ray;
}

struct Light63 {
    float4 position ;
    float size ;
    float4 colour;
    float4 footprint;    // optical radius, defocus, crystal facets, streak ratio
    float2 direction;
};

// The particle id never depends on frame rate or the current frame number.
// This also allows drawing more lanes without changing the earlier samples.
inline uint hash63(uint n) {
    n=(n^(n>>16u))*0x7feb352du;
    n=(n^(n>>15u))*0x846ca68bu;
    return n^(n>>16u);
}

vertex Light63 spark63(device const Ray63* rays ,
                       constant float4* p ,
                       uint vertexID ) {
    Light63 out={};
    out.position=float4(3.0f,3.0f,0.0f,1.0f);
    out.size=1.0f;
    const uint lanes=uint(p[4].y);
    const uint i=vertexID / lanes;
    if(i>=uint(p[7].w)) return out;
    if(rays[i].path.w<=.002f) return out;
    const Ray63 ray=rays[i];

    const uint lane=vertexID-i*lanes;
    const uint random=hash63(uint(ray.grain.x)*113u+lane+uint(p[6].y));
    const float salt=float(random&255u)*(1.0f/255.0f);
    const float z=float((random>>8u)&255u)*(1.0f/255.0f);
    const float2 offset=float2(float((random>>16u)&255u),float(random>>24u))*(1.0f/255.0f)-.5f;
    const float age=ray.rim.z-20.0f*salt;
    if(age<0.0f) return out;
    const bool table=p[4].z>0.0f;
    const float life=saturate(age/max(1.0f,ray.rim.w-20.0f*salt));
    const float dep=clamp(ray.path.z*(.73f+.53f*z),.38f,1.72f);
    const float loosen=ease45(age/(90.0f+102.0f*salt));
    const float fly=1.0f-exp(-age*(.0027f+.0016f*z));
    const float scale=(.76f+.33f*z+.13f*salt)*loosen;
    float2 point=ray.base.xy+offset*ray.base.zw+ray.path.xy*scale;
    const float phase=salt*(2.0f*M_PI_F)+7.17f*z;
    const float ms=p[7].x,time=ms*.002f;
    const float2 dir=float2(cos(phase+time),sin(phase-time*.53f));
    const float spread=.65f+2.45f*salt+fly*(1.3f+smoothstep(.17f,.92f,life)*(3.1f+8.3f*z));
    const float slide=fly*(13.0f+7.0f*z)+3.6f;
    const float2 velocity=ray.motion.xy;
    const float tail=ray.brush.z;
    const float kind=ray.brush.x;
    const bool ribbon=kind==2.0f || kind==3.0f;
    point+=ray.brush.w*dep*fly*(ray.motion.zw*slide+dir*spread);
    point-=velocity*loosen*((.14f+.64f*salt)+(ribbon?.035f*tail*salt*salt:0.0f));
    const float heat=1.0f-smoothstep(14.0f,138.0f,age);
    const float energy=ray.colour.w;
    float shock=0.0f;
    if(ray.rim.x>0.0f && salt<.067f) {
        const float angle=phase+salt*25.0f;
        const float2 axis=float2(cos(angle),sin(angle)*(table?.34f:1.0f));
        point=mix(point,p[0].xy+axis*(ray.rim.y+2.6f*z),ray.rim.x);
        shock=ray.rim.x*.59f;
    }
    const float2 outer=p[0].xy*2.0f;
    const float edge=min(min(point.x,outer.x-point.x),min(point.y,outer.y-point.y-(table?14.0f:0.0f)));
    if(edge<=0.0f) return out;
    const float after=(ms-p[2].w)/(p[3].x-p[2].w);
    const float alive=(1.0f-smoothstep(.5f+.36f*z,1.0f,life))*(1.0f-smoothstep(.51f,1.0f,after));
    float alpha=min(.97f,(ray.path.w+.14f*heat+shock)*alive*(.4f+.62f*z+.28f*energy)*1.14f);
    alpha*=ease45(edge/(table?24.0f:10.0f));
    if(alpha<.002f) return out;

    const float3 tint=mix(ray.pigment.rgb,ray.colour.rgb,.27f+.44f*fly);
    const float shimmer=(kind==1.0f?.11f*fabs(cos(ray.brush.y+phase)):0.0f);
    const float3 colour=mix(tint,float3(.94f,.93f,1.0f),min(.48f,(heat+shock)*(.13f+.22f*energy)+shimmer));
    const float diameter=(.26f+.4f*salt+.22f*energy+.06f*heat)*sqrt(dep)*(.85f+.15f*ray.pigment.w);
    const float pixels=clamp(diameter,table?.25f:.22f,table?.85f:.94f)*p[7].y;
    const float bokeh=smoothstep(1.14f,1.72f,dep)*smoothstep(.12f,.55f,life)*p[8].x;
    const float facets=kind==1.0f?1.0f:kind==5.0f?.62f:0.0f;
    const float aspect=ribbon?1.0f+min(1.2f,.028f*tail):1.0f;
    float2 direction=float2(1.0f,0.0f);
    if(ribbon) direction=ray.grain.yz;
    if(facets>0.0f) direction=float2(cos(ray.brush.y+phase),sin(ray.brush.y+phase));

    out.size=max(1.0f,ceil(pixels+1.0f));
    out.footprint=float4(.5f*pixels/out.size,saturate(bokeh+(kind==4.0f?.32f:0.0f)),facets,aspect);
    out.colour=float4(colour,alpha*min(1.0f,pixels*1.8f));
    out.direction=direction;
    out.position=float4(point/p[0].xy*float2(1.0f,-1.0f)+float2(-1.0f,1.0f),0.0f,1.0f);
    return out;
}

fragment float4 light63(Light63 in ,float2 uv ) {
    const float2 q=uv-.5f;
    const float4 brush=in.footprint;
    // A round point already uses the unit axes. Only a stretched tail
    // or a faceted brush needs the rotation and the diamond distance.
    float2 d=q;
    if(brush.w!=1.0f || brush.z!=0.0f) {
        const float2 axis=in.direction;
        d=abs(float2(dot(q,axis),dot(q,float2(-axis.y,axis.x))*brush.w));
    }
    const float radial=length(d);
    const float distance=brush.z==0.0f?radial:mix(radial,d.x+d.y,brush.z*.72f);
    float coverage=1.0f-smoothstep(max(0.0f,brush.x-.19f),brush.x+.19f,distance);
    if(brush.y>0.0f) {
        const float halo=exp(-18.0f*radial*radial)*min(1.0f,brush.x*4.0f);
        coverage=mix(coverage,halo,.47f*brush.y);
    }
    const float alpha=coverage*in.colour.a;
    return float4(in.colour.rgb*alpha,alpha);
}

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

#endif
#include <cstring>

// Write R8 (Metal) or premultiplied black RGBA (CA fallback). WebKit
// supplies an ordered release time for each texel; only the four or five
// transition phases need smoothstep, the rest are fully opaque or clear.
template<int stepBytes> static void bakeTiles68(const float *grid,float lift,float sweep,unsigned char *rgba) {
    constexpr int cols=224, rows=134, tileW=cols+2, tileH=rows+2, stride=8*tileW;
    if(!grid || !rgba || !(sweep>lift)) return;
    const double duration=double(sweep)-lift;
    const double step=duration/63.0, feather=37.0*duration/560.0;
    for(int k=0;k<64;++k) {
        unsigned char *tile=rgba+stepBytes*((k/8)*tileH*stride+(k%8)*tileW);
        const double time=lift+k*step;
        const double low=time-feather*.5, high=time+feather*.5;
        for(int j=0;j<rows;++j) {
            const float *src=grid+j*cols;
            unsigned char *row=tile+stepBytes*(j+1)*stride;
            for(int i=0;i<cols;++i) {
                unsigned char alpha=0;
                if(k==0 || (k!=63 && src[i]>=high)) alpha=255;
                else if(k!=63 && src[i]>low) {
                    const double x=.5+(double(src[i])-time)/feather;
                    alpha=static_cast<unsigned char>(255.0*(x*x*(3.0-2.0*x))+.5);
                }
                row[stepBytes*(i+2)-1]=alpha;
            }
            row[stepBytes-1]=row[2*stepBytes-1];
            row[stepBytes*(cols+2)-1]=row[stepBytes*(cols+1)-1];
        }
        std::memcpy(tile,tile+stepBytes*stride,stepBytes*tileW);
        std::memcpy(tile+stepBytes*(rows+1)*stride,tile+stepBytes*rows*stride,stepBytes*tileW);
    }
}

extern "C" void bakeMask63(const float *grid,float lift,float sweep,unsigned char *rgba) {
    bakeTiles68<4>(grid,lift,sweep,rgba);
}
// The CA fallback uses premultiplied black. Preserve every existing
// phase and its replicated one-pixel gutters, including fractional edges.
extern "C" void expandMask76(const unsigned char *alpha, unsigned char *rgba) {
    if(!alpha || !rgba) return;
    for(int i=0; i<1808*1088; ++i) {
        rgba[i*4]=rgba[i*4+1]=rgba[i*4+2]=0;
        rgba[i*4+3]=alpha[i];
    }
}

extern "C" void bakeAlpha68(const float *grid,float lift,float sweep,unsigned char *alpha) {
    bakeTiles68<1>(grid,lift,sweep,alpha);
}
