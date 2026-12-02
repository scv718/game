# 20 · 왕국 서신 / UI-UX v0.2
기준 integration/v3-combat-village, DESIGN_SYSTEM. scripts/kingdom_letters.gd, kingdom_letters_ui_3d.gd, kingdom_llm.gd, command_hud_3d.gd 직접 확인. 개발 브랜치 수정 없음.

## 진입/화면
영주 저택(keep) 선택→CommandHud3D 왕국 서신 버튼→KingdomLettersUI3D.open_in, Esc/닫기. 전용 단축키 없음. 시간 정지 호출 없음. 1160×705 중앙 창 제안, 상단 신원/신뢰/전령, 좌 작성, 우 서신 목록 및 선택 상세(기존은 최신순 카드 전체/열 때 읽음 처리). 독립 ScrollContainer/긴 서신 자동 줄바꿈, 1280×720 및 1920×1080, 초점/IME/입력 차단 QA. HTML 고정 SVG 축소와 실제 입력 오버레이, 고정 예시 최대 3행·본문/답신 일부 줄 수 제한; 실제 구현에서는 모든 기록/전체 본문 스크롤. 기존 신뢰 0~100 표시, 신원은 확인되지 않은 본인 주장. 장식 종이/캐릭터 신규 이미지 없음. 읽음은 현 _refresh에서 도착 카드 전부 읽음; 개별 선택 시 읽음은 신규 정책이므로 이번 유지. UI에 미도착 reply/decision/parsed/effects 노출 금지. 정찰/원정과 별개. 왕국 요구 퀘스트 목록, 별도 협상 실행, 수신 거절/취소, 보상 수동 수령 없음(현재 미지원).

## 실제 발송
첫 INTRO 자유 서신 4자 이상(trim), 무료, 신원 도착 시 기록. 초기 신뢰50, 내력 APPOINTED55/INHERITED50/MERCENARY_CONTRACT45/SELF_PROCLAIMED35/USURPED25/UNKNOWN40. 이름12/직함16/요약80자, 엔진 검증. 일반은 낮만, 한 통(in_transit에 writing 포함), 400자(원본 길이), 5골드 발송 시 차감, AUTO 빈 본문 불가, 명시 선택은 빈 본문 허용. CHOICES 8종 그대로(자동/병력/식량/세금/방어 자재/게이트 보고/불만/안부). 병력·식량만 수량 SpinBox 0~200, step5. AUTO 해석에서 식량 cap2000, 병력200, 세금/교역100, 기타1000; UI 수량 상한과 다름. 수량0 기본 지원 규칙. send_block 그대로 사용, 클릭 시 send 재검증. 성공 시 본문 비움/자동 선택 복귀, 수량 유지. 실패 시 초안 유지. 차단 이유와 글자 수 표시, 초안 길이 초과 허용하되 발송 불가. TRAVEL_DAYS=2, writing→in_transit→arrived; writing/in_transit 모두 같은 전령 이동 상태로 보이고 예정일 표시. 아침 deliver_due에 효과 자동 적용, 미완성 답신은 엔진/문장 틀로 대체. 글 작성 완료는 도착 아님. 신원 거절/UNCLEAR 시 첫 서신 재시도 가능(도착 이후). 현재 send_block에는 INTRO 재발송의 명시 가드가 없지만 UI는 needs_intro에 따라 차단.

## 엔진과 LLM
LLM은 해석과 문체, 결정은 엔진. input_guard→명시 선택 또는 AUTO JSON/낱말 분류→validate_parse→decide→reply/output_guard 2회 시도→template fallback. 로컬 서버가 없거나 실패해도 진행. UI llm_available은 파일 존재 기반이며 실제 health/응답 성공 보장 아님. 출시용 배포 경로/모델 동봉 미확정. 실제 UI에 모델명·프롬프트/검사 규칙/세계관 비밀 노출 금지. 왕실 문체 유지, 수치·지원은 도착한 효과와 구분. 신뢰 변경 요청 등 서신 자체로 엔진 상태 변경 불가.
지원 f=0.5+trust/100, 같은 지원 3일 이내 거절(결정 시점 기록). 병력: trust<25 거절, 그 외 병력 대신 round(40f) 골드, 신뢰−2. 식량>300이면 20 공출(실제 보유 상한), 아니면 min(요청 또는40,round(60f)), 신뢰−1. 세금 감면은 round(20f) 골드 환급, 신뢰−1(세율 변경 아님). 방어 자재 round(30f) 목재/round(20f) 석재. 게이트 보고 조사단 문구 및 신뢰+3(실제 조사단 actor 없음). 불만 −3, 교역 거절, 재협상 접수. 신뢰 0~100 clamp. 효과 문자열은 _apply 반환, GRANT 자원 add 반환/용량 미검증, TRUST_CHANGE는 요청 변화량 출력으로 clamp 후 실제 변화량과 다를 수 있음. 따라서 별도 자원 입고 확정/실제 delta 계산은 원장 검증 필요.

## 발견한 QA
deliver_due가 늦은 LLM의 작성 작업을 취소하지 않고 _compose가 await 이후 arrived letter의 decision/reply를 다시 변경하거나 _last_grant를 변경할 가능성; 실제 적용 효과는 도착 시점에만, UI는 후속 변경을 확정 결과처럼 표시하지 않도록 엔진에서 immutable delivery snapshot 필요. output_guard는 숫자·문체 등 검사이나 의미상 모든 지원 주장의 정확성 보장하지 않음. send spend 반환/원장 경합, 신뢰 clamp 표시 확인. 서신/신뢰/신원은 서비스 주석상 저장 미지원. 영주 저택의 새 답신 표시는 unread_count로 조회, UI refresh 시 전부 읽음. 고정 UI 열림 중 상태 변경 및 골드 변경 refresh, 긴 응답 스크롤/IME 검증.

## 결과물
letter-intro.svg, letter-compose.svg, letter-transit.svg, letter-arrived.svg 및 letters.html 공통 렌더러. 예시 신원 아스달 및 식량50 요청, 실제 LLM/원장 없음. QA 다음 아침/작성 완료/밤/잔액/리셋. 첫 신원 및 식량50 사례만 결정 모형, 나머지는 접수 예시(실제 엔진 판정 아님). 발송/도착/신뢰 변화 순수 로직 20개 통과. 브라우저/Godot 미실행. 실제 텍스트, 저장, 비동기 경쟁, 스크롤/해상도 검증 필요.
