using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace PixelArt
{
    // 每档 URP 画质共用这套渲染步骤，网格、目标纹理和风格由对应的镜头提供。
    public sealed class PixelRenderFeature : ScriptableRendererFeature
    {
        public Shader resolveShader, lightingShader, presentShader, baseColorShader;
        BaseColorPass baseColors;
        Material resolve, lighting, present;
        SetupPass setup;
        ImagePass collect, output;

        public override void Create()
        {
            Release();
            if (!resolveShader || !lightingShader || !presentShader) return;
            resolve = CoreUtils.CreateEngineMaterial(resolveShader);
            lighting = CoreUtils.CreateEngineMaterial(lightingShader);
            present = CoreUtils.CreateEngineMaterial(presentShader);
            setup = new SetupPass();
            baseColors = new BaseColorPass(baseColorShader);
            collect = new ImagePass(this, false);
            output = new ImagePass(this, true);
        }

        protected override void Dispose(bool disposing) => Release();

        void Release()
        {
            CoreUtils.Destroy(resolve);
            CoreUtils.Destroy(lighting);
            CoreUtils.Destroy(present);
        }

        public override void AddRenderPasses(ScriptableRenderer renderer, ref RenderingData data)
        {
            if (!resolve) return;
            var camera = data.cameraData.camera;
            bool scene = data.cameraData.isSceneViewCamera;
            var source = scene ? Camera.main : camera;
            var parent = source ? source.transform.parent : null;
            PixelCamera rig = parent ? parent.GetComponent<PixelCamera>() : null;
            if (!rig || !rig.Ready || !rig.Source || (!scene && camera != rig.world && camera != rig.display))
                rig = null;
            if (rig && !scene && camera == rig.display)
            {
                output.rig = rig;
                renderer.EnqueuePass(output);
                return;
            }

            // 无像素相机的场景和材质预览也要重置全局量，避免沿用上一台相机的光照和朝向。
            setup.rig = rig;
            renderer.EnqueuePass(setup);
            if (!rig || scene) return;
            if (baseColorShader && rig.style.palette.shades)
            {
                baseColors.rig = rig;
                renderer.EnqueuePass(baseColors);
            }
            collect.rig = rig;
            renderer.EnqueuePass(collect);
        }

        // 阴影绘制前就要设置风力，避免深度、阴影和颜色三次顶点变形不同步。
        sealed class SetupPass : ScriptableRenderPass
        {
            public PixelCamera rig;
            public SetupPass() => renderPassEvent = RenderPassEvent.BeforeRenderingShadows - 1;

            public override void Execute(ScriptableRenderContext context, ref RenderingData data)
            {
                var cmd = CommandBufferPool.Get("PixelArt / Surface");
                if (rig)
                {
                    var s = rig.style;
                    cmd.SetGlobalVector("_PAWind", new Vector4(rig.wind.x, rig.wind.y, rig.cloudHeight, 0));
                    cmd.SetGlobalVector("_PASun", data.lightData.mainLightIndex >= 0 ? s.sunlight : Color.clear);
                    cmd.SetGlobalVector("_PAAmbient", s.ambient.linear);
                    cmd.SetGlobalVector("_PAShade", s.shade.linear);
                    int rows = s.palette.shades ? s.palette.shades.height : 0;
                    cmd.SetGlobalVector("_PARamp", new Vector4(Mathf.Clamp(s.bands, 2, 3), s.shadowFill, rows, 0));
                    cmd.SetGlobalTexture("_PAGroupMap", s.palette.lookup);
                }
                else
                {
                    cmd.SetGlobalVector("_PAWind", Vector4.zero);
                    cmd.SetGlobalVector("_PARamp", Vector4.zero);
                }
                var view = data.cameraData.camera.transform;
                cmd.SetGlobalVector("_PACameraRight", view.right);
                cmd.SetGlobalVector("_PACameraUp", view.up);
                context.ExecuteCommandBuffer(cmd);
                CommandBufferPool.Release(cmd);
            }
        }

        // 普通 URP 材质不携带色组。按原材质的贴图与颜色再绘制一次可见表面，
        // 只写单通道索引，不替换 Renderer 上的材质，也不改变 Scene 视图。
        sealed class BaseColorPass : ScriptableRenderPass
        {
            static readonly ShaderTagId Forward = new("UniversalForward");
            static readonly ShaderTagId Unlit = new("SRPDefaultUnlit");
            readonly Shader shader;
            public PixelCamera rig;

            public BaseColorPass(Shader shader)
            {
                this.shader = shader;
                renderPassEvent = RenderPassEvent.AfterRenderingOpaques;
            }

            public override void OnCameraSetup(CommandBuffer cmd, ref RenderingData data)
            {
                ConfigureTarget(rig.groups, data.cameraData.renderer.cameraDepthTargetHandle);
                ConfigureClear(ClearFlag.Color, Color.clear);
            }

            public override void Execute(ScriptableRenderContext context, ref RenderingData data)
            {
                var draw = CreateDrawingSettings(Forward, ref data, data.cameraData.defaultOpaqueSortFlags);
                // 已在法线阶段写入色组的两种场景着色器走 UniversalForwardOnly，跳过重复提交。
                draw.SetShaderPassName(1, Unlit);
                draw.overrideShader = shader;
                draw.overrideShaderPassIndex = 0;
                var filter = new FilteringSettings(RenderQueueRange.opaque);
                context.DrawRenderers(data.cullResults, ref draw, ref filter);
            }
        }

        sealed class ImagePass : ScriptableRenderPass
        {
            public PixelCamera rig;
            readonly PixelRenderFeature feature;
            readonly bool screen;
            readonly MaterialPropertyBlock inputs = new();

            public ImagePass(PixelRenderFeature feature, bool screen)
            {
                this.feature = feature;
                this.screen = screen;
                renderPassEvent = RenderPassEvent.BeforeRenderingPostProcessing;
                if (!screen) ConfigureInput(ScriptableRenderPassInput.Depth | ScriptableRenderPassInput.Normal);
            }

            public override void Execute(ScriptableRenderContext context, ref RenderingData data)
            {
                var target = data.cameraData.renderer.cameraColorTargetHandle;
                var cmd = CommandBufferPool.Get(screen ? "PixelArt / Point scale" : "PixelArt / Resolve, light and palette");
                if (screen)
                {
                    bool flip = !data.cameraData.targetTexture &&
                        data.cameraData.IsHandleYFlipped(rig.color) != data.cameraData.IsHandleYFlipped(target);
                    feature.present.SetVector("_Frame", rig.FrameSize);
                    feature.present.SetVector("_Offset", (Vector4)rig.Residual);
                    CoreUtils.SetRenderTarget(cmd, target);
                    Blitter.BlitTexture(cmd, rig.color, flip ? new Vector4(1,-1,0,1) : new Vector4(1,1,0,0), feature.present, 1);
                }
                else Resolve(cmd, target, data.lightData.mainLightIndex >= 0);
                context.ExecuteCommandBuffer(cmd);
                CommandBufferPool.Release(cmd);
            }

            void Resolve(CommandBuffer cmd, RTHandle target, bool hasSun)
            {
                var s = rig.style;
                // 没有中间颜色附件的渲染器会用 CameraTarget 别名，直接读取世界相机纹理。
                inputs.SetTexture("_BlitTexture", target.rt ? target.rt : rig.Source);
                inputs.SetTexture("_BaseGroups", feature.baseColorShader && s.palette.shades
                    ? rig.groups.rt : Texture2D.blackTexture);
                inputs.SetVector("_BlitScaleBias", new Vector4(1,1,0,0));
                cmd.SetGlobalTexture("_PAShades", s.palette.shades ? s.palette.shades : Texture2D.blackTexture);
                inputs.SetVector("_Grid", (Vector4)rig.Grid);
                inputs.SetFloat("_PixelSize", rig.PixelSize);
                inputs.SetVector("_ResolveParams", new Vector4(s.depthPixels, s.normalThreshold, s.colorDistance, s.edgeRetention));
                CoreUtils.DrawFullScreen(cmd, feature.resolve, rig.outputs, inputs);

                var light = feature.lighting;
                light.SetTexture("_Geometry", rig.geometry.rt);
                light.SetTexture("_Sky", rig.sky ? rig.sky : Texture2D.blackTexture);
                light.SetVector("_SkyTransform", rig.SkyTransform);
                light.SetVector("_Frame", rig.FrameSize);
                light.SetVector("_Outline", s.outline.linear);
                // 参数的 Alpha 标记纯色背景，显示阶段跳过这部分的暗角。
                var fogColor = s.fogColor.linear;
                fogColor.a = rig.sky ? 0 : 1;
                light.SetVector("_FogColor", fogColor);
                light.SetVector("_Fog", new Vector4(s.fogRange.x, Mathf.Max(s.fogRange.x + .01f, s.fogRange.y), s.fogDensity, s.ink));
                light.SetVector("_Shafts", new Vector4(hasSun ? s.scattering : 0, s.samples, s.reach, 0));
                Blitter.BlitCameraTexture(cmd, rig.color, rig.lit, light, 0);

                // 在逻辑分辨率完成查表。复用代表色附件，不额外分配完整屏幕大小的纹理。
                var present = feature.present;
                present.SetFloat("_Glow", s.glow);
                present.SetVector("_Frame", rig.FrameSize);
                Blitter.BlitCameraTexture(cmd, rig.lit, rig.color, present, 0);
            }
        }
    }
}
