// Single rounded-rect glass panel for UMG dialog backgrounds - UE5 Custom node (UI material)
// Converted from Shadertoy GLSL (rounded-box lens with refraction/blur/rim lighting).
// The panel fills the widget (centered); outside the rounded corners alpha = 0,
// so use it on an Image that IS the dialog background.
//
// BgMode 2 ("iChannel0 = game frame") requires:
//   - Slate.CopyBackbufferToSlatePostRenderTargets=1  (set in DefaultEngine.ini [SystemSettings])
//   - BackgroundTex = /Engine/EngineResources/SlatePost0_RT (the material default)
// Slate then copies the rendered frame into that RT every frame this material is on screen.
//
// Custom node inputs (names must match):
//   UV             (float2) <- TextureCoordinate[0]
//   ScreenUV       (float2) <- ScreenPosition (ViewportUV output)
//   Aspect         (float)  <- ScalarParameter "Aspect" (widget width / height)
//   PixelHeight    (float)  <- ScalarParameter "PixelHeight" (widget height in px, drives rim thickness)
//   BoxWidth       (float)  <- ScalarParameter "BoxWidth"  (panel width,  fraction of widget, 0-1)
//   BoxHeight      (float)  <- ScalarParameter "BoxHeight" (panel height, fraction of widget, 0-1)
//   CornerRadius   (float)  <- ScalarParameter "CornerRadius" (in widget-height units)
//   LensRefraction (float)  <- ScalarParameter "LensRefraction"
//   Sharp          (float)  <- ScalarParameter "Sharp" (edge falloff)
//   BgMode         (float)  <- ScalarParameter "BgMode":
//                              0 = frosted translucent glass (no background sampling)
//                              1 = refract/blur BgTex mapped to the widget rect
//                              2 = refract/blur the live game frame behind the widget (SlatePost0_RT)
//   GlassOpacity   (float)  <- ScalarParameter "GlassOpacity" (mode 0 only: interior opacity)
//   LightIntensity (float)  <- ScalarParameter "LightIntensity" (scales rim + gradient lighting; 1 = original shader)
//   BgTex          (texture)<- TextureObjectParameter "BackgroundTex"
// Output: CMOT Float4 - rgb = glass color, a = coverage (rounded-rect mask with AA)

struct FGlassPanel
{
    float Clamp01(float a)
    {
        return clamp(a, 0.0, 1.0);
    }

    // Rounded box SDF (per-corner radii in r, all equal here)
    float Box(float2 p, float2 b, float4 r)
    {
        r.xy = (p.x > 0.0) ? r.xy : r.zw;
        r.x  = (p.y > 0.0) ? r.x  : r.y;
        float2 q = abs(p) - b + r.x;
        return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r.x;
    }

    float3 SampleBackground(Texture2D tex, SamplerState texSampler, float2 tc)
    {
        // SampleLevel: implicit-gradient Sample is illegal inside divergent loops
        return tex.SampleLevel(texSampler, saturate(tc), 0).rgb;
    }

    float4 Run(float2 tc, float2 screenUV, float aspect, float pixelHeight,
               float boxW, float boxH, float cornerRadius,
               float lensRefraction, float sharp, float bgMode, float glassOpacity,
               float lightIntensity, Texture2D tex, SamplerState texSampler)
    {
        // Affine map widget-UV -> screen-UV (assumes the widget is not rotated).
        // ddx/ddy are gradient ops: must run before any divergent branching.
        float dtx = ddx(tc.x);
        float dty = ddy(tc.y);
        float2 mapScale = float2(
            abs(dtx) > 1e-8 ? ddx(screenUV.x) / dtx : 1.0,
            abs(dty) > 1e-8 ? ddy(screenUV.y) / dty : 1.0);
        float2 mapBias = screenUV - mapScale * tc;

        // Aspect-corrected centered coords, y up, y in [-0.5, 0.5]
        float2 p = float2((tc.x - 0.5) * aspect, 0.5 - tc.y);
        float px = 1.0 / max(pixelHeight, 1.0); // one screen pixel in y units

        float2 b = 0.5 * float2(boxW * aspect, boxH);
        float4 r = float4(cornerRadius, cornerRadius, cornerRadius, cornerRadius);

        float d = Box(p, b, r);
        // box mask
        float rb1 = Clamp01(-d / sharp * 32.0);
        // bright 1px rim just inside the border
        float rb2 = Clamp01(-Box(p, b + px, r) / sharp * 16.0)
                  - Clamp01(-d / sharp * 16.0);
        // 8px gradient band along the border
        float rb3 = Clamp01(-Box(p, b + 4.0 * px, r) / sharp * 4.0)
                  - Clamp01(-Box(p, b - 4.0 * px, r) / sharp * 4.0);

        float transition = smoothstep(0.0, 1.0, rb1);

        // Outside the rounded corners stays fully transparent
        float4 result = float4(0.0, 0.0, 0.0, 0.0);

        [branch]
        if (transition > 0.0)
        {
        // Lighting: top-half brightening + bottom gradient band + bright rim
        float gradient = Clamp01(clamp(p.y, 0.0, 0.2) + 0.1) / 2.0
                       + Clamp01(clamp(-p.y, -1.0, 0.2) * rb3 + 0.1) / 2.0;
        gradient *= lightIntensity;
        float rim = rb2 * lightIntensity;

        float3 color;
        float alpha;

        [branch]
        if (bgMode > 0.5)
        {
            // Mode 1 samples BgTex in widget space (identity map);
            // mode 2 samples the game-frame RT in screen space
            float2 sScale = float2(1.0, 1.0);
            float2 sBias = float2(0.0, 0.0);
            if (bgMode > 1.5)
            {
                sScale = mapScale;
                sBias = mapBias;
            }

            // Refraction: squeeze sample uv toward the center near the edges
            float lensFactor = sin(pow(Clamp01(-d / lensRefraction), 0.25) * 1.5707963);
            float2 lensUV = (tc - 0.5) * lensFactor + 0.5;

            // 9x9 box blur, 0.5px spacing
            color = float3(0.0, 0.0, 0.0);
            float total = 0.0;
            float2 pxUV = float2(px / aspect, px);
            [loop]
            for (int x = -4; x <= 4; x++)
            {
                [loop]
                for (int y = -4; y <= 4; y++)
                {
                    float2 o = float2(x, y) * 0.5 * pxUV;
                    color += SampleBackground(tex, texSampler, sBias + sScale * (lensUV + o));
                    total += 1.0;
                }
            }
            color /= total;
            color += rim + gradient;
            alpha = transition;
        }
        else
        {
            // Frosted translucent glass: no background sampling, the real
            // scene/UI behind the widget shows through the alpha blend
            color = float3(1.0, 1.0, 1.0) * (0.75 + gradient) + rim;
            // Rim and lit areas stay more opaque than the interior
            alpha = transition * Clamp01(glassOpacity + rim + gradient * 0.5);
        }

        // Alpha = coverage; edge AA happens in the alpha blend instead of
        // the original's mix() with the background
        result = float4(color, alpha);
        }

        return result;
    }
};

FGlassPanel GlassPanel;
return GlassPanel.Run(UV, ScreenUV, Aspect, PixelHeight, BoxWidth, BoxHeight, CornerRadius,
                      LensRefraction, Sharp, BgMode, GlassOpacity, LightIntensity, BgTex, BgTexSampler);
