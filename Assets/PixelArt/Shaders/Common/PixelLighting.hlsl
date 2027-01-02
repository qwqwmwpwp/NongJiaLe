#ifndef PIXEL_SURFACE_INCLUDED
#define PIXEL_SURFACE_INCLUDED
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
#include "PixelWind.hlsl"
#include "PixelGroups.hlsl"

float3 _LightDirection;
float4 _PASun, _PAAmbient, _PAShade, _PARamp;
float3 _PACameraRight, _PACameraUp;
TEXTURE2D(_BaseMap);
SAMPLER(sampler_BaseMap);
CBUFFER_START(UnityPerMaterial)
    float4 _BaseMap_ST;
    #ifndef PA_WATER
        float4 _BaseColor;
        float _Motion;
    #endif
    #ifdef PA_FOLIAGE
        float _Billboard, _RootMix;
        float4 _RootColor;
    #elif defined(PA_WATER)
        float4 _Deep, _Shallow;
    #else
        float4 _Emission;
        float _UpNormal, _UseEmissionMask, _FlexHeight;
    #endif
CBUFFER_END

#ifdef PA_WATER
float4 _Wake[8];
float _WakeCount;
#include "Water.hlsl"
#endif

struct Model
{
    float4 vertex : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
    float2 aux : TEXCOORD1;
    float4 color : COLOR;
    UNITY_VERTEX_INPUT_INSTANCE_ID
};
struct Surface
{
    float4 clipPos : SV_POSITION;
    float3 world : TEXCOORD0;
    float3 normal : TEXCOORD1;
    float2 uv : TEXCOORD2;
    float4 paint : TEXCOORD3;
};

// 主光、深度、阴影共用变形和裁剪，面片方向以观察相机为准。
Surface TransformSurface(Model v)
{
    UNITY_SETUP_INSTANCE_ID(v);
    Surface o;
    float3 p = TransformObjectToWorld(v.vertex.xyz);
    float3 n = TransformObjectToWorldNormal(v.normal);
    #ifdef PA_FOLIAGE
    if (_Billboard > .5)
    {
        float2 d = (v.uv - .5) * v.aux.x;
        float3 center = TransformObjectToWorld(v.vertex.xyz - float3(d, 0));
        float scale = length(TransformObjectToWorldDir(float3(1,0,0), false));
        p = center + (_PACameraRight * d.x + _PACameraUp * d.y) * scale;
    }
    #endif
    #if !defined(_PIXEL_BASIC_VIEW) && !defined(PA_WATER)
        float weight = v.color.a;
        #if !defined(PA_FOLIAGE)
            // 普通立体植物可按局部高度弯曲，无需额外顶点数据。
            if (_FlexHeight > 0) weight = saturate(v.vertex.y / _FlexHeight);
        #endif
        float displacement = wind(p) * _Motion * weight;
        p.xz += _PAWind.xy * displacement;
        #if defined(PA_FOLIAGE)
            p.y += length(_PAWind.xy) * displacement * .4 * _Billboard;
        #endif
    #endif
    #if !defined(PA_WATER) && !defined(PA_FOLIAGE) && !defined(_PIXEL_BASIC_VIEW)
        n = normalize(n + float3(0, _UpNormal * step(1, _PARamp.x), 0));
    #endif
    o.world = p;
    o.normal = n;
    o.clipPos = TransformWorldToHClip(p);
    o.uv = TRANSFORM_TEX(v.uv, _BaseMap);
    #ifdef PA_WATER
        o.paint = 1;
    #else
        o.paint = float4(SRGBToLinear(v.color.rgb) * _BaseColor.rgb, v.aux.y);
    #endif
    return o;
}

Surface ShadowVertex(Model v)
{
    Surface o = TransformSurface(v);
    o.clipPos = TransformWorldToHClip(ApplyShadowBias(o.world, o.normal, _LightDirection));
    #if UNITY_REVERSED_Z
        o.clipPos.z = min(o.clipPos.z, UNITY_NEAR_CLIP_VALUE);
    #else
        o.clipPos.z = max(o.clipPos.z, UNITY_NEAR_CLIP_VALUE);
    #endif
    return o;
}

float4 ReadSurface(float2 uv)
{
    float4 tex = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, uv);
    #if defined(PA_FOLIAGE)
        clip(tex.a - .5);
    #endif
    return tex;
}

half4 SurfaceDepth(Surface i) : SV_Target
{
    ReadSurface(i.uv);
    return 0;
}

float3 BasePaint(Surface i, float4 tex)
{
    float3 color = tex.rgb * i.paint.rgb;
    #if defined(PA_WATER)
        color = _Shallow.rgb;
    #elif defined(PA_FOLIAGE)
        // 图集的深色茎叶和浅色花瓣共用一张裁剪面片。
        color = lerp(color, _RootColor.rgb, _RootMix * saturate(1 - i.uv.y * 1.45));
    #endif
    return color;
}

half4 SurfaceNormals(Surface i) : SV_Target
{
    float4 tex = ReadSurface(i.uv);
    float group = 0;
    // URP Forward 法线附件的 A 通道可精确保存 0～127，不参与透明混合。
    if (_PARamp.z > 0)
    {
        float3 paint = BasePaint(i, tex);
        #ifdef PA_WATER
            paint = tex.r < .22 ? _Shallow.rgb : _Deep.rgb;
        #endif
        group = PaintGroup(paint);
    }
    return half4(normalize(i.normal), group / 127);
}

half4 SurfaceColor(Surface i) : SV_Target
{
    float4 tex = ReadSurface(i.uv);
    float3 n = normalize(i.normal);
    Light sun = GetMainLight(TransformWorldToShadowCoord(i.world));
    float3 color = BasePaint(i, tex);
    float ndl = dot(n, sun.direction);
    half4 basic = half4(color * (.72 + .32 * ndl), 1);
    #if defined(_PIXEL_BASIC_VIEW)
        return basic;
    #else
        if (_PARamp.x == 0) return basic;
        float sky = _PASun.a * (.4 + .6 * cloud(i.world, sun.direction));
        #if defined(PA_WATER)
            return half4(water(i.world, tex.r * 2, sun.shadowAttenuation, sky), 1);
        #else
            float strength = saturate(ndl * .74 + .26);
            float bands = max(_PARamp.x - 1, 1);
            float ramp = floor(strength * bands + .35) / bands;
            float visibility = lerp(_PARamp.y, 1, sun.shadowAttenuation) * sky;
            float3 ambient = lerp(_PAShade.rgb, _PAAmbient.rgb, saturate(n.y * .65 + .48));
            float3 result = color * (ambient + _PASun.rgb * ramp * visibility);
            #ifdef PA_FOLIAGE
                float rim = smoothstep(.47, .89, 1 - abs(dot(n, GetWorldSpaceNormalizeViewDir(i.world))));
                result += _Billboard * color * rim * strength * _PASun.rgb * .36 * sky;
            #else
                result += _Emission.rgb * lerp(1, saturate(i.paint.a), _UseEmissionMask);
            #endif
            return half4(result, 1);
        #endif
    #endif
}
#endif
