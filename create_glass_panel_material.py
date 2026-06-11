# Creates /Game/UI/M_GlassPanel - single rounded-rect glass panel material for
# UMG dialog backgrounds (Shaders/GlassPanel_CustomNode.hlsl in a Custom node).
# Run in-editor (Python console) or via:
#   UnrealEditor-Cmd.exe <project> -run=pythonscript -script=<this file> -EnablePlugins=PythonScriptPlugin -ddc=NoZenLocalFallback
import os
import unreal

ASSET_PATH = "/Game/UI"
ASSET_NAME = "M_GlassPanel"
FULL_PATH = ASSET_PATH + "/" + ASSET_NAME

hlsl_path = os.path.join(unreal.Paths.project_dir(), "Shaders", "GlassPanel_CustomNode.hlsl")
with open(hlsl_path, "r") as f:
    CODE = f.read()

eal = unreal.EditorAssetLibrary
if eal.does_asset_exist(FULL_PATH):
    unreal.log_warning("Deleting existing asset " + FULL_PATH)
    eal.delete_asset(FULL_PATH)

asset_tools = unreal.AssetToolsHelpers.get_asset_tools()
mat = asset_tools.create_asset(ASSET_NAME, ASSET_PATH, unreal.Material, unreal.MaterialFactoryNew())
if mat is None:
    raise RuntimeError("Failed to create material asset")

mat.set_editor_property("material_domain", unreal.MaterialDomain.MD_UI)
mat.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)

MEL = unreal.MaterialEditingLibrary

# --- Custom HLSL node ---
custom = MEL.create_material_expression(mat, unreal.MaterialExpressionCustom, -500, 0)
custom.set_editor_property("code", CODE)
custom.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT4)
custom.set_editor_property("description", "GlassPanel")

input_names = ["UV", "ScreenUV", "Aspect", "PixelHeight", "BoxWidth", "BoxHeight",
               "CornerRadius", "LensRefraction", "Sharp", "BgMode",
               "GlassOpacity", "LightIntensity", "BgTex"]
inputs = []
for name in input_names:
    ci = unreal.CustomInput()
    ci.set_editor_property("input_name", name)
    inputs.append(ci)
custom.set_editor_property("inputs", inputs)

# --- Input expressions ---
texcoord = MEL.create_material_expression(mat, unreal.MaterialExpressionTextureCoordinate, -1100, -550)
texcoord.set_editor_property("coordinate_index", 0)

screenpos = MEL.create_material_expression(mat, unreal.MaterialExpressionScreenPosition, -1100, -450)

scalar_params = [
    ("Aspect",         1.5,      -300),
    ("PixelHeight",    600.0,    -150),
    ("BoxWidth",       0.96,     0),
    ("BoxHeight",      0.96,     150),
    ("CornerRadius",   0.09,     300),
    ("LensRefraction", 0.1,      450),
    ("Sharp",          0.1,      600),
    ("BgMode",         2.0,      750),
    ("GlassOpacity",   0.6,      900),
    ("LightIntensity", 0.5,      1050),
]
for pname, pdefault, py in scalar_params:
    sp = MEL.create_material_expression(mat, unreal.MaterialExpressionScalarParameter, -1100, py)
    sp.set_editor_property("parameter_name", pname)
    sp.set_editor_property("default_value", pdefault)
    MEL.connect_material_expressions(sp, "", custom, pname)

bgtex_param = MEL.create_material_expression(mat, unreal.MaterialExpressionTextureObjectParameter, -1100, 1200)
bgtex_param.set_editor_property("parameter_name", "BackgroundTex")
# SlatePost0_RT receives a copy of the game frame every frame when
# Slate.CopyBackbufferToSlatePostRenderTargets=1 (see DefaultEngine.ini)
default_tex = unreal.load_asset("/Engine/EngineResources/SlatePost0_RT")
if default_tex is None:
    default_tex = unreal.load_asset("/Engine/EngineResources/DefaultTexture")
if default_tex:
    bgtex_param.set_editor_property("texture", default_tex)

MEL.connect_material_expressions(texcoord, "", custom, "UV")
MEL.connect_material_expressions(screenpos, "", custom, "ScreenUV")
MEL.connect_material_expressions(bgtex_param, "", custom, "BgTex")

# --- Split float4 output into color + opacity ---
mask_rgb = MEL.create_material_expression(mat, unreal.MaterialExpressionComponentMask, -150, -50)
mask_rgb.set_editor_property("r", True)
mask_rgb.set_editor_property("g", True)
mask_rgb.set_editor_property("b", True)
mask_rgb.set_editor_property("a", False)

mask_a = MEL.create_material_expression(mat, unreal.MaterialExpressionComponentMask, -150, 100)
mask_a.set_editor_property("r", False)
mask_a.set_editor_property("g", False)
mask_a.set_editor_property("b", False)
mask_a.set_editor_property("a", True)

MEL.connect_material_expressions(custom, "", mask_rgb, "")
MEL.connect_material_expressions(custom, "", mask_a, "")
MEL.connect_material_property(mask_rgb, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
MEL.connect_material_property(mask_a, "", unreal.MaterialProperty.MP_OPACITY)

MEL.recompile_material(mat)
saved = eal.save_loaded_asset(mat)
unreal.log("GLASS_PANEL_RESULT: saved=" + str(saved) + " asset=" + FULL_PATH)
