<p align="center">
  <img src="icon.png" width="128" alt="Worth Reng 图标" />
</p>

# Worth Reng · 什么值得扔

> Vibe Coding而成（DeepSeek V4.1 Flash 1214 / OpenCode / HITL）

[English](../README.md) | 简体中文

一个本地优先的 Flutter 应用，用来记录买的实体物品：花了多少钱、用了多久、什么时候扔（或者还在用）。基于 MIT 协议开源。

## 功能

- **多库隔离** — 每个库有独立的物品、分类与图片，互不影响
- **物品记录** — 购入/丢弃日期、在用状态、原价/买入价/最低价、品牌、备注
- **图片存 SQLite** — 每件物品多张图片，支持自由标签、备注与拍摄日期
- **库内独立分类** — 增删改（被引用时不可删）、可选单一分类模式与默认分类
- **元类型** — 分类可绑定「图书」或「手办」，解锁专属字段（ISBN/作者、IP/厂商等）
- **AI 快速录入** — 单张或多张图片交给任意 OpenAI 兼容视觉模型，自动填写表单
- **数据总览** — 件数、花费与分类分布
- **响应式布局** — 窄屏抽屉、桌面常驻侧栏

## 技术栈

Flutter · Drift (SQLite) · `image` · `image_picker` / `file_picker` · `http`

所有数据（含 LLM API Key）都保存在本机数据库，AI 请求直接发往你配置的接口地址。

## 快速开始

需要 Flutter，Dart SDK `^3.9.0`。

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # 重新生成 Drift 代码
flutter run
```

运行测试：

```bash
flutter test
```

## 文档

- [架构与数据模型](architecture.zh-CN.md) · [English](architecture.md)
- [English README](../README.md)

## 开源协议

[MIT](../LICENSE) © 2026 whynbnb

上游仓库：[github.com/whynbnb/worth_reng](https://github.com/whynbnb/worth_reng)
