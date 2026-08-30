# Logs

## 2026-08-30 — 토글 끄기가 실패로 잡히던 문제, 0.1.1

- 변경 파일: `Sources/MacSettingOverrider/Core/DefaultsService.swift`, `Core/OverrideStore.swift`, `App/OverrideListView.swift`
- 요약: `defaults delete`의 "키 없음" 판정을 메시지 문자열 대신 최종 상태로 바꿨습니다.

오버라이드를 끄면 키는 실제로 지워지는데 앱은 `Domain (com.microsoft.rdc.macos) not found` 에러를 띄웠습니다. **`defaults`는 같은 상황을 명령마다 다른 문구로 보고합니다** — 없는 키를 `read`하면 "does not exist", `delete`하면 "Domain (…) not found. Defaults have not been changed."입니다. 처음 구현이 전자만 성공으로 허용해서 후자가 실패로 잡혔습니다.

문구를 하나 더 매칭하는 대신 **최종 상태를 확인하는 방식으로 바꿨습니다.** delete가 non-zero로 끝나면 그 키를 다시 읽어보고, 없으면 성공으로 칩니다. 요청받은 일(키가 없는 상태)이 달성됐으면 성공이라는 기준이라, macOS가 문구를 바꿔도 깨지지 않습니다.

에러가 애초에 뜬 이유는 delete가 두 번 호출됐기 때문입니다. SwiftUI Toggle의 커스텀 Binding은 한 번의 조작에 set을 두 번 호출할 수 있습니다. `setEnabled`가 이미 목표 상태면 즉시 반환하도록 막았습니다.

부수적으로 에러 배너가 푸터와 겹쳐 렌더링되던 것(`layoutPriority`), `defaults`의 stderr 앞에 붙는 타임스탬프·PID 라인이 그대로 노출되던 것도 정리했습니다.

## 2026-08-30 — 첫 구현, 0.1.0

- 변경 파일: 프로젝트 전체 (신규)
- 요약: 앱별 preference 도메인 오버라이드를 GUI로 관리하는 유틸. SwiftPM + SwiftUI, macOS 14+.

Windows App(RDP)이 외장 모니터 단독 환경에서 세션 상하를 잘라먹는 문제를 `defaults write com.microsoft.rdc.macos AppleMenuBarVisibleInFullscreen -bool false`로 해결한 것이 출발점입니다. 같은 패턴을 앞으로도 쓸 텐데 터미널 명령을 어딘가에 적어두는 방식은 오래 못 가서, 목록으로 관리하는 앱으로 만들었습니다.

**⚠️ `defaults` 프로세스 호출은 바꾸지 말 것.** `CFPreferencesSetAppValue`가 더 깔끔해 보이지만 샌드박스 타겟에서 조용히 틀립니다. 샌드박스 앱은 `~/Library/Containers/<id>/Data/Library/Preferences/`에서 읽는데, 비샌드박스인 우리 프로세스가 CFPreferences로 쓰면 `~/Library/Preferences/`로 갑니다. 타겟이 절대 읽지 않는 위치라 아무 일도 안 일어나고, 에러도 안 납니다. `defaults` 명령은 컨테이너를 감지해 리다이렉트해줍니다.

**메뉴바 앱으로 만들었다가 창 앱으로 되돌렸습니다.** "Dock 고정은 안 함"을 `LSUIElement`(Dock 미표시)로 읽고 `MenuBarExtra`로 갔는데, 의도는 메뉴바 상주가 아니라 평범한 창 앱이었습니다. `WindowGroup` + `.defaultSize(620×660)`로 전환하고 `LSUIElement`를 `false`로 되돌렸습니다. Add를 시트로 띄우는 구조도 이때 정리했습니다 — `.window` 스타일 MenuBarExtra에서는 시트가 팝오버 dismiss와 충돌해 뷰 전환으로 우회했었는데, 창 앱이 되면서 시트가 자연스러워졌습니다.

**이름은 DockSettingOverrider로 시작했다가 MacSettingOverrider가 됐습니다.** 실제로는 임의의 앱 × 임의의 키를 다루는 범용 도구라 Dock은 오히려 다루지 못하는 대상(앱이 아니라 시스템 프로세스라 앱 스캔에 안 잡힘)이었습니다. GitHub 리포 생성 전에 바꿔서 비용은 없었습니다.

**값 타입을 스칼라 4종으로 제한한 것은 의도적입니다.** 배열·딕셔너리 편집기를 어설프게 만들면 plist를 망가뜨리는 통로가 됩니다. 손으로 관리할 가치가 있는 오버라이드는 대부분 스칼라입니다.

토글 off는 키를 지우되 행과 값은 store에 남깁니다. 다시 켤 때 값을 새로 입력하지 않아도 되게 하려는 것이고, 그래서 "적용된 상태"의 진실은 `defaults`에, "관리 대상"의 진실은 앱 store에 나뉘어 있습니다. 둘이 어긋나면(터미널에서 직접 고쳤다든지) 행에 "Changed outside this app" 경고를 띄웁니다.
