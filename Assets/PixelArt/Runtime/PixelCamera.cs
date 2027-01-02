using UnityEngine;
using UnityEngine.Rendering;

namespace PixelArt
{
    // 只管理像素网格与属于此相机的渲染目标。跟随、输入和场景边界由外部控制。
    [ExecuteAlways, DisallowMultipleComponent, DefaultExecutionOrder(500)]
    public sealed class PixelCamera : MonoBehaviour
    {
        public Camera world, display;
        public PixelStyleProfile style;
        [Min(.1f)] public float halfHeight = 6.64f;
        [Header("场景环境")]
        public Texture2D sky;
        public Vector2 skyCenter = new(.527f, .744f);
        public Vector2 parallax = new(.006f, .012f);
        [Min(.1f)] public float skyScale = 1.156f;
        public Vector2 wind = new(.11f, .034f);
        public float cloudHeight = 10;

        internal RenderTexture Source { get; private set; }
        internal Vector2 Grid { get; private set; }
        internal Vector2 Residual { get; private set; }
        internal float PixelSize { get; private set; }
        internal Vector4 SkyTransform { get; private set; }
        internal readonly RenderTargetIdentifier[] outputs = new RenderTargetIdentifier[2];
        internal RTHandle color, geometry, lit, groups;
        internal Vector4 FrameSize { get; private set; }
        public bool Ready => isActiveAndEnabled && world && display && style && style.palette && style.palette.lookup;
        Vector3 anchor;

        void OnEnable()
        {
            anchor = transform.position;
            Frame();
        }

        void OnDisable()
        {
            if (display) display.enabled = false;
            Release();
        }
        void LateUpdate() => Frame();

        public void Frame()
        {
            bool ready = Ready;
            if (display && display.enabled != ready) display.enabled = ready;
            if (!ready)
            {
                if (Source) Release();
                return;
            }
            float aspect = (float)display.pixelWidth / Mathf.Max(1, display.pixelHeight);
            int rows = Mathf.Max(1, style.rows);
            int h = rows + 2;
            int w = 2 * Mathf.Max(1, Mathf.RoundToInt(rows * aspect * .5f)) + 2;
            if (!Source || Source.width != w * 2 || Source.height != h * 2) Allocate(w, h);
            if (world.targetTexture != Source) world.targetTexture = Source;

            // 网格步长由最终分辨率决定，边缘各多留一个逻辑像素用于平移补偿。
            PixelSize = 2 * halfHeight / rows;
            var t = world.transform;
            var center = transform.position;
            var xy = new Vector2(Vector3.Dot(center, t.right), Vector3.Dot(center, t.up)) / PixelSize;
            Grid = Vector2Int.RoundToInt(xy);
            Residual = xy - Grid;
            t.position = center - PixelSize * (Residual.x * t.right + Residual.y * t.up);
            world.orthographicSize = PixelSize * h * .5f;
            world.aspect = (float)w / h;
            var pan = center - anchor;
            var offset = new Vector2(Vector3.Dot(pan, t.right), Vector3.Dot(pan, Vector3.ProjectOnPlane(t.forward, Vector3.up).normalized));
            var uv = skyCenter + Vector2.Scale(offset, parallax);
            float ratio = sky ? (float)sky.height / sky.width : 1;
            SkyTransform = new Vector4(skyScale * world.aspect * ratio, skyScale, uv.x, uv.y);
        }

        void Allocate(int w, int h)
        {
            Release();
            Source = new RenderTexture(w * 2, h * 2, 24, RenderTextureFormat.ARGBHalf)
            {
                name = "PixelArt / Samples", hideFlags = HideFlags.HideAndDontSave,
                filterMode = FilterMode.Point, wrapMode = TextureWrapMode.Clamp
            };
            Source.Create();
            RTHandle Buffer(string name) => RTHandles.Alloc(w, h,
                colorFormat: UnityEngine.Experimental.Rendering.GraphicsFormat.R16G16B16A16_SFloat,
                filterMode: FilterMode.Point, wrapMode: TextureWrapMode.Clamp, name: "PixelArt / " + name);
            groups = RTHandles.Alloc(w * 2, h * 2,
                colorFormat: UnityEngine.Experimental.Rendering.GraphicsFormat.R8_UNorm,
                filterMode: FilterMode.Point, wrapMode: TextureWrapMode.Clamp, name: "PixelArt / Base colors");
            color = Buffer("Color");
            geometry = Buffer("Geometry");
            lit = Buffer("Light");
            outputs[0] = color.nameID;
            outputs[1] = geometry.nameID;
            FrameSize = new Vector4(1f / w, 1f / h, w, h);
        }

        void Release()
        {
            if (Source && world && world.targetTexture == Source) world.targetTexture = null;
            CoreUtils.Destroy(Source);
            Source = null;
            color?.Release();
            geometry?.Release();
            lit?.Release();
            groups?.Release();
            color = geometry = lit = groups = null;
        }
    }
}
