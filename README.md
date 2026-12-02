# AIusage

AIusage 是一个 macOS 菜单栏应用，用来看 Claude Code、Codex 和 AGY 的用量与开发任务进度。

## 功能

- 详情窗口：点击菜单中的任意角色打开。拖动窗口边缘可等比缩放左侧的像素办公室，底部显示各角色的活动状态，右侧显示累计 Token、额度与重置日期或今日用量，以及可滚动的任务列表
- 像素办公室：员工空闲两小时后睡觉，七小时后起床，轮流健身、回工位看手机和探班。醒着的空闲员工偶尔在大厅闲聊，Edward 闲逛时也会加入
- Codex：读取 app-server 的实时额度、重置时间和账号累计 Token
- Claude Code：读取本机 `~/.claude/projects` 的会话记录，显示今日 Token
- AGY：通过本机 agy CLI 读取模型额度和重置时间
- 任务进度：菜单或详情窗口可见时，每 4 秒读取 `~/.claude/dev-tasks/*/*/progress.json` 并同步更新，最多显示 10 条，完成后从列表移除
- 支持详细条和圆形磨砂悬浮窗
- Codex 低额度通知、断线重连和本地缓存
- 根据剩余额度自动切换绿、黄、红状态色

Claude 和 AGY 的会话文件按大小和修改时间缓存，刷新只重读有变化的文件。
AGY 的累计 Token 来自本机 `~/.gemini/antigravity-cli/brain` 下的会话日志。同一会话的同一步只计一次，侧栏标注日志缺少的用量字段。

截图调试可通过环境变量 `AIUSAGE_OFFICE_OVERRIDE` 固定活动，例如
`claude=working,codex=50m,agy=3h,edward=sofa`。员工可设为工作中或指定闲置时长，
在醒后时长上加 `@gym`、`@phone` 或 `@visit` 可固定阶段，例如 `agy=10h@gym`。
`chat=on` 可让至少两名醒着的空闲员工在大厅集合。
`codex_stamina=0` 或 `agy_stamina=35` 可覆盖体力值，体力显示为 0% 时会在宿舍睡觉。
Edward 支持 `phone`（老板椅）、`sofa`（沙发）、`walk`（闲逛）和 `gym`（健身）。

## 运行要求

- macOS 14 或更高版本
- Codex：已安装 ChatGPT 桌面端或 Codex CLI，且 Codex 已登录
- Claude Code：本机有 Claude Code 会话目录 `~/.claude/projects`
- AGY：已安装 agy CLI（1.1.11 或更高版本）并已登录

Codex 可执行文件按这个顺序查找：

1. `/Applications/ChatGPT.app/Contents/Resources/codex`
2. `/opt/homebrew/bin/codex`
3. `/usr/local/bin/codex`
4. 登录 Shell 的 `PATH`

## 本地构建

```bash
xcodebuild \
  -project AIusage.xcodeproj \
  -scheme AIusage \
  -configuration Release \
  -derivedDataPath build/DerivedData \
  build
```

构建结果位于：

```text
build/DerivedData/Build/Products/Release/AIusage.app
```

## 只有 Command Line Tools 时构建

没有安装 Xcode.app 时，`xcodebuild` 不可用，可以用脚本直接调 `swiftc` 打包：

```bash
./scripts/build-clt.sh
```

输出在 `build/clt/AIusage.app`。仅构建时可运行 `AIUSAGE_INSTALL=0 ./scripts/build-clt.sh`，跳过复制到 `~/Applications`。图标资源需要 actool，没有 Xcode 时脚本会复用之前构建产物里的 `Assets.car`。

## 生成 DMG

```bash
./scripts/package-dmg.sh
```

输出文件位于 `dist/AIusage-<版本号>.dmg`。DMG 内包含 App 和 Applications 文件夹快捷方式，可直接拖拽安装。

未使用 Apple Developer ID 签名和公证的 DMG，在其他 Mac 上首次打开时会触发 Gatekeeper 提示。完整公开分发需要：

1. Apple Developer Program 账号
2. `Developer ID Application` 证书
3. `notarytool` 钥匙串凭据

配置好以后执行：

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="codex-meter" \
./scripts/package-dmg.sh
```

脚本会执行 Hardened Runtime 签名、提交 Apple 公证并装订公证票据。
