using UnityEngine;

namespace PixelArt
{
    [CreateAssetMenu(menuName = "Pixel Art/全局风格")]
    public sealed class PixelStyleProfile : ScriptableObject
    {
        [Header("画幅与色板")]
        [Range(160,720)] public int rows = 360;
        public PixelPalette palette;

        [Header("四点取色")]
        [Range(.5f,6f)] public float depthPixels = 2.5f;
        [Range(0,1)] public float normalThreshold = .78f;
        [Range(.05f,1)] public float colorDistance = .30f;
        [Range(0,1)] public float edgeRetention = .58f;

        [Header("表面光照")]
        [Range(2,3)] public int bands = 3;
        [ColorUsage(false,true)] public Color sunlight = new(1.52f,1.072f,.555f);
        public Color ambient = new(.479f,.633f,.769f);
        public Color shade = new(.505f,.446f,.530f);
        [Range(0,1)] public float shadowFill = .092f;

        [Header("轮廓与空气透视")]
        [Range(0,1)] public float ink = .32f;
        public Color outline = new(.410f,.390f,.575f);
        public Color fogColor = new(.383f,.692f,.729f);
        public Vector2 fogRange = new(41, 51);
        [Range(0,1)] public float fogDensity = .82f;
        [Range(0,1)] public float glow = .2f;
        [Range(0,1)] public float scattering = .18f;
        [Range(4,24)] public int samples = 12;
        [Min(.1f)] public float reach = 16;
    }
}
