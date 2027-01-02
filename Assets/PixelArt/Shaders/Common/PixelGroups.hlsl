#ifndef PIXEL_GROUPS_INCLUDED
#define PIXEL_GROUPS_INCLUDED
TEXTURE3D(_PAGroupMap);
SAMPLER(sampler_PAGroupMap);

float4 PaletteSample(float3 pigment)
{
    float3 coord = (saturate(LinearToSRGB(pigment)) * 63 + .5) / 64;
    return SAMPLE_TEXTURE3D_LOD(_PAGroupMap, sampler_PAGroupMap, coord, 0);
}

float PaintGroup(float3 pigment)
{
    return round(PaletteSample(pigment).a * 255);
}
#endif
