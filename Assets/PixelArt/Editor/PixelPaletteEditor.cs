using System;
using System.Threading.Tasks;
using UnityEditor;
using UnityEngine;
using UnityEngine.Experimental.Rendering;

namespace PixelArt
{
    [CustomEditor(typeof(PixelPalette))]
    public sealed class PixelPaletteEditor : Editor
    {
        public override void OnInspectorGUI()
        {
            var palette = (PixelPalette)target;
            int count = palette.colors.Length;
            if (palette.baseColors != null && palette.baseColors.Length > 0)
            {
                DrawRamps(palette);
                return;
            }
            DrawDefaultInspector();
            const int columns = 16;
            Rect area = EditorGUILayout.GetControlRect(false, 16 * ((count + columns - 1) / columns));
            float width = area.width / columns;
            for (int i = 0; i < count; i++)
            {
                Color32 color = palette.colors[i];
                color.a = 255;
                EditorGUI.DrawRect(new Rect(area.x + i % columns * width, area.y + i / columns * 16, width, 16), color);
            }
            using (new EditorGUI.DisabledScope(count == 0))
                if (GUILayout.Button($"重新烘焙色板（{count} 色）"))
                    PixelPaletteBaker.Bake(palette);
            using (new EditorGUI.DisabledScope(true))
                EditorGUILayout.ObjectField("查色表", palette.lookup, typeof(Texture3D), false);
        }

        void DrawRamps(PixelPalette palette)
        {
            serializedObject.Update();
            var bases = serializedObject.FindProperty("baseColors");
            var colors = serializedObject.FindProperty("colors");
            EditorGUILayout.LabelField($"{colors.arraySize} 色 · {bases.arraySize} 组", EditorStyles.boldLabel);
            float width = (EditorGUIUtility.currentViewWidth - 36) * .25f;
            using (new EditorGUILayout.HorizontalScope())
                foreach (string title in new[] { "底色索引", "暗", "中", "亮" })
                    GUILayout.Label(title, EditorStyles.miniBoldLabel, GUILayout.Width(width));
            for (int i = 0; i < bases.arraySize; ++i)
            {
                using (new EditorGUILayout.HorizontalScope())
                {
                    EditorGUILayout.PropertyField(bases.GetArrayElementAtIndex(i), GUIContent.none, GUILayout.Width(width));
                    for (int j = 0; j < 3; ++j)
                    {
                        int index = i * 3 + j;
                        if (index < colors.arraySize)
                            EditorGUILayout.PropertyField(colors.GetArrayElementAtIndex(index), GUIContent.none, GUILayout.Width(width));
                        else GUILayout.FlexibleSpace();
                    }
                }
            }
            serializedObject.ApplyModifiedProperties();
            if (GUILayout.Button("重新烘焙色组"))
            {
                try { PixelPaletteBaker.Bake(palette); }
                catch (ArgumentException ex) { EditorUtility.DisplayDialog("色组配置", ex.Message, "确定"); }
            }
        }
    }

    public static class PixelPaletteBaker
    {
        const int Size = 64;

        // RGB 分别对应纹理的 X、Y、Z，按 sRGB 数值均匀分格。每格只保存一个精确的色板颜色。
        public static void Bake(PixelPalette palette)
        {
            if (palette.colors == null || palette.colors.Length == 0 || !AssetDatabase.Contains(palette))
                throw new ArgumentException("请先创建色板资源并添加颜色。", nameof(palette));

            Color32[] colors = palette.colors;
            var bases = palette.baseColors;
            bool grouped = bases != null && bases.Length > 0;
            if (grouped && (bases.Length != (colors.Length + 2) / 3 || bases.Length > 127))
                throw new ArgumentException("每组需有三色，末组允许一到三色，最多 127 组。");
            var lab = Array.ConvertAll(grouped ? bases : colors, c => OKLab(c.r / 255f, c.g / 255f, c.b / 255f));
            if (grouped)
            {
                for (int i = 1; i < colors.Length; i++)
                    if (i % 3 != 0 && Brightness(colors[i]) <= Brightness(colors[i - 1]))
                        throw new ArgumentException($"第 {i / 3 + 1} 组请按从暗到亮排列，同组明度不能重复。");
            }
            var data = new Color32[Size * Size * Size];
            Parallel.For(0, Size, b =>
            {
                for (int g = 0; g < Size; g++)
                for (int r = 0; r < Size; r++)
                {
                    const float step = 1f / (Size - 1);
                    var sample = OKLab(r * step, g * step, b * step);
                    float best = float.PositiveInfinity;
                    int index = 0;
                    for (int i = 0; i < lab.Length; i++)
                    {
                        var p = lab[i];
                        float dl = p.x - sample.x, da = p.y - sample.y, db = p.z - sample.z;
                        float distance = dl * dl + da * da + db * db;
                        if (distance >= best) continue;
                        best = distance;
                        index = i;
                    }
                    // 色组表的 Alpha 保存从 1 开始的编号，0 留给没有底色的材质。
                    var chosen = grouped ? colors[Math.Min(index * 3 + 1, colors.Length - 1)] : colors[index];
                    chosen.a = grouped ? (byte)(index + 1) : (byte)255;
                    data[(b * Size + g) * Size + r] = chosen;
                }
            });

            // UNorm 不自动解码 sRGB，显示着色器显式执行一次解码。重烘沿用原子资源和文件 ID。
            if (!palette.lookup)
            {
                palette.lookup = new Texture3D(Size, Size, Size, GraphicsFormat.R8G8B8A8_UNorm, TextureCreationFlags.None)
                {
                    name = "OKLab LUT",
                    filterMode = FilterMode.Point,
                    wrapMode = TextureWrapMode.Clamp
                };
                AssetDatabase.AddObjectToAsset(palette.lookup, palette);
            }
            palette.lookup.SetPixelData(data, 0);
            palette.lookup.Apply(false, false);
            if (grouped) BakeRamps(palette);
            EditorUtility.SetDirty(palette.lookup);
            EditorUtility.SetDirty(palette);
            AssetDatabase.SaveAssetIfDirty(palette);
        }

        static byte Brightness(Color32 c) =>
            (byte)Math.Round(255 * OKLab(c.r / 255f, c.g / 255f, c.b / 255f).x);

        static void BakeRamps(PixelPalette palette)
        {
            int rows = palette.baseColors.Length;
            if (!palette.shades)
            {
                palette.shades = new Texture2D(4, rows, TextureFormat.RGBA32, false, true)
                {
                    name = "Shade ramps", filterMode = FilterMode.Point, wrapMode = TextureWrapMode.Clamp
                };
                AssetDatabase.AddObjectToAsset(palette.shades, palette);
            }
            if (palette.shades.height != rows || palette.shades.width != 4) palette.shades.Reinitialize(4, rows);
            // 第四列只保存底色索引，供同一格覆盖多种材质时计算覆盖色。
            var data = new Color32[rows * 4];
            for (int i = 0; i < data.Length; i++)
            {
                int row = i / 4;
                if (i % 4 == 3)
                {
                    data[i] = palette.baseColors[row];
                    continue;
                }
                var c = palette.colors[Math.Min(row * 3 + i % 4, palette.colors.Length - 1)];
                // RGB 为显示色。Alpha 存储感知亮度，仅用于比较，不参与透明混合。
                c.a = Brightness(c);
                data[i] = c;
            }
            palette.shades.SetPixels32(data);
            palette.shades.Apply(false, false);
            EditorUtility.SetDirty(palette.shades);
        }

        static float Linear(float c) => c <= .04045f ? c / 12.92f : (float)Math.Pow((c + .055f) / 1.055f, 2.4);

        static Vector3 OKLab(float red, float green, float blue)
        {
            float r = Linear(red), g = Linear(green), b = Linear(blue);
            float l = (float)Math.Pow(.41222147*r + .53633254*g + .05144599*b, 1.0/3.0);
            float m = (float)Math.Pow(.21190350*r + .68069955*g + .10739696*b, 1.0/3.0);
            float s = (float)Math.Pow(.08830246*r + .28171884*g + .62997870*b, 1.0/3.0);
            return new Vector3(.21045426f*l + .79361779f*m - .00407205f*s,
                1.97799850f*l - 2.42859221f*m + .45059371f*s,
                .02590404f*l + .78277177f*m - .80867577f*s);
        }
    }
}
