# VS Code Remote-SSH

## 自动部署

确认用户选用的应用、版本、commit、用户数据目录和 Remote-SSH 版本。Mac 默认应用的命令行在 `/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code`。用 `--version` 核对版本，隔离版需核对它实际使用的 `--user-data-dir`。从“输出 → Remote - SSH”选当前主机的连接日志，或检查用户数据目录下对应窗口的 `logs`。注意脱敏。

1. 先验证普通 SCP。若远端无法直连下载站，检查本地用户设置 `remote.SSH.localServerDownload` 是否为 `"always"`。在用户授权范围内合并以下设置。默认版文件位于 `~/Library/Application Support/Code/User/settings.json`。用户级选项也影响其他远程主机，先说明范围。保留 JSONC 注释、现有键和其他配置。
2. 从新的 Remote-SSH 窗口连接同一别名。按日志确认实际上传完成、解压成功、远端端口转发、管理连接和 Extension Host 启动。使用 Exec Server 时，先传 CLI，随后可能由 Mac 代取完整 Server 包。CLI 上传成功只是中间结果。已有 Server 被复用时，报告复用成功，避免删除可用安装来测试。
3. 若启动失败，按对应阶段检查远端架构、glibc、可用空间、写权限、转发策略及版本匹配。遇到转发策略限制时交给管理员确认。不强制降级、切换浏览器版 code-server 或占用已有 Jupyter 端口。

```json
{
    "remote.SSH.localServerDownload": "always",
    "remote.downloadExtensionsLocally": true
}
```

## 扩展下载与代理

**先定位请求由谁发出。** 扩展面板、远端自动安装和独立 CLI 可能使用不同的网络设置。上面的第二项让支持该选项的 VS Code 优先在 Mac 下载远端兼容包。避免把 macOS 专用扩展文件直接复制到 Linux。

- 从日志区分 Server 下载站、Marketplace 清单、VSIX CDN 和扩展自身的依赖站。用相同的公开资源在 Mac、远端直连及获准使用的代理下对照测试。只选不含凭证的 URL。根路径的 404 只能说明有 HTTP 响应，不能证明资产可下载。遥测超时也不能证明安装失败。
- 从用户指定的配置或可信 KML 脚本的 `KML_DOWNLOAD_PROXY`、`KML_DOWNLOAD_NO_PROXY`、`KML_REMOTE_NO_PROXY` 获取适合该网络的代理和直连列表。不同代理节点要分别验证。不要猜测节点、持久化带凭证的 URL 或关闭 TLS、主机密钥和签名校验。
- 可用已确认的 `proxy` 和 `asset_url` 执行 `curl -q -fsSL --connect-timeout 5 --max-time 25 --proxy "$proxy" -o /dev/null -w '%{http_code}\n' "$asset_url"`。如要验证仅本次安装，给该安装进程设置 `http_proxy`、`https_proxy`、`no_proxy` 和对应大写变量。终端里的 export 不会自动改变已经运行的 VS Code Server。

### 持久化到开发机

用户需要长期代理时说明它也影响遵循该设置的其他远端 VS Code 请求。限于目标开发机，检查 Server 数据目录是否共享。按实际安装目录选择配置，下面为默认稳定版在本案例中的路径。

| 使用方 | 远端文件 | 合并的键 |
| --- | --- | --- |
| 远程窗口与服务 | `~/.vscode-server/data/Machine/settings.json` | `"http.useLocalProxyConfiguration": false`、`"http.proxy"` 和 `"http.noProxy"` |
| 独立 `bin/code-server` 命令 | `~/.vscode-server/data/User/settings.json` | 若独立 CLI 仍超时，确认它使用默认用户配置后，补入同样的 `http.proxy` 和 `http.noProxy` |

`http.proxy` 为已验证的代理 URL 字符串。`http.noProxy` 为字符串数组，合并原有例外、localhost、回环地址和平台提供的内网域名。按实际客户端验证后缀和网段匹配，不能假定所有扩展都遵循相同规则。只备份和修改有关文件，原先不存在的文件要记录为新建。不要改系统代理或 Shell 启动文件。必要时在用户方便时执行“开发人员: 重新加载窗口”，避免中断运行中的工作。

### 验收和回滚

1. 从 Mac 的扩展面板选择用户指定的扩展，核对“在 SSH 主机中安装”以及发布者。也可使用当前远程窗口集成终端的 `code --install-extension "$extension_id"`，留意扩展包的依赖。若使用独立 CLI，确认是对应 commit 的微软 Server 自带的 `bin/code-server`。
2. 检查命令输出和远端 `data/logs` 下的 `remoteagent.log`、`remoteCLI.log`。某些远程命令报告失败时仍返回 0。等待签名校验，核对成功日志及目标窗口 `code --list-extensions --show-versions`，不要以缓存包存在判断已安装。
3. 验证持久化时在子 Shell 中清除大小写 HTTP、HTTPS、ALL 代理变量，用独立 CLI 的 `--extensions-dir` 指向新建的临时目录，在授权范围内测试同一个扩展或其依赖。确认访问清单、签名与实际安装，注明缓存命中情况。只清理这次的临时目录。单独报告面板和 CLI 中实测过的路径。
4. 回滚时恢复原键值或移除本次新增的键。新文件没有其他变更时才移除。不要删除已有扩展或整个 Server 目录。

参考 [VS Code Remote-SSH 网络要求](https://code.visualstudio.com/docs/remote/ssh#_what-are-the-connectivity-requirements-for-the-vs-code-server-when-it-is-running-on-a-remote-machine-vm)。
