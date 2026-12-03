# Codex 开发指南 — CODEX_GUIDE

给在本仓库工作的 Codex（及其他 AI 编程助手）的操作说明。总规则以仓库根目录 `AGENTS.md` 为准，本文是流程细化。

## 1. 开始之前

1. 先读 `AGENTS.md`（硬性规则）。
2. 再读与本次任务相关的文档：产品需求 `Docs/PRODUCT_SPEC.md`、UI `Docs/UI_DESIGN.md`、架构 `Docs/TECHNICAL_ARCHITECTURE.md`、进度 `Docs/DEVELOPMENT_ROADMAP.md`。
3. 确认任务属于哪个阶段、哪个模块；与现有架构或文档冲突时停下来说明，不要自行改架构。

## 2. 写代码时

- 遵循目录结构放文件：界面与功能进 `Features/`，模型进 `Models/`，解析/封面/备份等业务进 `Services/`，存储封装进 `Data/`，复用组件进 `Components/`。
- 一个文件一个职责；`ContentView` 只做根导航组装，不堆业务代码。
- 不引入网络代码、不加未经确认的第三方依赖。
- TXT 解析、导入等耗时工作用 Swift Concurrency 放到后台，主线程只更新 UI 状态。
- SwiftData 只存元数据/索引/进度；TXT 原文件走 FileManager 存沙盒（见架构文档第 3 节）。

## 3. 提交之前

- 自查编译：确保改动能通过编译（本地或云端构建至少其一），不过不提交。
- 对照任务逐项核对：功能是否完整、有没有顺手改坏已有功能。
- 更新文档：进度勾选写进 `Docs/DEVELOPMENT_ROADMAP.md`；技术决策写进对应文档。
- 提交信息：说清改了什么模块、做了什么、验证到哪一步（例：`Reader: 章节按需加载与进度恢复，已过云端构建`）。

## 4. 工作流总览

```
GitHub 仓库（文档 + 源码，唯一依据）
   ↓ Codex 读文档、按模块生成/修改 Swift 代码
云端构建（GitHub Actions macOS：编译、检查、产出安装包）
   ↓
iPhone 18 Pro 安装并真机测试
   ↓ 问题与进度回写 Docs
```

## 5. 禁止事项（与 AGENTS.md 一致，此处重申）

- 不得把全部代码写进单个文件。
- 不得用平面图片冒充 3D 书籍模型。
- 不得把 TXT 全文存进 SwiftData。
- 不得未经说明删除已有功能。
- 不得把未通过编译的代码作为完成品提交。
