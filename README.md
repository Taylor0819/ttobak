<p align="center">
  <img src="docs/images/logo.png" width="128" height="128" alt="Ttobak logo">
</p>

<h1 align="center">또박 (Ttobak)</h1>

<p align="center">A macOS menu bar app that fixes Korean spelling and spacing in <b>any app's text field</b> with one hotkey.<br>
맥의 <b>어느 앱 입력창에서든</b> 단축키 한 번으로 한국어 맞춤법·띄어쓰기를 고치는 메뉴바 앱</p>

<p align="center"><a href="#english">English</a> | <a href="#한국어">한국어</a></p>

---

## English

> **Status:** the maker has installed it on their own Mac (macOS 26.6.2) and uses it. It has not yet been checked app by app, so [Per-app behaviour](#per-app-behaviour) is still marked *in progress*.

No more pasting your text into ChatGPT and asking it to check the spelling. Press the hotkey where you are typing: the corrected text appears right below the field, and Tab puts it in.

The pictures show the app's Korean interface.

<p align="center">
  <img src="docs/images/demo.gif" width="560" alt="Typing with mistakes, pressing the hotkey for the correction, pressing again for the AI rewrite, and Tab to put it in the field">
</p>

### How to use it

**1. Press ⌃⌥K while typing.** Ttobak reads the text in the current field (or only the selected part, if you selected some) and shows the **spelling** correction right below it. Changes are marked in indigo.

<p align="center"><img src="docs/images/panel-2-correct.png" width="504" alt="Spelling correction panel"></p>

- Indigo letters on a light background: new or changed letters
- Light background with an underline: a space was added
- Thin vertical bar: a space was removed
- Small faint strikethrough: letters deleted without replacement

**2. Press ⌃⌥K again** for the **AI rewrite**: the same meaning, language, tone (casual or polite) and length, but smoother. Press again to go back to the correction. Both results are kept, so switching does not send a new request.

<p align="center"><img src="docs/images/panel-3-refine.png" width="504" alt="AI rewrite panel"></p>

Long text appears as it is being written. When it doesn't fit, **크게 보기** (Expand) opens a large view in the middle of the screen.

**Tones** (since 1.3.0): while the AI rewrite is showing, pick a tone with the chips or the ← → keys: **기본** (as it is, the default), **회사** (polite business Korean), **친근하게** (warmer), **짧게** (shorter), **썸톡** (playful; in versions after 1.3.0 it rewrites blunt or hurt lines into gentle, indirect ones), or **내 말투**, one line you write yourself in Settings. **Changing the tone sends the text again**, one more request each time; going back to a tone you have already seen does not. The spelling correction never changes your tone. Set the default in setup or **Settings → 말투**, or click **기본으로** in the panel.

<p align="center"><img src="docs/images/tones.png" width="504" alt="AI rewrite panel with tone chips, the business tone selected"></p>

**3. Tab puts it in, Esc closes.** Whichever version is showing goes into the field. Tab and Esc are only taken over while the panel is open.

If there is nothing to fix, it says so.

<p align="center"><img src="docs/images/panel-4-clean.png" width="504" alt="Nothing to fix"></p>

### Install

Ttobak lives in the **menu bar** and has no Dock icon. If you cannot find the icon (a crowded menu bar or the notch can hide it), open the app again from Spotlight or Applications and its settings window appears. Holding ⌘ while dragging menu bar icons lets you reorder or remove others to make room.

**Download:** [Ttobak.dmg](https://github.com/Taylor0819/ttobak/releases/latest/download/Ttobak.dmg) (macOS 14 or later), then drag 또박 into Applications. The app is not notarized by Apple, so on first launch go to System Settings → Privacy & Security → **Open Anyway**.

**Or build it yourself:**

You need macOS 14 or later and Swift 6 (Xcode or the Command Line Tools).

```sh
git clone https://github.com/Taylor0819/ttobak.git
cd ttobak
./scripts/build-app.sh --install   # test → build → /Applications/또박.app, then open it
```

The app belongs in **/Applications**, so that Spotlight and Launchpad find it. `--install` copies it there; without it the app is only in `build/`.

On first launch a setup window opens, in six steps:

1. **How to use**: a moving example and the current hotkey. You can **change the hotkey** here.
2. **Accessibility permission**: click **권한 설정 열기** (Open settings), then switch on **또박** in System Settings → Privacy & Security → **Accessibility**. If it is not listed, add 또박.app with `+`. After an update this step looks different and offers **예전 권한 지우기** (see Updating below).
3. **Connect a model**: enter an API key (OpenAI, Anthropic, Google or Grok) or sign in with OpenRouter, then **키 확인** (Check key).
4. **Security**: shows once more what goes where.
5. **Tone**: pick the tone for the AI rewrite, with a before/after example (nothing is sent).
6. **Try it**: press the hotkey in a field that has mistakes in it.

<p align="center"><img src="docs/images/onboarding-1.png" width="640" alt="Setup step 1: a moving example with the real panel"></p>

<p align="center"><img src="docs/images/onboarding-2.png" width="640" alt="Step 2: switch on Accessibility for Ttobak"></p>

<table>
  <tr>
    <td><img src="docs/images/onboarding-3.png" alt="Step 3: connect a model"></td>
    <td><img src="docs/images/onboarding-4.png" alt="Step 4: security"></td>
  </tr>
  <tr>
    <td align="center">3. Connect a model</td>
    <td align="center">4. Security</td>
  </tr>
</table>

<p align="center"><img src="docs/images/onboarding-5.png" width="640" alt="Step 5: pick a tone, with a before and after example"></p>

<p align="center"><img src="docs/images/onboarding-6.png" width="640" alt="Step 6: try it"></p>

The menu bar icon opens **설정…** (Settings) and **처음 안내…** (Setup) at any time. Until the permission and a key are in place, the icon's cursor looks faint and the menu says "준비 안 됨" (not ready).

To start Ttobak when you log in, switch on **로그인 시 열기** (Open at login) in Settings. It is off by default.

**Updating:** quit Ttobak and drag the new one into Applications. Then **give the permission again**. Even if 또박 shows as switched on in System Settings → Privacy & Security → Accessibility, that entry belongs to the old version: select 또박, remove it with `−`, then switch it on again (if it is gone from the list, **권한 설정 열기** in the setup window adds it back). Since 1.3.0 there is an **예전 권한 지우기** (Remove old permission) button that removes the old entry for you.

<p align="center"><img src="docs/images/onboarding-2-updated.png" width="640" alt="Step 2 after an update: the button that removes the old permission entry"></p>

> The app is built with an ad-hoc signature (no developer certificate). **After each rebuild, switch on Accessibility again** (remove 또박 from the list and add it back). With a certificate, build with `TTOBAK_SIGN_IDENTITY="certificate name" ./scripts/build-app.sh`.

### Connect a model

#### With an API key

Pick a company, paste its key into setup step 3 (or **Settings**) and click **키 확인**. It sends one very short request.

| Company | Create a key | Default model |
|---|---|---|
| OpenAI (default) | https://platform.openai.com/api-keys | `gpt-6-luna` |
| Anthropic | https://platform.claude.com/settings/keys | `claude-haiku-5-5` |
| Google | https://aistudio.google.com/apikey | `gemini-3.1-flash-lite` |
| Grok (xAI) | https://console.x.ai | `grok-4.3` |

API use is billed by each company, separately from chat subscriptions. **모델 → 바꾸기…** (Model → Change…) lists every text model your key can use; you can also type a model id.

#### OpenRouter

- **Sign in**: **OpenRouter로 로그인** opens the browser. After you sign in and approve, the key is saved to the Keychain (OAuth PKCE, returning to a temporary `localhost` address on your Mac).
- **Paste a key**: or paste a key made at https://openrouter.ai/settings/keys.
- The default model is `openai/gpt-6-luna`. **모델 → 바꾸기…** lets you search OpenRouter's full model list (fetched from its public list), filter to free models and compare prices. Models that are not free need credits on your OpenRouter account.
- Free (`:free`) models are marked **may log or train** in the list, with a one-time notice when you first pick one. Please read [Security](#security).

<table>
  <tr>
    <td valign="top"><img src="docs/images/settings.png" width="380" alt="Settings: hotkey, model connection, notice before sending"></td>
    <td valign="top"><img src="docs/images/picker.png" width="300" alt="Model picker: search, free only, prices"></td>
  </tr>
  <tr>
    <td align="center">Settings</td>
    <td align="center">Model picker (OpenRouter list searched for “gem”)</td>
  </tr>
</table>

#### Change the hotkey

In setup step 1 or **Settings → 교정 단축키**, click **단축키 바꾸기** and press the new combination (Esc cancels).

- It must include at least one of ⌘, ⌥ or ⌃.
- If macOS already uses it (⌘Space Spotlight, ⌃Space input source, ⌘C/⌘V, screenshots and so on), Ttobak says so and lets you pick again or use it anyway.
- If macOS refuses to register it, the previous hotkey stays and Ttobak tells you.
- The default ⌃⌥K avoids the input-source switch (⌃Space, ⌃⌥Space) and Spotlight (⌘Space).

### Security

#### What goes where, and when

- **Only when you press the hotkey** does Ttobak read that field's text (or the selected part). Your normal typing is never read or sent.
- The text goes **straight from your Mac to the provider you chose** (OpenAI, Anthropic, Google, Grok or OpenRouter), with only the correction instruction and the model name. There is no Ttobak server in between, and the maker cannot see your key or your text.
- API keys are stored only in the macOS **Keychain** (service `ttobak`).
- At launch and once a day Ttobak asks **GitHub** whether there is a new version. It sends no text and no key, and you can turn it off (**설정 → 새 버전 확인**). It only tells you; it never downloads or installs a new version by itself.
- In versions after 1.3.0 it also downloads the **tone instructions** ([`prompts/tones.json`](prompts/tones.json)) from this project's GitHub at the same times, sending nothing with the request. That means whoever controls this repository controls how the 회사, 친근하게, 짧게 and 썸톡 tones rewrite text. The file cannot change the spelling correction, where your text goes or the app's fixed safety rules, and you can turn it off (**설정 → 말투 → 말투 지시문 자동 업데이트**). [What the app checks](docs/security.md#downloaded-tone-instructions).

#### Accessibility permission

Ttobak needs the Accessibility permission to read the text field you are typing in and to put the corrected text back. It reads the focused field only when you press the hotkey, and writes the corrected text only when you press Tab. It never reads password fields. You can turn the permission off at any time in System Settings → Privacy & Security → Accessibility.

Details (the paste fallback and clipboard restore, the `AXManualAccessibility` flag for Electron apps, and the source file to read): [docs/security.md](docs/security.md).

#### What the providers do with your text

Based on each provider's published policy (checked December 2026). Policies change, so check the originals for anything important.

- **OpenAI**: text sent through the API is not used for training by default and is kept for up to 30 days for abuse monitoring. ([Your data](https://developers.openai.com/api/docs/guides/your-data))
- **Anthropic**: API data is not used for training without your express permission. ([API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention))
- **Google**: on the **free tier**, your text is used to improve Google's products and may be read by people. On the paid tier it is not. ([Terms](https://aistudio.google.com/docs/terms))
- **Grok (xAI)**: we could not verify its policy. Check xAI's terms before using it.
- **OpenRouter**: logging and training depend on the provider behind each model. **Free (`:free`) models may log your text or use it for training.** You can block providers that train at [openrouter.ai/settings/privacy](https://openrouter.ai/settings/privacy) (paid and free have separate settings). ([Privacy and logging](https://openrouter.ai/docs/features/privacy-and-logging))

#### Don't use it for

> **Passwords, personal data (ID numbers, contacts, addresses, health information) or company secrets**, unless you trust the chosen provider with that text. **Especially not with free (`:free`) models.** The moment you press the hotkey, the text leaves your Mac.

### Per-app behaviour

Ttobak first sets the field's value through Accessibility. If the app refuses or the change does not take, it pastes instead ([details](docs/security.md)).

Per-app results are **in progress**: none have been checked one by one yet, so don't assume it works in a particular app.

<!-- APP-TABLE: app · read · how it was put in · notes -->

#### Known issues

- In Ttobak's own fields (key, model id, search), **⌘Z (undo) is not confirmed yet.** ⌘V, ⌘A and right-click → Paste work.

### Roadmap

For work use, text must go where your company allows. Planned, in this order (not available yet):

1. **Custom endpoint**: an OpenAI-compatible API address plus key, for a company gateway or a local model.
2. **Google Vertex AI**
3. **AWS Bedrock**

### Development

```sh
swift test                          # diff, output cleanup, model requests (fake responses), hotkeys
./scripts/build-app.sh              # test → release build → build/또박.app (version in VERSION)
./scripts/build-app.sh --install    # … and install to /Applications and open it
./scripts/build-app.sh --clean      # also clear the build cache
TTOBAK_GALLERY=build/shots .build/debug/Ttobak   # render every screen to PNG
```

- `Sources/TtobakCore`: diff, prompts, OpenAI/OpenRouter calls, model list, hotkey labels and clash checks (no UI, tested)
- `Sources/Ttobak`: the menu bar app: hotkey (Carbon), reading and writing fields (AX), the panel, setup, settings, Keychain, OpenRouter sign-in
- Look: colours, fonts and panel sizes in `Theme.swift`; window backgrounds, cards and text roles in `Surfaces.swift`
- `docs/live-test.md`: what to check in the real app after a build

---

## 한국어

> **상태:** 만든 사람이 자기 맥(macOS 26.6.2)에 설치해 쓰고 있습니다. 앱을 하나씩 정해 확인하지는 않았으므로 [앱별 동작](#앱별-동작)은 아직 **준비 중**입니다.

ChatGPT 창에 글을 붙여 넣고 "맞춤법 봐줘"라고 할 필요가 없습니다. 쓰던 자리에서 단축키를 누르면 입력창 바로 아래에 고친 글이 뜨고, Tab 한 번이면 들어갑니다.

<p align="center">
  <img src="docs/images/demo.gif" width="480" alt="글을 틀리게 쓰고 단축키를 누르면 교정본, 한 번 더 누르면 AI 정제본, Tab으로 입력창에 들어가는 모습">
</p>

화면 그림은 [위 영어 부분](#english)에 모두 있습니다.

### 쓰는 법

**1. 글을 쓰다가 ⌃⌥K**: 지금 입력창의 글(선택한 부분이 있으면 그 부분만)을 읽어 바로 아래에 **맞춤법** 교정본을 띄웁니다. 바뀐 곳은 쪽빛으로 표시됩니다.

- 쪽빛 글자에 옅은 바탕: 새로 들어간(바뀐) 글자
- 옅은 바탕에 밑줄: 새로 띄어 쓴 자리
- 가는 세로 막대: 붙여 쓴 자리
- 작고 옅은 취소선: 바꿀 글자 없이 지운 글자

**2. ⌃⌥K 한 번 더**: 같은 자리에 **AI 정제**본이 뜹니다. 뜻, 언어, 말투(반말/존댓말), 길이는 그대로 두고 더 매끄럽게 다듬은 글입니다. 또 누르면 교정본으로 돌아갑니다. 두 결과를 모두 기억하므로 다시 요청하지 않습니다.

글이 길면 만들어지는 대로 바로바로 보여 주고, 패널에 다 안 들어가면 **크게 보기**로 화면 가운데에 크게 펼칠 수 있습니다.

**말투** (1.3.0부터): AI 정제가 보일 때 칩이나 ← → 키로 말투를 고릅니다. **기본**(지금 말투 그대로, 처음 설정), **회사**(정중한 존댓말), **친근하게**, **짧게**, **썸톡**(가볍고 장난스럽게. 1.3.0 다음 버전부터는 날 선 말도 기분 안 상하게 돌려서), 그리고 설정에 한 줄로 적는 **내 말투**. **말투를 바꾸면 글을 다시 보내므로** 요청이 한 번 더 나갑니다. 이미 본 말투로 돌아가면 다시 보내지 않습니다. 맞춤법 교정은 말투를 바꾸지 않습니다. 기본값은 처음 안내나 **설정 → 말투**에서 정하거나, 패널의 **기본으로**를 누릅니다.

<p align="center"><img src="docs/images/tones.png" width="504" alt="말투 칩이 있는 AI 정제 패널, ‘회사’를 고른 모습"></p>

**3. Tab으로 넣기, Esc로 닫기**: 지금 보이는 쪽이 입력창에 들어갑니다. Tab과 Esc는 패널이 떠 있을 때만 가로챕니다.

고칠 곳이 없으면 그렇게 알려 줍니다.

### 설치

또박은 **메뉴바**에 살고 Dock에는 아이콘이 없습니다. 아이콘이 안 보이면(아이콘이 많거나 노치에 가려질 수 있어요) Spotlight나 Applications에서 앱을 한 번 더 열면 설정 창이 뜹니다. ⌘를 누른 채 메뉴바 아이콘을 끌면 순서를 바꾸거나 다른 것을 빼서 자리를 만들 수 있습니다.

**내려받기:** [Ttobak.dmg](https://github.com/Taylor0819/ttobak/releases/latest/download/Ttobak.dmg) (macOS 14 이상)를 열고 또박을 Applications로 끌어다 놓습니다. Apple 공증을 받지 않은 앱이라, 처음 열 때 시스템 설정 → 개인정보 보호 및 보안 → **그래도 열기**를 눌러야 합니다.

**직접 빌드하려면:**

필요한 것: macOS 14 이상, Xcode(또는 Command Line Tools)의 Swift 6.

```sh
git clone https://github.com/Taylor0819/ttobak.git
cd ttobak
./scripts/build-app.sh --install   # 테스트 → 빌드 → /Applications/또박.app에 설치하고 실행
```

앱은 **/Applications**(응용 프로그램)에 있어야 Spotlight와 Launchpad에서 찾을 수 있습니다. `--install`이 그곳으로 옮겨 줍니다. 빼면 `build/`에만 있습니다.

처음 실행하면 안내 창이 열립니다. 여섯 단계입니다.

1. **사용 방법**: 움직이는 예시와 지금 단축키. 여기서 **단축키 바꾸기**도 됩니다.
2. **손쉬운 사용 권한**: **권한 설정 열기**를 누르고 시스템 설정 → 개인정보 보호 및 보안 → **손쉬운 사용**에서 **또박**을 켭니다. 목록에 없으면 `+`로 또박.app을 추가합니다. 업데이트한 뒤에는 이 단계가 **예전 권한 지우기** 화면으로 바뀝니다(아래 ‘업데이트할 때’).
3. **모델 연결**: API 키(OpenAI·Anthropic·Google·Grok)를 넣거나 OpenRouter로 로그인한 뒤 **키 확인**.
4. **보안**: 무엇이 어디로 가는지 한 번 더 보여 줍니다.
5. **말투**: AI 정제에 쓸 말투를 전·후 예시를 보며 고릅니다(아무것도 보내지 않습니다).
6. **써 보기**: 틀린 글이 들어 있는 칸에서 직접 눌러 봅니다.

<p align="center"><img src="docs/images/onboarding-1.png" width="640" alt="처음 안내 1단계: 움직이는 사용 예시"></p>

<p align="center"><img src="docs/images/onboarding-2.png" width="640" alt="2단계: 손쉬운 사용에서 또박 켜기"></p>

<p align="center"><img src="docs/images/onboarding-3.png" width="640" alt="3단계: 모델 연결"></p>

<p align="center"><img src="docs/images/onboarding-4.png" width="640" alt="4단계: 글이 어디로 가는지"></p>

<p align="center"><img src="docs/images/onboarding-5.png" width="640" alt="5단계: 말투 고르기"></p>

<p align="center"><img src="docs/images/onboarding-6.png" width="640" alt="6단계: 직접 써 보기"></p>

메뉴바의 또박 아이콘에서 **설정…**과 **처음 안내…**를 언제든 다시 열 수 있습니다. 권한이나 키가 아직 없으면 아이콘의 커서가 흐리게 보이고, 메뉴 맨 위에 "준비 안 됨"이라고 나옵니다.

로그인할 때 저절로 켜려면 설정에서 **로그인 시 열기**를 켜세요. 처음에는 꺼져 있습니다.

**업데이트할 때:** 또박을 종료하고 새 앱을 Applications에 덮어씁니다. 그리고 **권한을 다시 줘야 합니다.** 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에 또박이 켜져 있어도 예전 버전의 것입니다. 또박을 고르고 `−`로 지운 뒤 다시 켜 주세요(목록에 없으면 안내 창의 **권한 설정 열기**가 다시 올려 줍니다). 1.3.0부터는 **예전 권한 지우기** 버튼이 대신 지워 줍니다.

<p align="center"><img src="docs/images/onboarding-2-updated.png" width="640" alt="업데이트한 뒤의 2단계: 예전 권한 지우기 버튼"></p>

> 개발자 인증서 없이 애드혹 서명으로 빌드합니다. **다시 빌드할 때마다 손쉬운 사용을 한 번 더 켜야** 합니다(목록에서 또박을 지우고 다시 추가). 인증서가 있으면 `TTOBAK_SIGN_IDENTITY="인증서 이름" ./scripts/build-app.sh`로 빌드하세요.

### 모델 연결

#### API 키로 연결

회사를 고르고, 처음 안내 3단계(또는 **설정**)에 키를 붙여 넣은 뒤 **키 확인**을 누릅니다. 아주 짧은 요청 하나를 보내 봅니다.

| 회사 | 키 만드는 곳 | 기본 모델 |
|---|---|---|
| OpenAI (기본) | https://platform.openai.com/api-keys | `gpt-6-luna` |
| Anthropic | https://platform.claude.com/settings/keys | `claude-haiku-5-5` |
| Google | https://aistudio.google.com/apikey | `gemini-3.1-flash-lite` |
| Grok (xAI) | https://console.x.ai | `grok-4.3` |

API 요금은 각 회사가 청구하며, 채팅 구독과는 따로입니다. **모델 → 바꾸기…**에는 그 키로 쓸 수 있는 글 모델이 모두 나오고, 모델 id를 직접 넣을 수도 있습니다.

#### OpenRouter

- **로그인**: **OpenRouter로 로그인**을 누르면 브라우저가 열립니다. 로그인·승인하면 키가 키체인에 저장됩니다(OAuth PKCE, 이 맥의 `localhost` 임시 주소로 돌아옵니다).
- **키 직접 입력**: https://openrouter.ai/settings/keys 에서 만든 키를 붙여 넣어도 됩니다.
- 기본 모델은 `openai/gpt-6-luna`입니다. **모델 → 바꾸기…**에서 OpenRouter의 전체 모델 목록(공개 목록을 그때 받아 옴)을 검색하고, **무료만** 걸러 보고, 가격을 비교해 고를 수 있습니다. 무료가 아닌 모델은 OpenRouter 계정에 크레딧이 있어야 합니다.
- 무료(`:free`) 모델에는 목록에서 **기록·학습 가능** 표시가 붙고, 처음 고를 때 한 번 안내가 뜹니다. 아래 [보안](#보안)을 꼭 읽어 주세요.

#### 단축키 바꾸기

처음 안내 1단계나 **설정 → 교정 단축키**에서 **단축키 바꾸기**를 누르고 새 조합을 누릅니다(Esc는 취소).

- ⌘·⌥·⌃ 중 하나 이상이 들어가야 합니다.
- macOS가 이미 쓰는 조합(⌘Space Spotlight, ⌃Space 한/영 전환, ⌘C·⌘V, 화면 캡처 등)이면 알려 주고, **다시 고르기**와 **그래도 쓰기** 중에 고르게 합니다.
- macOS가 등록을 거부하면 원래 단축키로 돌아가고 그렇다고 알려 줍니다.
- 기본값 ⌃⌥K는 한/영 전환(⌃Space, ⌃⌥Space)과 Spotlight(⌘Space)를 피해서 골랐습니다.

### 보안

#### 무엇이, 언제, 어디로 가나요

- **단축키를 누를 때만** 그 입력창의 글(선택한 부분이 있으면 그 부분만)을 읽습니다. 평소 타이핑은 읽지도 보내지도 않습니다.
- 읽은 글은 고치라는 지시문, 모델 이름과 함께 **이 맥에서 고른 곳(OpenAI·Anthropic·Google·Grok·OpenRouter 중 하나)으로 바로** 갑니다. 중간에 또박 서버는 없고, 만든 사람은 키도 글도 볼 수 없습니다.
- API 키는 이 맥의 **키체인**(서비스 이름 `ttobak`)에만 저장됩니다.
- 앱을 켤 때와 하루 한 번 **GitHub**에 새 버전이 있는지 확인합니다. 글과 키는 보내지 않고, 끌 수 있습니다(**설정 → 새 버전 확인**). 알려 주기만 하고 새 버전을 저절로 받거나 설치하지 않습니다.
- 1.3.0 다음 버전부터는 같은 때에 이 프로젝트의 GitHub에서 **말투 지시문**([`prompts/tones.json`](prompts/tones.json))도 받습니다. 요청에는 아무것도 싣지 않습니다. 다만 이 저장소를 쥔 사람이 회사·친근하게·짧게·썸톡이 글을 어떻게 바꿀지 정한다는 뜻입니다. 이 파일은 맞춤법 교정, 글을 보내는 곳, 앱의 안전 규칙은 바꿀 수 없고, 끌 수 있습니다(**설정 → 말투 → 말투 지시문 자동 업데이트**). [앱이 검사하는 것](docs/security.md#내려받는-말투-지시문).

#### 손쉬운 사용 권한

또박은 지금 쓰는 입력창의 글을 읽고 고친 글을 다시 넣으려고 손쉬운 사용 권한이 필요합니다. 포커스된 입력창은 단축키를 누를 때만 읽고, 고친 글은 Tab을 누를 때만 넣습니다. 비밀번호 칸은 읽지 않습니다. 권한은 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 언제든 끌 수 있습니다.

자세한 내용(붙여넣기로 대신할 때와 클립보드 되돌리기, Electron 앱을 위한 `AXManualAccessibility`, 직접 읽어 볼 소스 파일): [docs/security.md](docs/security.md#한국어).

#### 제공사는 받은 글을 어떻게 다루나요

각 제공사의 공개 정책 기준입니다(2026년 12월 확인). 바뀔 수 있으니 중요한 글이라면 원문을 직접 확인하세요.

- **OpenAI**: API로 보낸 글은 기본적으로 모델 학습에 쓰이지 않습니다. 남용 감시를 위해 최대 30일 보관됩니다. ([Your data](https://developers.openai.com/api/docs/guides/your-data))
- **Anthropic**: 허락 없이는 API로 보낸 글을 모델 학습에 쓰지 않습니다. ([API and data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention))
- **Google**: **무료 구간**으로 보낸 글은 제품 개선에 쓰이고 사람이 읽을 수 있습니다. 유료는 개선에 쓰지 않습니다. ([약관](https://aistudio.google.com/docs/terms))
- **Grok (xAI)**: 정책을 확인하지 못했습니다. 쓰기 전에 xAI 약관을 직접 확인하세요.
- **OpenRouter**: 모델 뒤에 있는 실제 제공사마다 기록·학습 정책이 다릅니다. **무료(`:free`) 모델은 보낸 글을 기록하거나 학습에 쓸 수 있습니다.** [openrouter.ai/settings/privacy](https://openrouter.ai/settings/privacy)에서 학습하는 제공사로 보내지 않도록 막을 수 있습니다(유료·무료 설정이 따로 있습니다). ([Privacy and logging](https://openrouter.ai/docs/features/privacy-and-logging))

#### 이런 글에는 쓰지 마세요

> **비밀번호, 개인정보(주민등록번호·연락처·주소·건강 정보 등), 회사 기밀이 담긴 글**에는 또박을 쓰지 마세요. 고른 제공사를 그 글을 맡길 만큼 믿을 수 있을 때만 예외입니다. **무료(`:free`) 모델로는 특히 보내지 마세요.** 단축키를 누르는 순간 그 글은 이 맥을 떠납니다.

### 앱별 동작

고친 글은 먼저 손쉬운 사용으로 입력창 값을 직접 바꿉니다. 앱이 거부하거나 반영되지 않으면 붙여넣기로 바꿉니다([자세히](docs/security.md#한국어)).

앱별 확인 결과는 **준비 중**입니다. 아직 앱을 하나씩 확인하지 않았으니, 특정 앱에서 된다고 가정하지 마세요.

#### 알려진 문제

- 또박의 입력칸(키, 모델 id, 검색)에서 **⌘Z(실행 취소)가 되는지는 아직 확인하지 못했습니다.** ⌘V·⌘A와 오른쪽 클릭 → 붙여넣기는 됩니다.

### 로드맵

회사 업무에 쓰려면 회사가 허락한 곳으로 보내야 합니다. 다음 순서로 넣을 예정입니다(아직 없음).

1. **사용자 지정 주소**: OpenAI 호환 API 주소 + 키. 회사 게이트웨이나 로컬 모델도 여기에 해당합니다.
2. **Google Vertex AI**
3. **AWS Bedrock**

### 개발

```sh
swift test                          # 차이 계산·출력 정리·모델 요청(가짜 응답)·단축키
./scripts/build-app.sh              # 테스트 → 릴리스 빌드 → build/또박.app (버전은 VERSION 파일)
./scripts/build-app.sh --install    # … 그리고 /Applications에 설치해 실행
./scripts/build-app.sh --clean      # 빌드 캐시까지 지우고 처음부터
TTOBAK_GALLERY=build/shots .build/debug/Ttobak   # 모든 화면을 PNG로
```

- `Sources/TtobakCore`: 차이 계산, 프롬프트, OpenAI·OpenRouter 호출, 모델 목록, 단축키 표기·겹침 확인 (UI 없음, 테스트 대상)
- `Sources/Ttobak`: 메뉴바 앱. 단축키(Carbon), 입력창 읽기·쓰기(AX), 패널, 처음 안내, 설정, 키체인, OpenRouter 로그인
- 겉모양: 색·글꼴·패널 치수는 `Theme.swift`, 창 바탕·카드·글자 역할은 `Surfaces.swift`
- `docs/live-test.md`: 빌드 뒤 실제 앱에서 확인하는 목록
