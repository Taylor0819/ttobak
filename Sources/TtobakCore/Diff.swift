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
    private static let tableLimit = 4_000_000

    public static func compute(_ a: String, _ b: String) -> [DiffOp] {
        // 긴 글: 줄 수가 같으면(맞춤법 모드는 늘 같음) 줄끼리 비교해 이어 붙입니다.
        if a.utf8.count > 3000 {
            let la = a.split(separator: "\n", omittingEmptySubsequences: false)
            let lb = b.split(separator: "\n", omittingEmptySubsequences: false)
            if la.count > 1, la.count == lb.count {
                var all: [DiffOp] = []
                for (i, (x, y)) in zip(la, lb).enumerated() {
                    for op in compute(String(x), String(y)) { append(op, to: &all) }
                    if i < la.count - 1 { append(.equal("\n"), to: &all) }
                }
                return all
            }
        }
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
        if n * m > tableLimit && max(n, m) > 20_000 {
            a2.forEach { push(2, $0) }
            b2.forEach { push(1, $0) }
        } else if n * m > tableLimit {
            // 표를 만들기엔 크면 표준 라이브러리(Myers): 바뀐 곳이 적을수록 빠릅니다.
            var removed = Set<Int>(), inserted = Set<Int>()
            for change in b2.difference(from: a2) {
                switch change {
                case .remove(let o, _, _): removed.insert(o)
                case .insert(let o, _, _): inserted.insert(o)
                }
            }
            var i = 0, j = 0
            while i < n || j < m {
                if i < n, removed.contains(i) { push(2, a2[i]); i += 1 }
                else if j < m, inserted.contains(j) { push(1, b2[j]); j += 1 }
                else { push(0, a2[i]); i += 1; j += 1 }
            }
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

    private static func append(_ op: DiffOp, to ops: inout [DiffOp]) {
        guard !op.text.isEmpty else { return }
        switch (ops.last, op) {
        case (.equal(let a)?, .equal(let b)): ops[ops.count - 1] = .equal(a + b)
        case (.insert(let a)?, .insert(let b)): ops[ops.count - 1] = .insert(a + b)
        case (.delete(let a)?, .delete(let b)): ops[ops.count - 1] = .delete(a + b)
        default: ops.append(op)
        }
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
