# tab-spell

맥의 **어느 앱 입력창에서든** 단축키 한 번으로 한국어 맞춤법·띄어쓰기를 고치는 메뉴바 앱입니다. ChatGPT 창에 글을 붙여 넣고 "맞춤법 봐줘"라고 할 필요가 없습니다.

- **⌃⌥K 한 번**: 지금 입력창의 글(선택한 부분이 있으면 그 부분만)을 읽어 입력창 바로 아래에 **맞춤법** 교정본을 띄웁니다. 바뀐 곳은 색으로 표시됩니다.
- **⌃⌥K 한 번 더**: 같은 자리에 **AI 정제**본이 뜹니다. 뜻, 언어, 말투(반말/존댓말), 길이는 그대로 두고 더 매끄럽게 다듬은 글입니다. 또 누르면 교정본으로 돌아갑니다(두 결과를 모두 기억하므로 다시 요청하지 않습니다).
- **Tab**: 지금 보이는 쪽을 입력창에 반영합니다. **Esc**: 닫습니다.
- Tab과 Esc는 패널이 떠 있을 때만 가로챕니다. 평소의 Tab·Esc는 그대로 동작합니다.

교정본에서 초록 배경은 새로 들어간 글자나 띄어쓰기, 빨간 취소선은 빠진 글자, 빨간 세로 막대(|)는 붙여 쓴 자리입니다.

## 무엇이 어디로 가나요

- 단축키를 **누를 때만** 그 입력창의 글을 읽습니다. 평소 타이핑은 읽지도 보내지도 않습니다.
- 읽은 글은 설정에서 고른 곳(**OpenAI** 또는 **OpenRouter**)으로만 전송됩니다. 다른 서버는 거치지 않습니다.
- **비밀번호 칸**과 **보안 입력**(비밀번호 입력 중, 터미널의 보안 키보드 입력 등)이 켜진 동안에는 읽지 않습니다.
- API 키는 이 맥의 **키체인**에만 저장됩니다. 저장소에는 키가 없습니다.

## 설치

필요한 것: macOS 14 이상, Xcode(또는 Command Line Tools)의 Swift 6.

```sh
git clone https://github.com/Taylor0819/tab-spell.git
cd tab-spell
./scripts/build-app.sh          # → build/tab-spell.app
cp -R build/tab-spell.app /Applications/
open /Applications/tab-spell.app
```

처음 실행하면 안내 창이 뜹니다.

1. **권한 설정 열기**를 누르고, 시스템 설정 → 개인정보 보호 및 보안 → **손쉬운 사용**에서 **tab-spell**을 켭니다. 목록에 없으면 `+`로 tab-spell.app을 추가합니다.
2. **연결 설정…**에서 OpenAI 키를 넣거나 OpenRouter로 로그인합니다.
3. **시작하기**를 누르면 끝. 메뉴바의 아이콘에서 설정을 다시 열 수 있습니다.

> 개발자 인증서 없이 애드혹 서명으로 빌드합니다. **다시 빌드하면 서명이 바뀌어 손쉬운 사용을 한 번 껐다 켜야** 할 수 있습니다(목록에서 tab-spell을 지우고 다시 추가). 인증서가 있으면 `TABSPELL_SIGN_IDENTITY="인증서 이름" ./scripts/build-app.sh`로 빌드하세요.

로그인할 때 자동으로 켜려면 시스템 설정 → 일반 → 로그인 항목에 tab-spell을 추가하세요.

## 키 받기

### OpenAI API 키 (기본)

1. https://platform.openai.com/api-keys 에서 **Create new secret key**로 키를 만듭니다.
2. https://platform.openai.com/settings/organization/billing 에서 결제 수단이나 크레딧을 등록합니다. API는 ChatGPT 구독과 따로 청구됩니다.
3. tab-spell **설정 → OpenAI API 키**에 붙여 넣고 **저장**합니다.

기본 모델은 `gpt-6-luna`입니다. OpenAI 문서가 비용에 민감한 작업에 권하는 현재 모델로, 가장 싼 축(입력 100만 토큰당 $0.10)입니다. 설정의 **모델** 칸에서 바꿀 수 있습니다.

### OpenRouter

- **로그인**: 설정 → OpenRouter → **OpenRouter로 로그인**. 브라우저에서 로그인·승인하면 키가 자동으로 키체인에 저장됩니다(OAuth PKCE. 이 맥의 `localhost` 임시 주소로 돌아옵니다).
- **키 직접 입력**: https://openrouter.ai/settings/keys 에서 만든 키를 붙여 넣어도 됩니다.
- 기본 모델은 `openai/gpt-6-luna`입니다. OpenRouter 계정에 크레딧이 있어야 합니다.

## 단축키 바꾸기

설정 → **단축키** 버튼을 누르고 새 조합을 누릅니다. ⌘·⌥·⌃ 중 하나 이상이 들어가야 합니다. 기본값 ⌃⌥K는 입력 소스 전환(⌃Space, ⌃⌥Space)과 Spotlight(⌘Space)를 피해서 골랐습니다.

## 앱별 동작

고친 글은 먼저 **손쉬운 사용(AX)**으로 입력창 값을 직접 바꿉니다. 앱이 거부하거나 반영되지 않으면 **붙여넣기**로 바꿉니다(전체 선택 또는 기존 선택 → 붙여넣기 → 클립보드 원래대로 복원).

<!-- APP-TABLE -->

## 개발

```sh
swift test                    # 차이 계산·출력 정리·모델 요청(가짜 응답) 단위 테스트
./scripts/build-app.sh
```

- `Sources/TabSpellCore`: 차이 계산, 프롬프트, OpenAI·OpenRouter 호출, 단축키 표기 (UI 없음, 테스트 대상)
- `Sources/TabSpell`: 메뉴바 앱. 단축키(Carbon), 입력창 읽기·쓰기(AX), 패널, 설정, 키체인, OpenRouter 로그인
- `web-draft/`: 처음에 만든 웹페이지 시안(더는 쓰지 않음)

테스트용 환경 변수(`TABSPELL_DEBUG=1`, `TABSPELL_OPENAI_BASE`, `TABSPELL_TEST_KEY`)는 가짜 서버로 자동 테스트할 때만 씁니다. 평소 실행에는 아무 영향이 없습니다.
