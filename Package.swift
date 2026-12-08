// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TabSpell",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "TabSpell", targets: ["TabSpell"]),
    ],
    targets: [
        // 화면·권한과 무관한 부분: 차이 계산, 프롬프트, 모델 호출, 단축키 표기. 단위 테스트 대상.
        .target(
            name: "TabSpellCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // 메뉴바 앱: 단축키, 손쉬운 사용(AX), 패널, 설정, 키체인, OpenRouter 로그인.
        .executableTarget(
            name: "TabSpell",
            dependencies: ["TabSpellCore"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedFramework("Carbon")]
        ),
        .testTarget(
            name: "TabSpellCoreTests",
            dependencies: ["TabSpellCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
