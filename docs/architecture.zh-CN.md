# 架构与数据模型

[English](architecture.md) | 简体中文

## 代码结构

```
lib/
├── main.dart                    入口：打开数据库、初始化 AppState、启动页
├── data/
│   ├── database.dart            Drift 表定义（schema v7）、迁移、设置读写
│   ├── item_repository.dart     全部数据查询与统计
│   └── demo_data.dart           演示库与程序生成的占位图
├── models/
│   ├── categories.dart          12 个内置分类（图标/颜色）、默认分类名
│   ├── book_info.dart           图书元类型字段：作者、出版社、ISBN、出版年份
│   └── figure_info.dart         手办元类型字段：IP、角色、类型、厂商
├── services/
│   ├── image_service.dart       拍照/选图、缩放与 JPEG 编码
│   └── llm_service.dart         视觉 LLM 调用、测试图、提示词生成、JSON 解析
├── state/app_state.dart         全局状态（ChangeNotifier）：库列表与当前库
├── pages/                       首页、物品编辑（含 AI 识别 UI）、详情、总览、设置
├── widgets/                     库侧栏、库设置、分类管理、物品卡片、图片查看器
└── utils/                       响应式断点、日期/金额格式化
```

分层：UI（pages/widgets）→ 状态（AppState）→ 数据访问（ItemRepository）→ Drift 数据库；服务层封装图片处理与 LLM 调用。

## 数据库（schema v7）

六张表：

| 表 | 用途 | 要点 |
|---|---|---|
| `Libraries` | 逻辑库 | `isDemo`、`defaultCategoryId`（删除分类时 SET NULL）、`singleCategory` |
| `Categories` | 每库私有分类 | `libraryId` 随库级联删除；`metaType` 为 `book` / `figure` / null；被物品引用时禁止删除（RESTRICT） |
| `Items` | 实体物品 | `originalPrice`、`price`、`lowestPrice`（均可空）；`purchaseDate`、`discardDate`、`stillInUse`；`extra` 存元类型字段 JSON |
| `ItemImages` | 图片 BLOB | 原图（最长边 ≤1600px，JPEG q85）+ 缩略图（≤320px，JPEG q70）；自由 `tag`、`caption`、`takenAt`；随物品级联删除 |
| `AppSettings` | 键值设置 | `current_library_id` |
| `LlmConfigs` | 应用级 LLM 配置 | `name`、`baseUrl`、`apiKey`、`model`、`isActive` |

迁移策略：`onUpgrade` 直接 `createAll()`（不兼容历史数据，schema 变更需删旧库文件重建）。打开连接时启用外键约束。

## 核心流程

### 启动
- 首次启动创建「演示数据」库（`isDemo = true`）、该库独立的分类副本，以及 8 件带程序生成占位 JPEG 的示例物品。
- 恢复上次选中的库；若无库则创建空库「我的库」。
- `AppState.init()` 完成前显示启动页。

### 库与分类
- 新建库完全为空：无演示数据、无预置分类。
- 库设置：重命名、默认分类、单一分类模式（编辑页隐藏分类选择）。
- 分类管理：增删改、绑定元类型、补齐常用默认分类。
- 删除库级联清除其物品、图片与分类；若删的是最后一个库，自动补一个空库。

### 物品编辑
- 图书/手办字段根据所选分类的 `metaType`（或已有 `extra` 键）显示。
- 保存时合并元类型字段进 `extra`，保留未知键。
- 图片通过 `replaceImages` 保存：先删除该物品所有图片行再按顺序重写（ID 会变化，内容与标注保留）。

### AI 快速录入
- 拍照或多选图片先进入暂存批次，可继续添加或开始识别。
- 图片以 base64 data URL 发给当前激活的 LLM 配置；`baseUrl` 自动补全为 `/v1/chat/completions`。
- 提示词按元类型生成（只提图书字段 / 只提手办字段 / 通用），要求严格 JSON：`name`、`brand`、`category`、`original_price`、`price`、`summary`、`details`。
- 解析容错：去 Markdown 围栏、截取最外层 `{...}`，非法 JSON 退化为纯文本摘要。
- 填入表单：回填名称/品牌/价格，按关键词匹配元类型字段，按名称匹配分类，并把 details 与 summary 追加到备注。

### 图片
- `ImageService` 用 `image` 包在 Dart 侧缩放到 1600px（质量 85）和 320px（质量 70），两份 BLOB 均存 SQLite。
- 列表卡片用 `firstThumb` 取首张缩略图；详情/编辑页读取该物品全部图片。

### 统计
- 总览按 `stillInUse` 分组聚合当前库的件数与价格合计。
- 分类分布按 `categoryId` 关联分组，按件数降序。

## 测试

- `test/database_test.dart` — CRUD、级联删除、状态切换、统计与库隔离、库私有分类、空库、分类删除限制、筛选、演示库、库设置、元类型、图书/手办 `extra`。
- `test/llm_test.dart` — URL 规范化、按元类型提示词、宽容 JSON 解析、LLM 配置激活/切换/删除回退。
- `test/widget_test.dart` — 格式化函数与分类列表。

## 实现备注

- 纯本地：无后端；唯一外发请求是发往用户配置接口的 LLM 调用。
- schema 升级是破坏性的，需谨慎处理。
- 自定义分类的图标/颜色由名称哈希生成。
- `uuid` 依赖已声明但当前未使用。
