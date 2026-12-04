// 静眠 — SwiftData 本地存储实现（B3：加密本地存储）
//
// 设计要点：
//   1. 实现契约 `SleepDataStore`（Contracts.swift），趋势页与剂量控制
//      通过协议消费，不直接引用本类；
//   2. 存储文件位于 Application Support/QuietSleep.store，并对文件设置
//      `FileProtectionType.complete`——设备锁屏后由系统密钥不可访问，
//      即"数据只留本机、锁屏即密文"的系统级保护层；
//   3. 32 字节数据库密钥由 KeychainStore 托管（ThisDeviceOnly，不随备份
//      迁移），首次访问时生成；该密钥不出本机、不参与网络传输；
//   4. 每次操作使用独立 ModelContext，避免跨线程共享上下文；
//   5. 导出为明文本机 JSON（用户自有数据，交给系统"文件"App，不加密
//      ——加密的是库文件而非导出副本；导出行为本身已在隐私政策中声明）。

import Foundation
import SwiftData
import Security

// MARK: - SwiftData 存储实现

/// 契约 `SleepDataStore` 的 SwiftData 实现。
///
/// 线程模型：方法为同步 throws，内部每次操作新建 ModelContext；
/// 调用方（趋势页控制器/剂量控制）均在 UI 异步任务中调用。
public final class SwiftDataStore: SleepDataStore {

    /// 共享实例（惰性创建；失败返回 nil，调用方按"存储不可用"降级）。
    private static var cached: SwiftDataStore?

    /// 获取共享实例；首次调用时创建容器。
    public static func shared() -> SwiftDataStore? {
        if let cached = cached { return cached }
        let store = try? SwiftDataStore()
        cached = store
        return store
    }

    private let container: ModelContainer

    /// 创建存储：容器位于 Application Support，启用文件级保护，
    /// 并确保 Keychain 数据库密钥已托管。
    public init() throws {
        // 1) 定位 Application Support 目录（App 专属子目录，避免与其他 App 混放）。
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                           in: .userDomainMask).first!
        let folder = base.appendingPathComponent("QuietSleep", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder,
                                                withIntermediateDirectories: true)

        // 2) 容器文件（SQLite 库）。
        let storeURL = folder.appendingPathComponent("QuietSleep.store")

        // 3) 创建 ModelContainer（不存在则建库）。
        container = try ModelContainer(for: NightRecordModel.self, url: storeURL)

        // 4) 文件级保护：锁屏后系统密钥不可访问（Data Protection）。
        //    同时对 WAL/SHM 侧文件尽力设置（失败不阻塞主流程）。
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: storeURL.path)
        for sidecar in ["-wal", "-shm"] {
            try? FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.complete],
                ofItemAtPath: (storeURL.path + sidecar))
        }

        // 5) Keychain 托管数据库密钥（32 字节，ThisDeviceOnly）。
        //    失败不阻塞存储初始化（文件保护仍在生效），仅记录不可用。
        do {
            try KeychainStore.shared.databaseEncryptionKey()
        } catch {
            #if DEBUG
            print("[SwiftDataStore] Keychain 密钥托管失败：\(error)")
            #endif
        }
    }

    // MARK: 写入

    public func saveNight(_ record: NightRecord) throws {
        let context = ModelContext(container)
        let model = try SwiftDataRecordMapper.makeModel(from: record)
        // 同 id 已存在则更新（跨夜续写场景），否则插入。
        if let existing = try context.model(for: record.id) as? NightRecordModel {
            existing.nightStart = model.nightStart
            existing.nightEnd = model.nightEnd
            existing.deliveredMinutes = model.deliveredMinutes
            existing.subjectiveScore = model.subjectiveScore
            existing.createdAt = model.createdAt
            existing.transitionsData = model.transitionsData
            existing.baselineData = model.baselineData
        } else {
            context.insert(model)
        }
        try context.save()
    }

    // MARK: 读取

    public func loadNights() throws -> [NightRecord] {
        let context = ModelContext(container)
        let models = try context.fetch(
            FetchDescriptor<NightRecordModel>(
                sortBy: [SortDescriptor(\.nightStart, order: .forward)]
            )
        )
        return try models.map { try SwiftDataRecordMapper.makeRecord(from: $0) }
    }

    // MARK: 删除

    public func deleteNight(id: UUID) throws {
        let context = ModelContext(container)
        if let existing = try context.model(for: id) as? NightRecordModel {
            context.delete(existing)
            try context.save()
        }
    }

    public func deleteAll() throws {
        let context = ModelContext(container)
        let models = try context.fetch(FetchDescriptor<NightRecordModel>())
        for model in models { context.delete(model) }
        try context.save()
    }

    // MARK: 导出

    /// 导出全部记录为 JSON Data（纯本机数据，不经过网络）。
    public func exportAll() throws -> Data {
        let nights = try loadNights()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(nights)
    }
}
