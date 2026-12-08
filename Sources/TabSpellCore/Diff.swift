import Foundation

/// 글자 단위 차이. 앞뒤 공통 부분을 잘라낸 뒤 가운데만 LCS로 비교합니다.
public enum DiffOp: Equatable {
    case equal(String)
    case insert(String)
    case delete(String)

    public var text: String {
        switch self { case .equal(let s), .insert(let s), .delete(let s): return s }
    }
}

public enum Diff {
    public static func compute(_ a: String, _ b: String) -> [DiffOp] {
        let A = Array(a), B = Array(b)
        var ops: [DiffOp] = []
        func push(_ kind: Int, _ ch: Character) {
            let s = String(ch)
            if let last = ops.last {
                switch (last, kind) {
                case (.equal(let t), 0): ops[ops.count - 1] = .equal(t + s); return
                case (.insert(let t), 1): ops[ops.count - 1] = .insert(t + s); return
                case (.delete(let t), 2): ops[ops.count - 1] = .delete(t + s); return
                default: break
                }
            }
            ops.append(kind == 0 ? .equal(s) : kind == 1 ? .insert(s) : .delete(s))
        }

        var start = 0
        while start < A.count, start < B.count, A[start] == B[start] { start += 1 }
        var endA = A.count, endB = B.count
        while endA > start, endB > start, A[endA - 1] == B[endB - 1] { endA -= 1; endB -= 1 }

        for i in 0..<start { push(0, A[i]) }
        let a2 = Array(A[start..<endA]), b2 = Array(B[start..<endB])
        let n = a2.count, m = b2.count
        if n * m > 4_000_000 {
            a2.forEach { push(2, $0) }
            b2.forEach { push(1, $0) }
        } else if n > 0 || m > 0 {
            let w = m + 1
            var L = [Int32](repeating: 0, count: (n + 1) * w)
            if n > 0 && m > 0 {
                for i in stride(from: n - 1, through: 0, by: -1) {
                    for j in stride(from: m - 1, through: 0, by: -1) {
                        L[i * w + j] = a2[i] == b2[j]
                            ? L[(i + 1) * w + j + 1] + 1
                            : max(L[(i + 1) * w + j], L[i * w + j + 1])
                    }
                }
            }
            var i = 0, j = 0
            while i < n && j < m {
                if a2[i] == b2[j] { push(0, a2[i]); i += 1; j += 1 }
                else if L[(i + 1) * w + j] >= L[i * w + j + 1] { push(2, a2[i]); i += 1 }
                else { push(1, b2[j]); j += 1 }
            }
            while i < n { push(2, a2[i]); i += 1 }
            while j < m { push(1, b2[j]); j += 1 }
        }
        for i in endA..<A.count { push(0, A[i]) }
        return ops
    }

    /// 연속된 변경 묶음의 수 ("N곳 고침").
    public static func changeCount(_ ops: [DiffOp]) -> Int {
        var count = 0, prevChanged = false
        for op in ops {
            if case .equal = op { prevChanged = false; continue }
            if !prevChanged { count += 1 }
            prevChanged = true
        }
        return count
    }
}
