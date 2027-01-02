Shader "PixelArt/Transparent"
{
    Properties { [Toggle] _Drift ("Free drift", Float) = 0 }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "Queue"="Transparent" "RenderType"="Transparent" }
        Pass
        {
            Cull Off ZTest LEqual ZWrite Off Blend SrcAlpha OneMinusSrcAlpha
            // 每个采样点只接受一层粒子，避免烟片交叠合成更多透明度。
            Stencil { Ref 1 ReadMask 1 WriteMask 1 Comp NotEqual Pass Replace }
            HLSLPROGRAM
            #pragma shader_feature _PIXEL_BASIC_VIEW
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "../Common/PixelWind.hlsl"

            CBUFFER_START(UnityPerMaterial)
            float _Drift;
            CBUFFER_END
            struct V
            {
                float4 positionCS:SV_POSITION;
                float2 uv:TEXCOORD0;
                float opacity:TEXCOORD1;
                float shade:TEXCOORD2;
            };
            V vert(float3 pos:POSITION,float2 uv:TEXCOORD0)
            {
                #if defined(_PIXEL_BASIC_VIEW)
                // 烟和浮尘只用于气氛，基础预览将所有顶点移到裁剪范围外。
                V hidden = (V)0;
                hidden.positionCS = float4(2,2,0,1);
                return hidden;
                #else
                V o;
                float2 d=uv-.5;
                float3 p;
                float size;
                if(_Drift>.5)
                {
                    p=TransformObjectToWorld(pos);
                    float t=_Time.y*.63;
                    float r=hash21(floor(p.xz*2));
                    p+=float3(.686*sin(t+1.286*p.z),.269*sin(t*1.274+r*14),.474*cos(t+1.509*p.x));
                    size=0;
                    o.opacity=pow(saturate(.516+.484*sin(r*73.36+t*2.706)),4);
                    o.shade=1;
                }
                else
                {
                    float k=round(pos.y-uv.y);
                    float t=frac(_Time.y*.188+k*.0625);
                    p=TransformObjectToWorld(float3(0,0,0));
                    p.x-=t*t*1.653+t*.489;
                    p.z+=.29*t*sin(5*t+_Time.y);
                    p.y+=t*2.765;
                    p.x+=.137*t*sin(14*t+_Time.y*1.4);
                    size=.302+t*.646;
                    o.opacity=pow(1-t,1.344)*.51;
                    o.shade=t;
                }
                p+=mul((float3x3)UNITY_MATRIX_I_V,float3(d*size,0));
                o.positionCS=TransformWorldToHClip(p);
                o.uv=d;
                return o;
                #endif
            }
            half4 frag(V i):SV_Target
            {
                float r=length(i.uv);
                if (_Drift > .5)
                {
                    clip(i.opacity - .42);
                    return half4(2.275, 1.784, .63, 1);
                }
                clip(i.opacity - .14);
                float a=atan2(i.uv.y,i.uv.x+.0001);
                float t=r+.042*sin(a*5+9*i.shade)+.06*sin(a*3);
                clip(.434-t);
                return half4(lerp(float3(.733,.783,.715),float3(1.037,.93,.715),step(.288,t)),.375);
            }
            ENDHLSL
        }
    }
}
