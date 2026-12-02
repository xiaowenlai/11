# DSGate —— 给 DarkSword 加一层在线卡密验证

这个工程编译出来是一个 `.dylib`，注入到 App 后，App 一启动就会：

```
启动 → 全屏黑屏「授权验证」→ 请求你的服务器
                              ├─ 通过 → 放行，正常用
                              └─ 不通过 → 停在输入框，必须输卡密
```

卡密、到期、冻结、设备绑定全部由你那台服务器（`191.124.166.107:8443`）控制。

---

## 一、生成 dylib（GitHub 云端编译，全程 5 分钟）

本机没有 Mac/iOS SDK，所以借 GitHub 的免费 macOS 机器编译。

### 1. 注册 GitHub

打开 https://github.com 注册，免费。

### 2. 新建仓库

右上角 `+` → `New repository`

- Repository name: `dsgate`
- 选 **Public**（编译分钟数免费无限）
- 勾 `Add a README file`
- 点 `Create repository`

### 3. 上传文件

在仓库页面点 `Add file` → `Upload files`，把本目录下这些东西拖进去：

```
Makefile
control
Tweak.x
.github/workflows/build.yml
```

> `.github` 是隐藏目录，网页上传时如果拖不进去，见下面「备用上传法」。

点 `Commit changes`。

### 4. 等它自己编译

上传完成后点仓库顶部的 **Actions** 标签，会看到一个 `build-dylib` 正在跑（黄点）。

大约 3–5 分钟变成绿勾。

### 5. 下载 dylib

点进那次运行 → 页面底部 **Artifacts** → 下载 `DSGate.zip`。

解压出来是：

```
DSGate.dylib
DSGate.plist
```

---

## 二、注入到 App

### 用全能签

1. 导入 `DS_home.ipa`（或任意一版你签过的包）
2. 找到「注入 dylib / 插件注入」入口
3. 选择 `DSGate.dylib`
4. 签名 → 安装

### 用 ESign / Feather

导入 ipa 后，在「签名」设置里勾选 dylib 注入，选 `DSGate.dylib`，再签名。

### 用 Sideloadly（电脑）

`Advanced Options` → `Inject dylib` → 选 `DSGate.dylib` → Start。

---

## 三、装完什么样

打开 App：

1. 先黑屏，中间写「授权验证 / 请输入你的卡密完成激活」
2. 输 `JUE1-KD3C-UFPS-QFF1`（你服务器上还没被别处用掉的测试卡）
3. 点激活 → 显示「激活成功，到期 2027-01-02 …」
4. 一秒后黑屏消失，进入你熟悉的萝卜主页

之后每次启动都会静默校验一次，卡密存在手机的 Keychain 里，不用重复输入。

---

## 四、你在后台能看到什么

打开 `https://191.124.166.107:8443/panel/logs`，每台设备的校验都会留下记录：

```
/ds/check      → ok
/ds/check      → 未绑定卡密
/ds/activate   → ok
```

冻结一张卡 → 客户下次启动直接进不去，停在「已冻结」。
续期一张卡 → 客户下次启动自动延长。
解绑设备 → 客户换机后可以重新激活。

---

## 五、改服务器地址

默认写死在 `Tweak.x` 顶部：

```objc
static NSString * const kFallbackBase = @"https://191.124.166.107:8443";
```

要换，改这一行，重新走一遍 GitHub 编译。

也可以在打包 ipa 时给 Info.plist 加一个键 `DSLicenseBase`，dylib 会优先读它，不用重编。

---

## 六、防绕过

- 卡密存 Keychain，**卸载 App 不会清**
- 校验失败不放行，服务器连不上也不放行（显示「无法连接服务器」）
- 黑屏盖在最上层，点不动下面的按钮
- 想更狠可以让我加：越狱检测、重签名检测、服务器心跳（运行中每 10 分钟复检一次）

---

## 备用：网页传 `.github` 目录的办法

GitHub 网页上传会忽略以点开头的目录。两个办法：

**办法 A**：上传时直接新建文件
`Add file` → `Create new file` → 文件名填 `.github/workflows/build.yml` → 把内容粘进去 → Commit

**办法 B**：用 GitHub Desktop / git 命令行

```bash
git clone https://github.com/你的用户名/dsgate.git
cd dsgate
# 把本目录所有文件复制进来
git add -A
git commit -m "init"
git push
```

---

## 编译失败怎么办

把 Actions 页面里红色那一步的日志截图发我，常见原因：

| 报错 | 原因 | 处理 |
|---|---|---|
| `THEOS not found` | 环境变量没生效 | 我改 workflow |
| `SDK not found` | SDK 下载失败 | 已加 Xcode 兜底，重跑一次 |
| `logos: ...` | 语法问题 | 我改代码 |
| `ldid: command not found` | brew 装失败 | 我换安装方式 |