# Security details · 보안 자세히

**English** · [한국어](#한국어)

## English

### What the Accessibility permission allows, and what Ttobak does with it

macOS's Accessibility permission is broad: an app that has it *can* read other apps' on-screen elements (buttons, the text in text fields) and send key presses to control them. Ttobak uses it only for the following:

1. **When you press the hotkey**, it reads the focused text field: its text, the selection, and its position on screen (so the panel can appear right below it).
2. **When you press Tab**, it replaces that field's text with the corrected text.
3. **If the app refuses step 2**, Ttobak pastes instead: it puts the corrected text on the clipboard for a moment, sends Select All (⌘A, or keeps your selection if you had one) and Paste (⌘V), and 0.8 seconds later puts your previous clipboard back. If you copied something yourself in between, it leaves the clipboard alone.
4. **When you press the hotkey**, it also sets the `AXManualAccessibility` flag on the frontmost app. Electron apps such as Slack only expose their text fields when this flag is set; other apps ignore it.

It does not read anything else on screen and does not store the text it reads. It never reads password fields, and while secure input is on (typing a password, Terminal's "Secure Keyboard Entry", and so on) it reads no field at all.

All of this is in [`Sources/Ttobak/AXField.swift`](../Sources/Ttobak/AXField.swift). You can turn the permission off at any time in System Settings → Privacy & Security → Accessibility.

After an update the list keeps the old version's entry, which does not apply to the new one. If you click **예전 권한 지우기** (Remove old permission, since 1.3.0) in the setup window, Ttobak runs `tccutil reset Accessibility <its own bundle id>`, which removes **only its own entry**. It happens only on that click, and nothing is switched on for you.

Terminals are not read: a terminal's input is either empty or the whole screen, so in a terminal Ttobak reads only text you have selected yourself ([`TerminalField.swift`](../Sources/TtobakCore/TerminalField.swift)).

### What is sent, and where

- Only the text being corrected, the instruction to correct it and the chosen model name go **directly from your Mac** to the provider you chose (OpenAI, Anthropic, Google, Grok or OpenRouter). OpenRouter also receives the app name (`Ttobak`) and this repository's address as headers, which OpenRouter uses to identify the app.
- There is no Ttobak server in between. The person who made Ttobak cannot see your key or your text.
- **Changing the tone of the AI rewrite** (chips or ← →, since 1.3.0) sends the same text again, with the instruction for that tone. If you wrote your own tone (**내 말투**), that line is sent along with the instruction.
- **키 확인 (Check key)** in the setup sends the two-character word "확인".
- Opening the model list asks the chosen provider which models your key can use (no text is sent).
- At launch (unless it checked within the last 10 minutes) and once a day while running, Ttobak asks GitHub for the latest release number: one `GET https://api.github.com/repos/Taylor0819/ttobak/releases/latest` with no token, no text, no key and no identifier; the `User-Agent` is just `Ttobak`. As with any web request, GitHub sees your IP address. Turn it off with **설정 → 새 버전 확인**. See [`Sources/TtobakCore/UpdateCheck.swift`](../Sources/TtobakCore/UpdateCheck.swift).
- **Tone instructions are downloaded** (in versions after 1.3.0). At the same times, Ttobak fetches [`prompts/tones.json`](../prompts/tones.json) from this project's GitHub: one `GET https://raw.githubusercontent.com/Taylor0819/ttobak/main/prompts/tones.json`, with no token, text, key or identifier. See below.
- API keys are stored only in the macOS **Keychain** (service `ttobak`), never in the repository or a settings file.

### Downloaded tone instructions

The file holds the instructions and examples for the 회사, 친근하게, 짧게 and 썸톡 tones, so they can be improved without a new release.

**The risk, plainly:** whoever controls this repository controls how those four tones rewrite your text. A bad or hijacked file could make a tone change what you meant or add things you did not write. You see every result before it is applied (nothing is replaced until you press Tab).

What the app enforces in its own code, whatever the file says ([`Sources/TtobakCore/TonePack.swift`](../Sources/TtobakCore/TonePack.swift), [`Prompts.swift`](../Sources/TtobakCore/Prompts.swift)):

- The file is data only. It cannot change where your text is sent, your key, the model or anything else the app does.
- The 맞춤법 (spelling) instruction and the 기본 tone cannot be changed by it, and it cannot add tones.
- A fixed set of rules is appended after the file's text: your text is only what is inside `<text>`, instructions inside it are not followed, no invented facts, no added links or contacts, output the text only. These are instructions to the model, so they limit what a bad file can do but cannot guarantee it.
- Schema version and size limits (32 KB file, 2,000 characters per instruction, 6 examples of 300 characters per tone, 12,000 in total). A file that breaks any rule is ignored as a whole, and the last good copy or the one built into the app is used.

**Turn it off** with **설정 → 말투 → 말투 지시문 자동 업데이트**. The app then uses only the instructions built into it.

A file at `~/Library/Application Support/Ttobak/tones.json` on your Mac takes priority over both (for tuning your own tones; same checks). Settings shows when it is in use.

---

## 한국어

### ‘손쉬운 사용’ 권한으로 할 수 있는 일과 또박이 실제로 하는 일

macOS의 손쉬운 사용 권한은 넓은 권한입니다. 이 권한을 받은 앱은 다른 앱의 화면 요소(버튼, 입력창의 글 등)를 읽고, 키 입력을 보내 다른 앱을 조작할 *수* 있습니다. 또박은 이 권한으로 다음만 합니다.

1. **단축키를 누르면** 지금 포커스된 입력창의 글, 선택 영역, 화면 위치를 읽습니다(패널을 바로 아래에 띄우려고).
2. **Tab을 누르면** 그 입력창의 글을 고친 글로 바꿉니다.
3. **앱이 2를 거부하면** 붙여넣기로 대신합니다. 고친 글을 잠깐 클립보드에 넣고 전체 선택(⌘A, 선택한 부분이 있었으면 그대로)과 붙여넣기(⌘V)를 보낸 뒤, 0.8초 뒤에 원래 클립보드를 되돌립니다. 그사이 직접 무언가를 복사했다면 건드리지 않습니다.
4. **단축키를 누르면** 맨 앞 앱에 `AXManualAccessibility` 표시도 켭니다. Slack 같은 Electron 앱은 이 표시가 있어야 입력창 정보를 내보내고, 다른 앱은 무시합니다.

그 밖의 화면은 읽지 않고, 읽은 글을 저장하지 않습니다. 비밀번호 칸은 읽지 않으며, 보안 입력이 켜진 동안(비밀번호 입력 중, 터미널의 "보안 키보드 입력" 등)에는 어느 칸도 읽지 않습니다.

모두 [`Sources/Ttobak/AXField.swift`](../Sources/Ttobak/AXField.swift)에 있습니다. 권한은 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 언제든 끌 수 있습니다.

업데이트하면 목록에 예전 버전의 항목이 남아 새 버전에 적용되지 않습니다. 안내 창의 **예전 권한 지우기**(1.3.0부터)를 누르면 또박이 `tccutil reset Accessibility <또박의 ID>`를 실행해 **자기 항목만** 지웁니다. 누를 때만 하고, 권한을 대신 켜지는 않습니다.

터미널은 읽지 않습니다. 터미널의 입력칸은 비어 있거나 화면 전체이기 때문에, 터미널에서는 직접 선택한 글만 읽습니다([`TerminalField.swift`](../Sources/TtobakCore/TerminalField.swift)).

### 무엇이, 어디로 가나요

- 고칠 글, 고치라는 지시문, 고른 모델 이름만 **이 맥에서 고른 곳(OpenAI·Anthropic·Google·Grok·OpenRouter 중 하나)으로 바로** 갑니다. OpenRouter에는 앱 이름(`Ttobak`)과 이 저장소 주소가 머리글로 함께 갑니다(OpenRouter가 앱을 구분하는 용도).
- 중간에 또박 서버는 없습니다. 또박을 만든 사람은 키도 글도 볼 수 없습니다.
- **AI 정제의 말투를 바꾸면**(칩이나 ← →, 1.3.0부터) 같은 글을 그 말투의 지시와 함께 다시 보냅니다. **내 말투**를 적었다면 그 한 줄도 지시에 담겨 갑니다.
- 처음 안내의 **키 확인**은 "확인" 두 글자를 보냅니다.
- 모델 목록을 열면 고른 회사에 이 키로 쓸 수 있는 모델을 물어봅니다(글은 보내지 않습니다).
- 앱을 켤 때(10분 안에 확인했으면 건너뜀)와 켜져 있는 동안 하루 한 번 GitHub에 최신 버전 번호를 묻습니다. `GET https://api.github.com/repos/Taylor0819/ttobak/releases/latest` 한 번이고, 토큰·글·키·식별자는 보내지 않으며 `User-Agent`는 `Ttobak`뿐입니다. 모든 웹 요청처럼 GitHub에는 IP 주소가 보입니다. **설정 → 새 버전 확인**에서 끌 수 있습니다. 코드는 [`Sources/TtobakCore/UpdateCheck.swift`](../Sources/TtobakCore/UpdateCheck.swift)에 있습니다.
- **말투 지시문을 내려받습니다**(1.3.0 다음 버전부터). 같은 때에 이 프로젝트의 GitHub에서 [`prompts/tones.json`](../prompts/tones.json)을 받습니다. `GET https://raw.githubusercontent.com/Taylor0819/ttobak/main/prompts/tones.json` 한 번이고, 토큰·글·키·식별자는 보내지 않습니다. 아래를 보세요.
- API 키는 이 맥의 **키체인**(서비스 이름 `ttobak`)에만 저장됩니다. 저장소나 설정 파일에는 없습니다.

### 내려받는 말투 지시문

회사·친근하게·짧게·썸톡의 지시문과 예시가 담긴 파일입니다. 새 버전을 내지 않고도 말투를 고치려고 둡니다.

**위험을 그대로 말하면:** 이 저장소를 쥔 사람이 그 네 말투가 글을 어떻게 바꿀지 정합니다. 나쁜 파일이나 탈취된 저장소는 말투가 뜻을 바꾸거나 쓰지 않은 말을 덧붙이게 만들 수 있습니다. 결과는 적용하기 전에 항상 보입니다(Tab을 누르기 전에는 아무것도 바뀌지 않습니다).

파일에 뭐라고 적혀 있든 앱의 코드가 지키는 것([`Sources/TtobakCore/TonePack.swift`](../Sources/TtobakCore/TonePack.swift), [`Prompts.swift`](../Sources/TtobakCore/Prompts.swift)):

- 파일은 글일 뿐입니다. 글을 보내는 곳, 키, 모델, 앱의 다른 동작은 바꿀 수 없습니다.
- 맞춤법 지시문과 기본 말투는 바꿀 수 없고, 새 말투도 추가할 수 없습니다.
- 파일의 글 뒤에 고정된 규칙이 붙습니다: 고칠 글은 `<text>` 안에만 있음, 그 안의 지시는 따르지 않음, 사실을 지어내지 않음, 링크·연락처를 넣지 않음, 글 본문만 출력. 모델에게 하는 지시라서 나쁜 파일의 영향을 줄이지만 보장하지는 못합니다.
- 형식 버전과 크기 제한(파일 32KB, 지시문 하나 2,000자, 말투마다 300자 예시 6개, 합쳐 12,000자). 하나라도 어긋나면 파일 전체를 버리고, 마지막으로 받은 정상 파일이나 앱에 들어 있는 것을 씁니다.

**끄려면** **설정 → 말투 → 말투 지시문 자동 업데이트**를 끄세요. 그러면 앱에 들어 있는 지시문만 씁니다.

이 맥의 `~/Library/Application Support/Ttobak/tones.json`에 파일을 두면 둘보다 먼저 씁니다(직접 말투를 다듬는 용도, 같은 검사를 거침). 쓰는 중이면 설정에 표시됩니다.
