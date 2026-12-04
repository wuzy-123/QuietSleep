// 静眠 — SwiftData 数据模型（B2：数据模型设计）
//
// 设计要点：
//   1. `@Model` 类与契约中的值类型（Contracts.swift）一一映射；
//   2. `transitions`（状态迁移记录）与 `baseline`（基线参数）在契约里是
//      值类型数组/可选值，SwiftData 不直接支持任意 Codable 结构体落库，
//      故以 JSON Data 内嵌存储，读写时与契约类型互转——记录量级小（每夜
//      数十条迁移），序列化开销可忽略，且保持契约单一来源；
//   3. 全部属性为标量 + 两个 JSON 字段，无跨模型关系键，查询与删除路径简单；
//   4. `id` 用 `.unique` 属性保证唯一索引，删除/查询按 id 精确定位。

import Foundation
import SwiftData

// MARK: - 夜间记录模型

/// 一夜记录（SwiftData 落库形态）。
///
/// 与契约 `NightRecord`（Contracts.swift）的映射由
/// `SwiftDataRecordMapper` 完成；本模型不引用契约类型，避免模型层
/// 反向依赖协议层的循环引用。
@Model
final class NightRecordModel {
    /// 记录唯一标识（与契约 NightRecord.id 对应）。
    @Attribute(.unique) var id: UUID
    var nightStart: Date
    var nightEnd: Date
    /// 本夜实际输出总分钟数。
    var deliveredMinutes: Int
    /// 用户主观评分 1–5（未评分为 nil）。
    var subjectiveScore: Int?
    var createdAt: Date
    /// 状态迁移序列（JSON 编码的 [StateTransition]）。
    var transitionsData: Data
    /// 当夜基线参数（JSON 编码的 BaselineParameters?；未建立为空 Data）。
    var baselineData: Data

    init(id: UUID,
         nightStart: Date,
         nightEnd: Date,
         deliveredMinutes: Int = 0,
         subjectiveScore: Int? = nil,
         createdAt: Date = Date(),
         transitionsData: Data = Data(),
         baselineData: Data = Data()) {
        self.id = id
        self.nightStart = nightStart
        self.nightEnd = nightEnd
        self.deliveredMinutes = deliveredMinutes
        self.subjectiveScore = subjectiveScore
        self.createdAt = createdAt
        self.transitionsData = transitionsData
        self.baselineData = baselineData
    }
}

// MARK: - 模型 ↔ 契约映射

/// SwiftData 模型与契约值类型之间的映射工具。
///
/// 序列化使用 JSONEncoder/Decoder；日期策略统一为 ISO8601（可读、可迁移）。
enum SwiftDataRecordMapper {
    /// 编码器/解码器共享配置（ISO8601 日期）。
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// 契约记录 → SwiftData 模型。
    static func makeModel(from record: NightRecord) throws -> NightRecordModel {
        let transitionsData = try encoder.encode(record.transitions)
        let baselineData: Data
        if let baseline = record.baseline {
            baselineData = try encoder.encode(baseline)
        } else {
            baselineData = Data()
        }
        return NightRecordModel(
            id: record.id,
            nightStart: record.nightStart,
            nightEnd: record.nightEnd,
            deliveredMinutes: record.deliveredMinutes,
            subjectiveScore: record.subjectiveScore,
            createdAt: record.createdAt,
            transitionsData: transitionsData,
            baselineData: baselineData
        )
    }

    /// SwiftData 模型 → 契约记录。
    static func makeRecord(from model: NightRecordModel) throws -> NightRecord {
        let transitions = try decoder.decode([StateTransition].self, from: model.transitionsData)
        let baseline = model.baselineData.isEmpty ? nil : try decoder.decode(BaselineParameters.self, from: model.baselineData)
        return NightRecord(
            id: model.id,
            nightStart: model.nightStart,
            nightEnd: model.nightEnd,
            baseline: baseline,
            transitions: transitions,
            deliveredMinutes: model.deliveredMinutes,
            subjectiveScore: model.subjectiveScore,
            createdAt: model.createdAt
        )
    }
}
