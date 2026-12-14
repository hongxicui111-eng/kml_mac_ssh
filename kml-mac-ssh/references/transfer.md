# 传输排障

## 先定位哪一层失败

在 Mac 上将 `host` 设为已确认的 SSH 别名。使用与目标 VS Code 相同的 SSH 二进制和配置文件。下例使用系统默认配置。

```bash
ssh -G "$host" | awk '$1 ~ /^(hostname|port|user|identityfile|requesttty)$/ {print} $1 ~ /^(proxyjump|proxycommand|remotecommand)$/ && $2 != "none" {print $1, "configured"}'
ssh -T -o BatchMode=yes -o StrictHostKeyChecking=yes "$host" 'printf "KML_CHECK\n"'
printf 'pwd\n' | sftp -b - -o StrictHostKeyChecking=yes "$host"
printf 'pwd\n' | sftp -b - -o StrictHostKeyChecking=yes -o RequestTTY=no "$host"
```

- SSH 命令的标准输出应只有测试标记。区分 stderr 与 stdout。强制分配伪终端可能把调试信息混入协议流。案例中 `Received message too long 1684365941` 的数值按四字节大端解码是 `debu`，提示检查 `debug` 前缀。其他数值需单独判断。
- 如果有效值为 `RequestTTY force` 且测试指向终端污染，备份 Mac 的 SSH 配置，只在该别名的 Host 段改成 `RequestTTY auto`。检查 Include 和更早的通配规则，用 `ssh -G` 复核。若仍有非交互输出，查启动脚本的欢迎语和 RemoteCommand，保留交互终端行为。
- 若禁用 TTY 后错误变成 `Connection closed` 或 `subsystem request failed`，继续检查服务端。现代 OpenSSH 的 scp 默认使用 SFTP。旧协议 `scp -O` 偶尔可用于对照，不能据此认定默认 SCP 已可用。
- Remote-SSH 会空参数调用 scp 探测程序，此时的 `usage: scp` 和退出码 1 本身不足以判定上传失败。看后续实际传输、完成标记与解压日志。

## 查清实际运行的 SSH 服务

在已确认的远端容器里检查 `/tmp/kml-ssh-<机器ID>/` 下的 `sshd_config`、`sshd.port`、PID 文件和 `sshd.log`。不同版本可能复用其他服务。用当前会话的容器标识、监听进程、启动参数中的 `-f`、`-p` 和实际端口交叉确认。不要仅凭 PID 文件或目录名判断。若无法确认该监听进程专属于当前开发机，停止服务变更。

用实际 sshd 二进制和启动参数查看生效配置。若有 Match 规则，按实际用户和回环地址加 `-C`。以下命令在远端运行，变量需先核实。

```bash
"$sshd" -T -f "$config" -p "$ssh_port" | grep -E '^(subsystem|allowtcpforwarding|disableforwarding) '
ls -l /usr/lib/openssh/sftp-server /usr/libexec/openssh/sftp-server
```

案例中系统配置已指向存在的程序，但 KML 的配置副本仍引用不存在的路径，日志有 `subsystem: cannot stat … No such file or directory`。若确认实际可执行路径，可在 Mac 上用 `sftp -o RequestTTY=no -o StrictHostKeyChecking=yes -s "$verified_path" -b - "$host"` 配合 `pwd` 输入做对照。若系统策略明确禁止 SFTP，联系管理员。

## 修复并保留回滚路径

1. 保持原 SSH 会话和独立的 KML WebShell 可用。核对配置文件为可信属主的普通文件，目录不可由其他用户改写。备份原件并保留权限。仅在确认 KML 专用服务引用失效路径且能安全重载时修改。
2. 在同目录创建候选副本，只将失效的唯一、无附加参数的 SFTP 声明替换为 `Subsystem sftp internal-sftp`。如存在启动选项、重复声明或 Include，先核实原策略，保留访问限制。不要改系统 sshd、认证、监听地址或全局转发策略。
3. 用 `"$sshd" -t -f "$candidate" -p "$ssh_port"` 检查语法，再用 `-T` 检查有效值。核对差异与原文件未被并发修改，原子替换。再次验证监听 PID、可执行文件、启动时间与容器身份，仅对这一个主监听进程发送 SIGHUP。不要重启整机或终止现有会话。
4. 用新的 SSH 会话验证登录和普通 SFTP，再跑往返测试。若重载或验证失败，从保留的管理通道恢复备份并校验，确认进程身份后再重载。若监听已退出，使用平台提供的恢复流程。禁止对过期 PID 重发信号。
5. 本地回滚只撤销目标别名的变更。若备份之后发生其他编辑，按差异恢复。KML 重新生成配置时，应先检查新副本再决定是否需要修复。

参考 [OpenSSH scp](https://man.openbsd.org/scp)、[sshd](https://man.openbsd.org/sshd) 和 [Subsystem](https://man.openbsd.org/sshd_config#Subsystem)。
