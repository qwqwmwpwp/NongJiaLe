Shader "PixelArt/Foliage"
{
    Properties
    {
        _BaseMap ("Base map", 2D) = "white" {}
        [HDR] _BaseColor ("Tint",Color) = (1,1,1,1)
        _Motion ("Wind × vertex alpha",Range(0,2)) = 0
        [Toggle] _Billboard ("Face camera", Float) = 0
        _RootMix ("Root blend", Range(0,1)) = 0
        _RootColor ("Root color",Color) = (.35,.55,.22,1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "RenderType"="TransparentCutout" "Queue"="AlphaTest" }
        Cull Off
        HLSLINCLUDE
        #pragma shader_feature _PIXEL_BASIC_VIEW
        #define PA_FOLIAGE
        #include "../Common/PixelLighting.hlsl"
        ENDHLSL
        Pass
        {
            Tags { "LightMode"="UniversalForward" }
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
