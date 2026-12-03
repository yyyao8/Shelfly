# 技术架构 — TECHNICAL_ARCHITECTURE

## 1. 技术选型

| 技术 | 用途 |
| --- | --- |
| Swift | 开发语言 |
| SwiftUI | 用户界面 |
| RealityKit | 3D 书架与书籍模型 |
| SwiftData | 本地数据管理（元数据、章节索引、阅读进度、统计） |
| FileManager | 本地文件管理（TXT 原文件、封面图、备份文件） |
| Swift Concurrency | 异步导入和解析（async/await、后台任务） |

目标平台：iOS 17+。无任何网络层、无第三方服务器、无账号系统。

## 2. 目录结构

```
Shelfly/
├── App/          App 入口、根导航、全局配置
├── Models/       数据模型（Book、Chapter、ReadingProgress、ReadingStats 等）
├── Features/     按功能拆分的界面与逻辑：Library（书架）、Reader（阅读器）、Profile（个人中心）、Import（导入）
├── Components/   可复用 UI 组件（详情卡、目录抽屉、设置行等）
├── Services/     业务服务：TXT 解析、编码识别、章节切分、封面生成、备份恢复
├── Data/         SwiftData 容器与文件存储封装（沙盒路径、文件读写）
└── Resources/    3D 模型/材质、字体、图片等资源
Tests/            单元测试（解析、编码识别、进度计算等纯逻辑优先）
```

## 3. 数据设计

- **TXT 原文件**：存 App 沙盒（Documents 或 Application Support 下的 Books 目录），以书籍 ID 命名；**不进 SwiftData**。
- **SwiftData 模型**（只存结构化小数据）：
  - Book：id、书名、作者（可空）、文件相对路径、封面路径（可空）、总字数、章节数、导入时间、最近阅读时间、分类、排序权重。
  - Chapter：id、bookID、标题、在文件中的位置（字节/字符偏移）、序号。
  - ReadingProgress：bookID、章节序号、章节内偏移、更新时间。
  - ReadingStats：日期、阅读时长累计（按天聚合）。
- Book 另存选定的 TXT 编码标识；Reader 根据索引逐章从 FileHandle 读取原始字节，不将整本小说放入 SwiftData。
- **封面图**：文件存储，路径记在 Book 上；自动生成封面由 Services 的封面生成器产出。

## 4. 关键流程

### 4.1 导入 TXT

1. 文件选择器选 TXT → 复制进沙盒 Books 目录。
2. 后台任务：识别编码 → 解码全文（流式/分段，避免整本常驻内存的峰值问题）→ 统计字数 → 按章节标题规则切分章节 → 生成 Chapter 索引。
3. 写入 SwiftData 元数据 → 自动生成封面 → 书架刷新，新书上架。
4. 任一步失败：回滚已复制文件，给出可读的失败提示。

### 4.2 阅读

1. 打开书：按 ReadingProgress 定位章节与偏移，按需加载该章节文本（不整本载入）。
2. 阅读中节流保存进度（翻页/滚动停止/退出时落盘）。
3. 设置（字体、字号、行距、主题、翻页模式）存一份全局配置，Reader 与 Profile 共用。

### 4.3 3D 书架

- RealityKit 场景：木质书架实体 + 每本书一个立体实体（封面/书脊/书页三部分材质）。
- 场景只读 SwiftData 的书籍列表构建；书籍增删改后增量更新实体，不整场重建。
- 3D 与 Reader 解耦：进入 Reader 时可释放 3D 资源，保证阅读流畅与内存。
- 当前使用 `ARView(cameraMode: .nonAR)` 与 `MeshResource.generateBox` 在本地生成木架和书籍实体；选中通过 RealityKit 碰撞命中回传书籍 ID。
- 自动封面和用户封面以 JPEG 存放在 Application Support/Shelfly/Covers，书架与列表读取本地封面。

### 4.4 阅读设置、历史与统计

- 阅读设置通过 UserDefaults 的 `reader.*` 键在阅读器和个人中心间共享，不保存进书籍正文。
- ReadingProgress 保存书籍 ID、章节序号、章节内字符偏移与更新时间；滚动页位置变化后节流写入，应用进入后台或退出阅读时再保存。
- 阅读时长以本地日历日聚合至 ReadingStats；阅读器每分钟保存一次活动时长。

### 4.5 备份与恢复

- 备份：将 TXT、封面、书籍/章节/进度/统计元数据和阅读设置写入单文件 TAR；文件经系统分享面板由用户保存到本地位置，应用本身不上传数据。
- 恢复：仅解包 manifest.json、Books/ 和 Covers/ 项，拒绝绝对路径和 `..`，核对版本与每本书文件；确认后先暂存旧文件，再替换文件和 SwiftData 记录，失败时回滚目录。

## 5. 构建与验证

- 代码托管：GitHub（本仓库），默认分支 main。
- Xcode 工程：由根目录 `Project.yml` 使用 XcodeGen 生成，避免手工维护重复的工程配置。
- 真机开发：工程默认允许 Xcode 自动签名；连接设备的 Mac 在 Xcode 中选择 Apple Account/Development Team。
- 云端构建：GitHub Actions 的 macOS runner 生成 Xcode 工程、编译 iOS 模拟器目标并运行单元测试，命令显式传入 `CODE_SIGNING_ALLOWED=NO`，不需要签名凭据。
- 真机测试：iPhone 18 Pro 安装测试为准，模拟器只作辅助。
- 单元测试覆盖 TXT 编码/章节索引、章节字节范围、文件存储和备份归档结构；真实设备测试仍需实体 iPhone。
