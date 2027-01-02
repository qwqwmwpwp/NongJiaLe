Shader "Hidden/PixelArt/Lighting"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" }
        Pass
        {
            Name "Pixel lighting"
            ZTest Always ZWrite Off Cull Off
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "../Common/PixelWind.hlsl"
            #include "../Common/PixelGroups.hlsl"

            TEXTURE2D_X(_Geometry);
            TEXTURE2D(_Sky);
            SAMPLER(sampler_Sky);
            float4 _Frame, _SkyTransform, _Outline, _Fog, _FogColor, _Shafts;

            // 颜色和几何来自同一组选中样本。仅在轮廓内侧与相邻表面的折角处描线。
            float Contour(float2 uv, float4 center)
            {
                const float2 offsets[4] = {float2(1,0), float2(-1,0), float2(0,1), float2(0,-1)};
                float depth = LinearDepthToEyeDepth(center.w);
                float edge = 0, crease = 0;
                [unroll] for (int i = 0; i < 4; i++)
                {
                    float2 q = uv + offsets[i] * _Frame.xy;
                    float4 neighbor = SAMPLE_TEXTURE2D_X_LOD(_Geometry, sampler_PointClamp, q, 0);
                    float delta = LinearDepthToEyeDepth(neighbor.w) - depth;
                    edge = max(edge, delta);
                    if (abs(delta) < .16)
                        crease = max(crease, 1 - dot(center.xyz, neighbor.xyz));
                }
                return max(.89 * smoothstep(.26, .69, edge), .46 * smoothstep(.57, .99, crease));
            }

            float SunShafts(float3 surface, float3 sun)
            {
                float3 towardEye = UNITY_MATRIX_I_V._m02_m12_m22;
                float reach = clamp((_PAWind.z * .68 - surface.y) / max(.2, towardEye.y), 0, _Shafts.z);
                if (reach <= 0) return 0;

                // 从可见表面向相机积分，云层和主光阴影共同决定每段的透光量。
                float stepLength = reach / max(1, _Shafts.y);
                float sum = 0;
                [loop] for (int j = 0; j < (int)_Shafts.y; j++)
                {
                    float3 p = surface + towardEye * ((j + .5) * stepLength);
                    float ray = smoothstep(.49, .93, cloud(p, sun));
                    float4 shadowUV = TransformWorldToShadowCoord(p);
                    shadowUV.w = 1; // 方向光为正交投影，齐次分量固定为 1。
                    sum += ray * MainLightRealtimeShadow(shadowUV);
                }
                return pow(saturate(sum * stepLength / max(.1, _Shafts.z)), 2.2);
            }

            half4 Frag(Varyings input) : SV_Target
            {
                float2 uv = input.texcoord;
                float4 resolved = SAMPLE_TEXTURE2D_X_LOD(_BlitTexture, sampler_PointClamp, uv, 0);
                float3 color = resolved.rgb;
                float4 g = SAMPLE_TEXTURE2D_X_LOD(_Geometry, sampler_PointClamp, uv, 0);
                if (g.w == UNITY_RAW_FAR_CLIP_VALUE)
                {
                    float2 skyUV = (uv - float2(.5, 1)) * _SkyTransform.xy + _SkyTransform.zw;
                    float3 sky = SAMPLE_TEXTURE2D_LOD(_Sky, sampler_Sky, skyUV, 0).rgb;
                    // 未指定天空贴图时用远雾色填充背景。
                    sky = lerp(sky, _FogColor.rgb, _FogColor.a);
                    float group = PaintGroup(sky);
                    return half4(color + sky * (1 - saturate(color.r)), _FogColor.a > 0 ? -group : group);
                }

                // 只覆盖部分像素的细枝等减轻描边，避免整格突然变暗。
                float group = floor(resolved.a * .5);
                float coverage = resolved.a - group * 2;
                float fog = smoothstep(_Fog.x, _Fog.y, LinearDepthToEyeDepth(g.w));
                float ink = _Fog.w * (1 - fog) * Contour(uv, g) * lerp(.3, 1, coverage);
                color *= lerp(float3(1, 1, 1), _Outline.rgb, ink);
                if (_Shafts.x > 0)
                {
                    float raw = g.w;
                    #if !UNITY_REVERSED_Z
                        raw = lerp(UNITY_NEAR_CLIP_VALUE, 1, raw);
                    #endif
                    float3 world = ComputeWorldSpacePosition(uv, raw, UNITY_MATRIX_I_VP);
                    float light = SunShafts(world, GetMainLight().direction);
                    color += float3(1, .67, .275) * light * _Shafts.x * lerp(1, .58, smoothstep(.21, .68, color.g));
                }
                return half4(lerp(color, _FogColor.rgb, fog * _Fog.z), group);
            }
            ENDHLSL
        }
    }
}
