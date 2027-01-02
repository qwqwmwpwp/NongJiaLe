#ifndef PIXEL_WIND
#define PIXEL_WIND

float4 _PAWind; // XZ 风力、云层高度
// 在世界空间同一层云面取样，地面云影和光柱共用形状、风向与时间。
float hash21(float2 p)
{
    float3 p3 = frac(p.xyx * float3(.1031,.1030,.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return frac((p3.x + p3.y) * p3.z);
}

float field(float2 p)
{
    float2 a = floor(p), b = frac(p);
    b = b*b*(3-2*b);
    return lerp(lerp(hash21(a),hash21(a+float2(1,0)),b.x),
                lerp(hash21(a+float2(0,1)),hash21(a+1),b.x), b.y);
}

float cloud(float3 p, float3 lightDir)
{
    float2 q = (p.xz + (_PAWind.z-p.y) * lightDir.xz / max(.18,lightDir.y)) * .146;
    q += float2(3.8,1.3) - _Time.y*_PAWind.xy*.30;
    float t = .72*field(q)+.28*field(2.78*q+17.5);
    return smoothstep(.285,.64,t);
}

float wind(float3 p)
{
    float t = _Time.y;
    return .49*sin(p.x*1.6+p.z*.72-t*2.05) + .33*sin(.92*p.z-t*1.4+.37*p.x) +
           .18*cos(p.x*3.6-t*3.91+2.37*p.z);
}
#endif
