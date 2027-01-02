using UnityEditor;
using UnityEditor.Overlays;
using UnityEditor.SceneManagement;
using UnityEditor.Toolbars;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.UIElements;

namespace PixelArt
{
    [Overlay(typeof(SceneView), "像素预览", true, defaultDockZone = DockZone.BottomToolbar,
        defaultLayout = Layout.HorizontalToolbar)]
    public sealed class PixelPreview : Overlay, ITransientOverlay, ICreateHorizontalToolbar
    {
        const string Basic = "_PIXEL_BASIC_VIEW";
        SceneView View => (SceneView)containerWindow;
        string ModeKey => "PixelArt.Stylized." + View.GetInstanceID();
        bool stylized;

        public bool visible
        {
            get
            {
                if (StageUtility.GetCurrentStageHandle() != StageUtility.GetMainStageHandle()) return false;
                var camera = Camera.main;
                var rig = camera ? camera.GetComponentInParent<PixelCamera>() : null;
                return rig && rig.Ready;
            }
        }

        public override void OnCreated()
        {
            stylized = SessionState.GetBool(ModeKey, false);
            RenderPipelineManager.beginCameraRendering += Begin;
            RenderPipelineManager.endCameraRendering += End;
        }

        public override void OnWillBeDestroyed()
        {
            RenderPipelineManager.beginCameraRendering -= Begin;
            RenderPipelineManager.endCameraRendering -= End;
        }

        // 标记仅覆盖这个 Scene 窗口本次渲染，所有材质、Game 相机和预览相机保持原样。
        void Begin(ScriptableRenderContext context, Camera camera)
        {
            if (camera != View.camera || stylized || !visible) return;
            Shader.EnableKeyword(Basic);
        }

        void End(ScriptableRenderContext context, Camera camera)
        {
            if (camera == View.camera) Shader.DisableKeyword(Basic);
        }

        public override VisualElement CreatePanelContent() => CreateHorizontalToolbarContent();

        public OverlayToolbar CreateHorizontalToolbarContent()
        {
            var bar = new OverlayToolbar();
            var basic = new EditorToolbarToggle("基础") { value = !stylized, tooltip = "原始贴图、顶点色与基础明暗" };
            var style = new EditorToolbarToggle("风格") { value = stylized, tooltip = "预览风格化材质，完整像素效果见 Game" };
            void Select(bool useStyle)
            {
                stylized = useStyle;
                basic.SetValueWithoutNotify(!stylized);
                style.SetValueWithoutNotify(stylized);
                SessionState.SetBool(ModeKey, stylized);
                View.Repaint();
            }
            basic.RegisterValueChangedCallback(_ => Select(false));
            style.RegisterValueChangedCallback(_ => Select(true));
            bar.Add(basic);
            bar.Add(style);
            bar.SetupChildrenAsButtonStrip();
            return bar;
        }
    }
}
