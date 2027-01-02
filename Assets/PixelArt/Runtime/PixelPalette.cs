using UnityEngine;

namespace PixelArt
{
    [CreateAssetMenu(menuName = "Pixel Art/像素色板")]
    public sealed class PixelPalette : ScriptableObject
    {
        [Tooltip("显示空间的 sRGB 色值，只使用 RGB 通道。修改后请重新烘焙。")]
        public Color32[] colors = System.Array.Empty<Color32>();
        [Tooltip("每种底色依次对应暗、中、亮三色，末组允许少于三色。留空时使用自由色板。")]
        public Color32[] baseColors = System.Array.Empty<Color32>();
        [HideInInspector] public Texture3D lookup;
        [HideInInspector] public Texture2D shades;
    }
}
