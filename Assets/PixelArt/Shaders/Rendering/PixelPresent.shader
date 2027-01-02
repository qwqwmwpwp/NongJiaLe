Shader "Hidden/PixelArt/Present"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" }
        Cull Off ZWrite Off ZTest Always
        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
        #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"
        float4 _Frame;
        float2 _Offset;
        float _Glow;
        #include "../Common/PixelGroups.hlsl"
        TEXTURE2D(_PAShades);
        float4 _PARamp;

        // 保持底色组不变。边线、雾、柔光和曝光只能影响组内明度。
        float3 Shade(float3 c, int row)
        {
            float3 lms = mul(float3x3(.41222147,.53633254,.05144599,
                                       .21190350,.68069955,.10739696,
                                       .08830246,.28171884,.62997870), c);
            float level = dot(pow(abs(lms), 1.0/3.0), float3(.21045426,.79361779,-.00407205));
            float4 a = LOAD_TEXTURE2D(_PAShades, int2(0,row));
            float4 b = LOAD_TEXTURE2D(_PAShades, int2(1,row));
            float4 bright = LOAD_TEXTURE2D(_PAShades, int2(2,row));
            return level * 2 < a.a + b.a ? a.rgb : level * 2 < b.a + bright.a ? b.rgb : bright.rgb;
        }

        float3 ReadLight(float2 uv)
        {
            return SAMPLE_TEXTURE2D_X_LOD(_BlitTexture, sampler_PointClamp, uv, 0).rgb;
        }

        // 在低分辨率下合成柔光、压缩高光、量化。最终放大阶段不再混合邻格。
        half4 Quantize(Varyings input) : SV_Target
        {
            float2 uv = input.texcoord;
            float4 light = SAMPLE_TEXTURE2D_X_LOD(_BlitTexture, sampler_PointClamp, uv, 0);
            float3 color = light.rgb;
            float3 bloom = 0;
            const float2 offsets[4] = {float2(2,1), float2(-1,2), float2(-2,-1), float2(1,-2)};
            [unroll] for (int i = 0; i < 4; i++)
                bloom += max(0, ReadLight(uv + offsets[i] * _Frame.xy) - float3(.68,.58,.51));
            color += bloom * (_Glow * .18);
            float2 radial = uv - .5;
            color *= 1 - .48 * dot(radial, radial) * step(0, light.a);
            float3 excess = max(color - .72, 0);
            float3 mapped = max(0, min(color, .72) + excess / (1 + 3.58 * excess));

            // LUT 使用未做颜色转换的 sRGB 字节，格点位置与编辑器烘焙严格对应。
            float id = abs(light.a);
            float3 swatch;
            if (_PARamp.z > 0)
            {
                if (id < 1 || id > _PARamp.z)
                    id = PaintGroup(mapped);
                swatch = Shade(mapped, (int)id - 1);
            }
            else swatch = PaletteSample(mapped).rgb;
            return half4(SRGBToLinear(swatch), 1);
        }

        half4 Scale(Varyings input) : SV_Target
        {
            float2 uv = (input.texcoord - .5) * (1 - 2 * _Frame.xy) + .5 + _Offset * _Frame.xy;
            return half4(ReadLight(uv), 1);
        }
        ENDHLSL
        Pass
        {
            Name "Palette"
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Quantize
            ENDHLSL
        }
        Pass
        {
            Name "Point scale"
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Scale
            ENDHLSL
        }
    }
}
