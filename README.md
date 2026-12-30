# NetTypeSpoof

针对 X（Twitter）iOS 客户端的 network_type 伪装 tweak。

在 iOS 上通过 USB OTG / USB 网卡接入网络时，系统接口类型是 `ethernet`（`nw_interface_type_wired`），X 的注册风控会把「iOS + ethernet」判定为异常环境，输入手机号或密码就返回：

```
抱歉，出现异常。请尝试其他注册方式
```

本 tweak **只注入 X**，在 `Network.framework` 层把这些接口伪装成 `wifi`，其它 App 不受影响。

## 原理

X 的 Swift / Objective-C 代码最终调用两个 C 函数：

| 函数 | 作用 |
|---|---|
| `nw_path_uses_interface_type(path, type)` | 判断 path 是否使用某类接口 |
| `nw_interface_get_type(iface)` | 取接口类型 |

枚举值（`nw_interface.h`）：

```
0 invalid / 1 wifi / 2 cellular / 3 wired(=ethernet) / 4 loopback / 5 other(=VPN utun)
```

hook 后：

- 接口为 `wired` 或 `other` 时，`usesInterfaceType(wifi)` 返回 true，`usesInterfaceType(wired/other)` 返回 false；
- `nw_interface_get_type` 对 `wired/other` 返回 `wifi`；
- 其余类型（cellular 等）原样透传。

## 仓库结构

```
.
├── .github/workflows/build.yml   # GitHub Actions：构建 + 可选 Release
├── Tweak.x                        # Logos hook 源码
├── Makefile                       # Theos 构建脚本
├── control                        # deb 元信息
├── NetTypeSpoof.plist             # MobileSubstrate 过滤器（仅 X）
├── frida/spoof-network-type.js    # 免越狱/免编译的 Frida 验证脚本
└── LICENSE
```

## GitHub Actions 构建

1. 新建仓库，把本目录内容推上去。
2. `Actions` 里 `Build` 工作流会自动运行。
3. 跑完后在对应 run 的 `Artifacts` 下载 `NetTypeSpoof-deb`，里面是 `packages/*.deb`。
4. 打 tag （`git tag v1.0.0 && git push --tags`）会额外创建 GitHub Release 并附上 deb。

工作流依赖 `Randomblock1/theos-action@v1` 安装 Theos 与 iOS SDK，`make package FINALPACKAGE=1` 出包。

> 默认按 **rootless**（Dopamine 等，`/var/jb`）打包。老越狱（unc0ver / checkra1n 的 rootful 环境）：把 `control` 里的
> `Architecture: iphoneos-arm64` 改成 `iphoneos-arm`，并在 Makefile 里把 `THEOS_PACKAGE_SCHEME` 改成 `rootful`。

## 本地构建（需要 Theos）

```bash
export THEOS=~/theos
make package FINALPACKAGE=1
# 产物在 packages/
```

安装（设备端）：

```bash
dpkg -i packages/com.nettypespoof.nettypespoof_1.0.0_iphoneos-arm64.deb
killall -9 Twitter
```

或用 Sileo / Filza 直接装 deb，然后重新打开 X。

## 安装与启用前提

1. 设备已越狱，且 Substrate/ElleKit 可用。
2. 只对 X 生效：过滤器见 `NetTypeSpoof.plist`，bundle id 为 `com.atebits.Tweetie2`。
3. 保持 OTG 连接，全程用同一条网络完成注册。
4. 注册前建议清一下 X 的站点数据并重装 App，避免旧会话残留。

## 验证 hook 是否生效

Frida 侧观察：

```bash
frida-trace -U -f com.atebits.Tweetie2 -i "nw_path*"
```

或编译时打开日志：

```make
NetTypeSpoof_CFLAGS += -DNTS_LOG=1
```

日志里出现 `[NetTypeSpoof] hooks installed` 并且注册流程不再报“出现异常”，即生效。

也可以先用 `frida/spoof-network-type.js` 免编译验证：

```bash
frida -U -f com.atebits.Tweetie2 -l frida/spoof-network-type.js
```

## 编译开关

| 开关 | 默认 | 说明 |
|---|---|---|
| `SPOOF_WIRED_TO_WIFI` | 1 | ethernet/wired 报成 wifi |
| `SPOOF_OTHER_TO_WIFI` | 1 | VPN 的 `other` 接口也报成 wifi |
| `NTS_LOG` | 关 | 输出命中日志 |

## 已知限制

- **越狱检测**：X 可能检测 Substrate 注入。用 Choicy / RootHide 只对 X 屏蔽注入痕迹，否则 hook 生效了仍会被另一条规则拦。
- **Swift 内联**：极少数 SDK 把判断内联掉，C 函数 hook 拦不到。这时改走 App 内 WebView / `accounts.x.com` 注册，或分别 hook 上层调用点。
- **SSID 交叉校验**：个别风控会同时看 Wi-Fi SSID（`CNCopyCurrentNetworkInfo`）。若伪装后仍被拦，补一个返回固定假 SSID 的 hook。
- **出口 IP**：伪装只改接口类型，出口 IP 的权重更高。建议出口用住宅 IP，代理放在上游路由器而不是手机里。
- **VPN 的副作用**：手机端挂小火箭会把 path 变成 `other` 并多一个 VPN 标记；本 tweak 默认把 `other` 也映射成 wifi，但仍建议优先使用路由器层代理。

## License

MIT
