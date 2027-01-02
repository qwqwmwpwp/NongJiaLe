Shader "Hidden/PixelArt/Resolve"
{
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" }
        Pass
        {
            Name "Pixel resolve"
            Cull Off ZWrite Off ZTest Always
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Resolve
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareNormalsTexture.hlsl"

            #include "../Common/PixelGroups.hlsl"
            TEXTURE2D(_PAShades);
            TEXTURE2D_X(_BaseGroups);
            float _PixelSize;
            float4 _PARamp;
            float3 Pigment(float id)
            {
                return LOAD_TEXTURE2D(_PAShades, int2(3, (int)id - 1)).rgb;
            }

            float2 _Grid;
            float4 _ResolveParams; // 深度差（逻辑像素）、法线点积、色差、边缘保留强度

            struct PointData
            {
                float3 color;
                float3 tone;
                float4 surface; // 世界法线、设备深度
                float depth;
                float group;
            };
            struct Pixel
            {
                half4 color : SV_Target0;
                half4 surface : SV_Target1;
            };

            PointData ReadPoint(uint2 p)
            {
                PointData s;
                s.color = LOAD_TEXTURE2D_X(_BlitTexture, p).rgb;
                s.tone = sqrt(max(0, s.color));
                float4 normals = LOAD_TEXTURE2D_X(_CameraNormalsTexture, p);
                s.surface = float4(normals.xyz, LoadSceneDepth(p));
                // 共用材质从法线附件取色组，普通材质从其未受光的底色中取。
                float id = round(saturate(normals.a) * 127);
                if (id == 0 && _PARamp.z > 0 && s.surface.w != UNITY_RAW_FAR_CLIP_VALUE)
                    id = round(LOAD_TEXTURE2D_X(_BaseGroups, p).r * 255);
                s.group = id <= _PARamp.z ? id : 0;
                s.depth = LinearDepthToEyeDepth(s.surface.w);
                return s;
            }

            // 与每个候选中心独立比较，防止相邻颜色首尾相连，把不同表面串进同一组。
            float Affinity(PointData a, PointData b)
            {
                bool skyA = a.surface.w == UNITY_RAW_FAR_CLIP_VALUE;
                bool skyB = b.surface.w == UNITY_RAW_FAR_CLIP_VALUE;
                if (skyA || skyB) return skyA && skyB ? 1 : 0;
                float dz = abs(a.depth - b.depth) / max(.00001, _PixelSize * _ResolveParams.x);
                float dn = (1 - dot(a.surface.xyz, b.surface.xyz)) / max(.001, 1 - _ResolveParams.y);
                float dc = length(a.tone - b.tone) / max(.001, _ResolveParams.z);
                return 1 - smoothstep(.65, 1.35, max(dz, max(dn, dc)));
            }

            float Sum(float4 x) { return dot(x, float4(1,1,1,1)); }

            void Consider(int index, float4 weights, float z, inout int best, inout float4 group, inout float depth)
            {
                float score = Sum(weights) - Sum(group);
                if (score > 0 || (score == 0 && z < depth))
                {
                    best = index;
                    group = weights;
                    depth = z;
                }
            }

            Pixel Resolve(Varyings input)
            {
                int2 cell = (int2)input.positionCS.xy;
                uint2 p = (uint2)cell * 2;
                PointData a = ReadPoint(p);
                PointData b = ReadPoint(p + uint2(1,0));
                PointData c = ReadPoint(p + uint2(0,1));
                PointData d = ReadPoint(p + uint2(1,1));
                float ab = Affinity(a,b), ac = Affinity(a,c), ad = Affinity(a,d);
                float bc = Affinity(b,c), bd = Affinity(b,d), cd = Affinity(c,d);
                int best = 0;
                float4 group = float4(1, ab, ac, ad);
                float depth = a.depth;
                Consider(1, float4(ab, 1, bc, bd), b.depth, best, group, depth);
                Consider(2, float4(ac, bc, 1, cd), c.depth, best, group, depth);
                Consider(3, float4(ad, bd, cd, 1), d.depth, best, group, depth);

                float3 mean = (a.tone + b.tone + c.tone + d.tone) * .25;
                // 明确位于前方的高反差孤点在四分之一的世界网格上保留，避免逐帧随机抖动。
                int2 grid = cell + (int2)_Grid;
                float4 single = 1 - step(.5, group);
                if (((grid.x + 2 * grid.y) & 3) == 0 && Sum(single) == 1)
                {
                    float front = dot(single, float4(a.depth, b.depth, c.depth, d.depth));
                    float3 detail = a.tone * single.x + b.tone * single.y + c.tone * single.z + d.tone * single.w;
                    if (front + _PixelSize * _ResolveParams.x < depth && length(detail - mean) > _ResolveParams.z)
                    {
                        best = (int)dot(single, float4(0,1,2,3));
                        group = single;
                    }
                }

                float count = Sum(group);
                float3 chosen = (a.color * group.x + b.color * group.y + c.color * group.z + d.color * group.w) / count;
                float4 raw = float4(a.surface.w, b.surface.w, c.surface.w, d.surface.w);
                // 平票时保留覆盖亮度，明确的主色组可获得更高权重。天空在光照阶段单独合成。
                if (!any(raw == UNITY_RAW_FAR_CLIP_VALUE))
                {
                    float contrast = length(sqrt(max(0, chosen)) - mean);
                    float strength = _ResolveParams.w * smoothstep(.04, .32, contrast);
                    // 亮度主要跟随覆盖，强色差边缘保留主色；小纹理不随每次投票跳变。
                    strength *= lerp(.30, 1, smoothstep(1.5, 3.3, count));
                    float3 delta = sqrt(max(0, chosen)) - mean;
                    float light = dot(delta, float3(.21, .72, .07));
                    float3 tone = max(0, mean + strength * (delta - .70 * light));
                    chosen = lerp(tone * tone, chosen, smoothstep(3, 4, count));
                }
                Pixel result;
                // 颜色与天空交界沿用胜出表面。编号与覆盖率打包，均用点采样。
                float id = best == 0 ? a.group : best == 1 ? b.group : best == 2 ? c.group : d.group;
                // 只有同一像素确实覆盖多种底色时，按面积合成底色再确定色组。
                float4 ids = float4(a.group, b.group, c.group, d.group);
                if (all(ids > 0) && any(ids != id) && !any(raw == UNITY_RAW_FAR_CLIP_VALUE))
                {
                    float3 pigment = (Pigment(a.group) + Pigment(b.group) + Pigment(c.group) + Pigment(d.group)) * .25;
                    id = PaintGroup(SRGBToLinear(pigment));
                }
                result.color = half4(chosen, id * 2 + count * .25);
                result.surface = best == 0 ? a.surface : best == 1 ? b.surface : best == 2 ? c.surface : d.surface;
                return result;
            }
            ENDHLSL
        }
    }
}
