Shader "PixelArt/Water"
{
    Properties
    {
        _BaseMap ("Bank distance (linear)", 2D) = "white" {}
        _Deep ("Deep",Color) = (.093,.507,.578,1)
        _Shallow ("Shallow",Color) = (.248,.811,.742,1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull Off
        HLSLINCLUDE
        #pragma shader_feature _PIXEL_BASIC_VIEW
        #define PA_WATER
        #include "../Common/PixelLighting.hlsl"
        ENDHLSL
        Pass
        {
            Tags { "LightMode"="UniversalForwardOnly" }
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex TransformSurface
            #pragma fragment SurfaceColor
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile_instancing
            ENDHLSL
        }
        Pass
        {
            Tags { "LightMode"="DepthNormals" }
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex TransformSurface
            #pragma fragment SurfaceNormals
            #pragma multi_compile_instancing
            ENDHLSL
        }
        Pass
        {
            Tags { "LightMode"="DepthOnly" }
            ColorMask 0
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex TransformSurface
            #pragma fragment SurfaceDepth
            #pragma multi_compile_instancing
            ENDHLSL
        }
        Pass
        {
            Tags { "LightMode"="ShadowCaster" }
            ColorMask 0
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex ShadowVertex
            #pragma fragment SurfaceDepth
            #pragma multi_compile_instancing
            ENDHLSL
        }
    }
}
