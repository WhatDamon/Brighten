import Foundation

enum BrightnessControlError: LocalizedError {
    case cleanup(String, String)
    case unknownHDRMode

    var errorDescription: String? {
        switch self {
        case .cleanup(let operation, let cleanup): "\(operation) 恢复输出时出错：\(cleanup)"
        case .unknownHDRMode: "无法确认显示器的 HDR 模式，亮度写入已暂停。请恢复显示模式或重新读取。"
        }
    }
}
