# AGENTS.md — Shelfly 开发规则（Codex 必读）

进入本项目后，先读完本文件和 `Docs/` 下的产品文档，再动手写代码。

## 项目一句话

Shelfly 是 iOS 17+ 的私人数字图书馆 App：本地导入 TXT 小说，RealityKit 真实 3D 书架管理藏书，沉浸式阅读器阅读。完全离线、无账号、无服务器。

## 硬性规则

1. **不得随意修改整体架构。** 架构以 `Docs/TECHNICAL_ARCHITECTURE.md` 为准；确需调整时，先在对应文档里说明理由，再改代码。
2. **不得将所有代码写进 ContentView.swift。** 按 `Shelfly/` 下的模块目录拆分：App / Models / Features / Components / Services / Data / Resources，一个模块一个职责，文件保持小而专。
3. **不得引入网络依赖。** 不加任何网络请求、第三方统计、远程配置；第三方 Swift Package 也先说明必要性，未经确认不引入。
4. **3D 书架必须使用真实 3D 模型**（RealityKit 立体书籍：封面、书脊、书页），不得用图片透视、平面贴图冒充 3D。
5. **TXT 文件不能直接全部塞进 SwiftData。** 原始 TXT 存 App 沙盒文件系统（FileManager），SwiftData 只存书籍元数据、章节索引和阅读进度。
6. **每完成一个模块都要检查编译。** 提交前确认项目能通过编译（云端构建或本地构建至少其一），编译不过的代码不提交。
7. **不得未经说明删除已有功能。** 删除或替换已有行为时，在提交信息和相关文档中写明原因。

## 数据与安全

- 所有数据只存本地：TXT 在沙盒，元数据与进度在 SwiftData。
- 导入、解析 TXT 用 Swift Concurrency 异步执行，不阻塞主线程。
- 阅读进度自动保存，恢复时精确定位到上次位置。
- 不收集、不上传任何用户数据。

## 工作方式

- 一次只做一个模块/一个功能，做完自查再提交；提交信息说清改了什么、验证到哪一步。
- 重要技术决策和进度更新记到 `Docs/DEVELOPMENT_ROADMAP.md` 或对应文档，不要只留在对话里。
- 与文档冲突时，先改文档再改代码，或停下来说明冲突点。

## 开发环境

- 语言/框架：Swift、SwiftUI、RealityKit、SwiftData。
- 主要测试设备：iPhone 18 Pro。
- 构建验证：GitHub 云端构建（Actions 的 macOS）+ iPhone 真机安装测试。
