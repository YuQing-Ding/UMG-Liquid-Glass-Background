# GlassPanel —— UMG 液态玻璃对话框背景材质

## 使用案例
<img width="468" height="307" alt="{14403F70-50A8-43B3-8339-00B6794DE864}" src="https://github.com/user-attachments/assets/6dda3a32-6660-4307-84fb-dd1d630df3f2" />



一块圆角矩形玻璃面板，实时**折射 + 模糊**它后面的游戏画面（等价于 Shadertoy 的
iChannel0 接游戏画面），带边缘折射、9×9 高斯感模糊、顶部渐变光、底部渐变带和
1px 亮边。圆角以外完全透明，直接当 UMG 对话框的背景图用。

移植自 Shadertoy「Apple liquid glass replicate SDF」(4eckme)，
针对 UMG 对话框场景做了适配（铺满控件、去鼠标逻辑、圆角外透明）。

## 环境要求

- **Unreal Engine 5.7+**（依赖 Slate Post Buffer 机制；5.7 起拷贝行为有变化，本包按 5.7 适配）
- 渲染器：D3D11/D3D12 均可（HLSL 已通过 fxc SM5 与 dxc SM6 双重验证）

## 包内文件

| 文件 | 说明 |
|---|---|
| `readme.md` | 本文档 |
| `GlassPanel_CustomNode.hlsl` | Custom 节点 HLSL 源码（材质里已内置同样代码） |
| `M_GlassPanel.uasset` | 成品材质资产（UE 5.7 保存） |
| `create_glass_panel_material.py` | 材质生成脚本（改 HLSL 后用它重建材质） |

## 安装（三步）

### 1. 放入材质

把 `M_GlassPanel.uasset` 复制到项目的 **`Content/UI/`** 目录
（必须是这个路径，对应 `/Game/UI/M_GlassPanel`；想放别处请用脚本重新生成，见文末）。

### 2. 开启总开关

在项目 `Config/DefaultEngine.ini` 末尾加上：

```ini
[SystemSettings]
Slate.CopyBackbufferToSlatePostRenderTargets=1
```

### 3. 搭 Widget（关键：层级顺序）

```
[Canvas Panel]
├─ [Post Buffer Update]   ← 必须是第一个子控件（先绘制 = 在底层）！
│     Details → Behavior → Update Buffer Infos：加 1 个元素，
│     Buffer To Update = SlatePostRT_0
└─ [Border 或 Image]（对话框背景，Brush → Image = M_GlassPanel）
    └─ 对话框内容（文本、按钮……）
```

- `Post Buffer Update` 是 UMG 自带控件（控件面板搜 "Post Buffer Update"），
  本身不画任何东西。**它在层级里必须排在玻璃前面**（或 Canvas Slot 的
  Z Order 比玻璃小），否则玻璃会采样到包含自己的上一帧画面，
  正反馈几帧后变成纯白。
- 运行 **PIE / Standalone** 查看效果。**UMG 设计器预览里看不到**
  （设计时引擎不触发拷贝），这是正常的。

## 工作原理

UE 5.7 起，`Slate.CopyBackbufferToSlatePostRenderTargets=1` 只是总开关；
真正的拷贝发生在 UI 绘制到 `Post Buffer Update` 控件的那一刻——
把"画到目前为止的画面"（3D 场景 + 排在它下层的 UI）拷进引擎内置 RT
`/Engine/EngineResources/SlatePost0_RT`。材质默认 `BackgroundTex`
就指向这个 RT，用屏幕空间 UV（ScreenPosition）采样，
所以玻璃折射的正是它身后那块真实画面。

## 材质参数（创建材质实例调整）

| 参数 | 默认值 | 说明 |
|---|---|---|
| `Aspect` | 1.5 | **对话框宽 / 高**，必须与控件实际比例一致，否则圆角变形 |
| `PixelHeight` | 600 | 对话框高度（像素），决定亮边和渐变带的粗细 |
| `BoxWidth` / `BoxHeight` | 0.96 | 玻璃占控件比例（留边距给亮边） |
| `CornerRadius` | 0.09 | 圆角半径（控件高度 = 1） |
| `LensRefraction` | 0.1 | 边缘折射强度（原 shader 的 lens_refraction） |
| `Sharp` | 0.1 | 边缘锐利度（原 shader 的 sharp） |
| `BgMode` | 2 | 背景模式，见下表 |
| `GlassOpacity` | 0.6 | 仅 BgMode=0：玻璃内部不透明度 |
| `LightIntensity` | 0.5 | 亮边+渐变光强度；1 = 原 shader；背景偏亮调低防过曝 |
| `BackgroundTex` | SlatePost0_RT | BgMode=2 保持默认；BgMode=1 换成自己的贴图 |

### BgMode 三种模式

| 值 | 模式 | 说明 |
|---|---|---|
| **2（默认）** | 实时游戏画面 | 折射+模糊玻璃后面的真实画面，需要 Post Buffer Update 控件 |
| 1 | 静态贴图 | 折射+模糊 `BackgroundTex`（映射到控件矩形），无需任何额外设置 |
| 0 | 磨砂玻璃 | 不采样背景的半透明白玻璃，最省性能 |

## 常见问题

| 现象 | 原因 / 解决 |
|---|---|
| 玻璃是深灰色 | 拷贝从未发生：CVar 没开（检查 ini + 重启）、或没放 Post Buffer Update 控件、或它的 Update Buffer Infos 没选 SlatePostRT_0 |
| 玻璃是纯白且越来越白 | Post Buffer Update 排在玻璃**后面**（自反馈）；移到层级第一位 |
| 玻璃白茫茫但稳定 | 背景本来就亮（白地面等），调低 `LightIntensity` |
| 设计器里没效果 | 正常，设计时不触发拷贝，进 PIE 看 |
| 圆角变形 | `Aspect` 与控件实际宽高比不符 |
| 想折射玻璃下层的其他 UI | 把那些 UI 放在 Post Buffer Update 之前（更底层） |

## 修改 / 重新生成材质

改 `GlassPanel_CustomNode.hlsl` 后，把脚本和 hlsl 放到项目
`Scripts/` 与 `Shaders/` 目录，然后任选其一：

- 编辑器内：菜单 Tools → Execute Python Script 选 `create_glass_panel_material.py`
  （需启用 Python Editor Script Plugin）；
- 命令行（无需开编辑器）：

```
UnrealEditor-Cmd.exe <你的.uproject> -run=pythonscript ^
  -script=<绝对路径>\create_glass_panel_material.py ^
  -EnablePlugins=PythonScriptPlugin -unattended -nosplash
```

想改资产路径/名称，编辑脚本顶部的 `ASSET_PATH` / `ASSET_NAME`。

## 性能说明

折射模式每像素 81 次纹理采样（9×9），仅对话框覆盖区域有开销，常规对话框尺寸
无压力。全屏使用时如有压力，可在 HLSL 中把循环范围 `-4..4` 改小（如 `-3..3`）
后重新生成材质。Post Buffer Update 每帧多一次全屏拷贝，不用时（控件不在屏上）
引擎会自动把 RT 裁成 1×1，零常驻开销。

## 与原 Shadertoy 的差异

- 方块不再跟随鼠标、占屏 33%，而是铺满控件居中——对话框位置交给 UMG 布局；
- 玻璃外原本显示背景图，现输出 alpha=0（圆角外透明），抗锯齿由半透明混合完成；
- `texture()` → `SampleLevel`（D3D 不允许动态分支内隐式梯度采样）；
- 新增 `LightIntensity`，原版光照为固定强度 1。
