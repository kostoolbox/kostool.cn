<div align="center">

# KOS工具箱V7（7周年焕新版）

**面向现代Linux VPS的一键运维脚本工具箱 · 全中文小白友好交互**

<p align="center">
  <a href="https://kostool.cn"><img src="https://img.shields.io/badge/官网-kostool.cn-509849?style=flat-square" alt="官网"></a>
  <a href="https://kostool.cn"><img src="https://img.shields.io/badge/版本-V7.0.0-3b7a35?style=flat-square" alt="版本"></a>
  <img src="https://img.shields.io/badge/支持系统-Debian%20%7C%20Ubuntu%20%7C%20CentOS%20%7C%20Rocky%20%7C%20Alma%20%7C%20Alpine-244f20?style=flat-square" alt="支持系统">
</p>

[官方网站](https://kostool.cn/) · [官方论坛](https://bbs.kostool.cn/) · [CC一键脚本库](https://cloudcone.cc/vps-tools.html) · [站长笔记岛](https://bijidao.org/)

</div>

---

## 简介

从2019年发布首个版本至今，**KOS工具箱**已陪伴主机圈走过7年。**V7.0.0七周年焕新版**全面重构底层架构，告别旧版仅限CentOS6/7的束缚，原生兼容主流Linux发行版；所有27个功能模块均重写为全中文小白友好交互，并补齐高危操作防呆保护，一行命令即可完成VPS初始化、安全加固、三网回程检测与建站部署。

![image.png](https://img.f2k.pub/images/2026/12/16/image.png)
---

## 快速开始

在Linux终端（推荐使用root用户）直接执行以下命令：

**首选命令（curl）：**
```bash
bash <(curl -fsSL https://kostool.cn)
```

**备用命令（wget）：**
```bash
wget -qO- https://kostool.cn | sh
```

> 首次运行会自动安装快捷指令，后续在终端直接输入 `kostool.cn` 即可随时呼出菜单并按需同步云端最新模块。

![imagee9bdbb01d3c37f12.png](https://img.f2k.pub/images/2026/12/16/imagee9bdbb01d3c37f12.png)

---

## 7周年核心升级

- **全主流Linux原生适配**：自动识别`apt`/`dnf`/`yum`/`apk`包管理与`ufw`/`firewalld`/`iptables`防火墙，原生兼容Debian、Ubuntu、CentOS、Rocky、AlmaLinux、Alpine。
- **小白看得懂的中文交互**：统一绿色`[Kostool.cn Info]`提示前缀，将内存、突发内存、硬盘挂载、防火墙规则与TCP连接状态全部转为直白中文展示，不再堆砌晦涩英文表格。
- **高危操作防呆保护**：修改SSH端口自带语法校验与失败自动回滚（兼容Ubuntu新版`ssh.socket`与SELinux）；防爆破与封IP自动保护当前登录来源IP；挂载数据盘采用UUID防漂移并带非空目录强提醒。
- **三网回程跨境精准检测**：升级跨境交接跳识别逻辑并支持ICMP+TCP自动补测，清晰展示北上广三网回程，为电信CN2 GIA、联通9929、移动CMIN2标注`[顶级线路]`。
- **整合常用面板与测速生态**：内置aaPanel、宝塔、1Panel、Docker及NodeQuality、TcpQuality、NetQuality、IPQuality、YABS、Bench.sh等常用三方脚本，运行前均支持二次确认。

---

## 27个功能模块一览

| 分类 | 编号 | 功能名称 | 来源 |
| :--- | :---: | :--- | :---: |
| **快捷功能** | `0-0` / `0-s` | 全局关键词搜索、服务器配置与状态中文总览 | 官方 |
| **系统基础** | `1-1` ~ `1-5` | 同步北京时间、一键管理突发内存（缓存）、挂载额外数据盘、定时任务管理、开启BBR加速 | 官方 |
| **安全防护** | `2-1` ~ `2-5` | 修改SSH端口、开启/关闭禁Ping、Fail2ban防暴力破解、防火墙端口放行/关闭、封禁/解禁IP与白名单 | 官方 |
| **网络监控** | `3-1` ~ `3-4` | 三网回程线路测试、异常连接排查与端口统计、实时网卡流量监控（nload/iftop）、IP归属地与高负载告警 | 官方 |
| **面板与测速** | `4-1` ~ `4-4` | aaPanel国际版、宝塔Linux稳定版、1Panel现代面板、Docker官方一键安装 | 三方 |
| **面板与测速** | `4-5` ~ `4-11` | NodeQuality（NQ）、TcpQuality（TQ）、NetQuality、IPQuality（双栈/IPv4）、YABS、Bench.sh | 三方 |

---

## 交流与反馈

- 官方网站：https://kostool.cn/
- 官方论坛：https://bbs.kostool.cn/
- 站长QQ：`2995417855`
- 关联站点：[CloudCone中文网](https://cloudcone.cc/vps-tools.html) · [站长笔记岛](https://bijidao.org/)
