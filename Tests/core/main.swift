import Foundation
try coreTests()
print(failures == 0 ? "核心测试通过" : "失败 \(failures) 项")
exit(failures == 0 ? 0 : 1)
