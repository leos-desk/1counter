# Android 实机录屏与验收

## 录制环境 / Capture setup

| 项目 | 记录 |
| --- | --- |
| 录制日期 | 2026-12-07（上海时间） |
| 应用版本 | 1.0.3 / 7003，应用 ID `cn.leosdesk.onecounter.rebuild` |
| APK 源码提交 | [`c995ca3`](https://github.com/leos-desk/1counter/commit/c995ca3ae7ac7c3dbae81b70b3c9c898fbf68927) |
| 本地构建 APK SHA-256 | `f833ed4c06075f16246b413d9baa7d25d5f5acc6a8be502672a33cc90371436b` |
| 设备 | 独立 Pixel 7 配置 Android 模拟器，Android 16 / API 36 / x86_64，Pixel Launcher |
| 原始录屏规格 | 1080 × 2400 px、竖屏、420 dpi，ADB `screenrecord` H.264 MP4 |
| 主题 | 两轮分别将应用和 Android 系统设置为浅色、深色 |
| 演示数据 | 5 个虚构计数器、4 个分类和 152 条虚构的初始日志。每条录制前通过应用导入同一套 v2 JSON，横跨两种主题只改变外观设置。喝水从今日 5 / 8、累计 93 开始。 |
| 触点与时间 | Android 的「显示点按位置」产生触点。状态栏时钟统一为演示时间，新增日志时间来自模拟器系统时钟。小组件刷新和应用跳转使用实际画面，部分间隔超过 0.8 秒。 |

原始 MP4 是设备直接输出的单次连续录屏。GIF 对完整画面降采样、缩放与生成调色板，循环播放。WebP 取自同一录屏首帧。

## 操作验收 / Verification

| 场景 | 浅色 | 深色 | 核验结果 |
| --- | --- | --- | --- |
| 快捷计数 / Count | 通过 | 通过 | 首页喝水今日 **5 → 6**。打开详情可见 **6**，点 **+5** 后为 **11**。日志最新两条按倒序显示 **+5、+1**。 |
| 桌面小组件 / Widget | 通过 | 通过 | 4×4 组件先显示全部。切换「生活习惯」后列表只留喝水，桌面加计数 **5 → 6**，点喝水进入详情后今日同为 **6**。 |
| 拖拽排序 / Drag | 通过 | 通过 | 打开排序选项并确认手动排序。长按时卡片抬起，拖动时可见系统触点和插入线，松手后为 **阅读 → 专注时段 → 拉伸 → 喝水 → 灵感**。 |
| 数据统计 / Stats | 通过 | 通过 | 范围持续为 **2026-12**，筛选为全部计数器和全部分类。对比、趋势、占比、热力依次实际切换，净计数均为 **62**。 |

双语 README 的首屏、其它区块及 25 个静态图与 03 高保真包逐项核对。演示区沿用默认折叠，采用单列使手机端可读。两份 README 的本地相对地址、两种主题的媒体选择、GIF 播放及 1280、390、320 px 布局在本地 Chromium 验证。GitHub 线上渲染待验证。

## 文件与实测体积 / Media sizes

8 个 GIF 合计 **1,996.5 KiB**，原始 MP4 合计 **10.67 MiB**。均满足每个 350 KiB、合计 2 MiB 的建议上限。

| 演示 | 原始录像 | 原时长 | MP4（KiB） | 循环动图 | 分辨率 / fps | GIF 时长 | GIF（KiB） | 静态首帧 |
| --- | --- | --- | ---: | --- | --- | --- | ---: | --- |
| `count-light` | [MP4](recordings/count-light.mp4) | 4.34 s | 1,265.3 | [GIF](count-light.gif) | 384 × 854 / 9 | 4.33 s | 274.4 | [WebP](count-light.webp) |
| `count-dark` | [MP4](recordings/count-dark.mp4) | 4.43 s | 1,381.3 | [GIF](count-dark.gif) | 384 × 854 / 9 | 4.44 s | 256.0 | [WebP](count-dark.webp) |
| `widget-light` | [MP4](recordings/widget-light.mp4) | 6.41 s | 1,280.6 | [GIF](widget-light.gif) | 384 × 854 / 9 | 6.44 s | 237.1 | [WebP](widget-light.webp) |
| `widget-dark` | [MP4](recordings/widget-dark.mp4) | 8.68 s | 1,705.7 | [GIF](widget-dark.gif) | 384 × 854 / 9 | 8.67 s | 248.0 | [WebP](widget-dark.webp) |
| `drag-light` | [MP4](recordings/drag-light.mp4) | 4.95 s | 1,957.6 | [GIF](drag-light.gif) | 384 × 854 / 8 | 5.01 s | 340.9 | [WebP](drag-light.webp) |
| `drag-dark` | [MP4](recordings/drag-dark.mp4) | 4.98 s | 1,784.4 | [GIF](drag-dark.gif) | 384 × 854 / 8 | 5.01 s | 333.6 | [WebP](drag-dark.webp) |
| `stats-light` | [MP4](recordings/stats-light.mp4) | 4.31 s | 714.3 | [GIF](stats-light.gif) | 384 × 854 / 9 | 4.33 s | 160.0 | [WebP](stats-light.webp) |
| `stats-dark` | [MP4](recordings/stats-dark.mp4) | 4.48 s | 840.1 | [GIF](stats-dark.gif) | 384 × 854 / 9 | 4.44 s | 146.5 | [WebP](stats-dark.webp) |

### 原始 MP4 SHA-256

```text
c0a32a23fefff5bb8acd0cc19942ecc57096bb70a5f8775cbf43d8d4dad153f6  count-light.mp4
0930a040de4aaf1117fe9ac69f8fa389cb8c82dd0441de67b4d78438fbbcb628  count-dark.mp4
28f1ef88db9e2b5bdcb17dea6d5ac5f2a4c8f2fa8d19def10f9db70b11e9c692  widget-light.mp4
bb3c760cb5fc74971e5e5ec91ea47283710fa772e6751d939d2fd51e30037a58  widget-dark.mp4
30051b5983c26343864cd98c89d478f424e3f72bb27bbf817aeef7bb90a47ff1  drag-light.mp4
acbbf5b4723dbcfed8924bcf1c8b288b295f7c4b953cd1f3c85790836662611b  drag-dark.mp4
3351e619b4d32b1d89ea30adaa785b3ce746894a8bc826ea2a46a37320934e9b  stats-light.mp4
f951849cedf82d2fb84c7e88023f12995ad7b8d4f53e56f57ffa055ceea43a09  stats-dark.mp4
```
