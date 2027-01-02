Shader "PixelArt/Surface"
{
    Properties
    {
        _BaseMap ("Base map", 2D) = "white" {}
        [HDR] _BaseColor ("Tint",Color) = (1,1,1,1)
        _Motion ("Wind", Range(0,2)) = 0
        _FlexHeight ("Wind height in metres (0 uses vertex alpha)", Range(0,8)) = 0
        _UpNormal ("Upward normal bias", Range(0,0.95)) = 0
        [Toggle] _UseEmissionMask ("Use UV1.y for emission", Float) = 0
        [HDR] _Emission ("Emission", Color) = (0,0,0,1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull Off
        HLSLINCLUDE
        #pragma shader_feature _PIXEL_BASIC_VIEW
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
