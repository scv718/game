# 21 · 타이틀 및 설정 / UI-UX v0.2
기준 integration/v3-combat-village. title_screen.gd/tscn, options_menu.gd/tscn, game_settings.gd, audio_manager.gd, save_game_3d.gd, project.godot 확인. 개발 브랜치 수정 없음.

## 타이틀
실제 명칭 황혼의 성채 / Twilight Citadel(현재 코드 표시명, 최종 상표 확정 아님). project main_scene=title_screen.tscn. 기존 village.webp (blob 3dd59e2a858e8ad1c0069e2f13a5f690890298a4) 원본 재사용, data URI로 HTML/SVG 자체 포함. 좌측 330px 메뉴, 왼쪽 어두운 gradient, 배경 유지; 새 게임/불러오기/옵션/게임 종료만. 실제 제목 46px 기준. 새 게임은 main_3d.tscn 전환, 성공 시 unpause, 실패 메시지. 타이틀은 paused. 별도 챕터 선택/계속하기/난이도/세이브 삭제 없음. 불러오기 수동 manual/아침 자동 auto 두 슬롯, day/saved_at만 조회. 비어 있거나 읽기 불가면 disabled; 기존 코드에서 둘 구분 없음. 날짜 tooltip 대신 노출 제안, Esc/뒤로, 기존 초기 focus 유지. pending_load 존재 시 deferred enter. 실제 앱 종료/씬 이동은 프로토타입 미수행.

## 옵션
공통 1070×700 중앙 창 제안, 좌 화면 및 조작, 우 오디오, 하단 인게임 저장. 1280×720 이하 세로 스크롤/clamp 및 영어 긴 문구 검증 필요. 타이틀에서 게임 속도/저장 숨김, 뒤로; 인게임 Esc 열기, 닫기 시 기존 pause 또는 선택 속도 유지. GameTime GAME_SPEEDS=[0,1,2], 옵션 열면 tree paused, 속도 선택 시 _was_paused=false, 메뉴 닫으면 0만 정지. 설정 즉시 적용, 별도 저장/취소/초기화 버튼 없음. 창/전체화면, F11/Alt+Enter, 마우스 가두기(창 내부 클릭 이후, 포커스 잃으면 해제), 미니맵 표시, 카메라 이동 50~300% step10%, 한국어/영어. game_settings.cfg 저장. 실제 해상도/프레임 제한/VSync/키 바인딩/그래픽 품질 지원 없음. 영어는 일부 코드가 하드코딩 한글이므로 전체 현지화 완료로 간주 금지; 시안 영어 레이블은 신규 번역 제안. 오디오 Master/Music/SFX/Ambient 0~100 step5, SFX는 UI 함께 변경, 음소거 Master bus mute 및 기존 값 유지, 슬라이더 비활성. drag 종료/메뉴 닫기 저장, mute 즉시 저장(audio_settings.cfg). 기존 slider를 실제 구현에서 유지, HTML은 +/- 단계 모형. 예시 음량은 설정 기본값 주장 아님. AudioManager 없을 때 오디오 영역 생략. HTML/SVG 배경은 타이틀만 실제 이미지, 인게임은 단색 placeholder.

## 저장 및 복구
SaveGame3D.save_block_reason 우선 순서 준비 중/밤/두 원정 구현 중 하나 active/keep 파괴. auto 아침 deferred save_slot(auto), 같은 가드로 실패 가능(매일 성공 보장 아님). 수동 저장은 manual 덮어쓰기. 인게임 로드는 저장 가능 조건과 별개, 두 슬롯 및 서비스 존재 검사. request_load는 pending 기록 후 1x 및 OS.set_restart_on_exit/quit. 현재 진행 손실, 확인 대화상자는 신규 UX 제안(현재 구현 즉시 restart), mock은 확인 후 상태 변경만. 타이틀 queue_load→씬 진입, _init_world에서 pending 소모/복원; 실패 push_warning만 있어 실제 플레이에 실패 안내 추가 QA. slot_info는 JSON dictionary 파싱, 버전/스키마 충분 검증 없음. save_slot은 직접 파일 WRITE(원자적 교체/백업 없음). save_slot/apply 실패 처리 보강 별도 개발.
capture/_apply_ledger로 사망 기록과 next_id/originals 저장 복원 확인(19번의 미확인 사항 보완). KingdomLetters profile/trust/letters는 capture에 없음. 서신 저장 미지원 유지. 실제 세이브에 대한 성공 테스트 미실행. 타이틀/설정 표시 언어에 일부 신규 번역, 실제 서비스 경합/OS restart/설정 저장 오류/포커스/Esc 다른 UI 우선순위 검증 필요.

## 결과물
title.svg, load.svg, options-title.svg, options-game.svg, options-save-blocked.svg, title-settings.html, TESTS.md. 동일 render() 기반. 실제 이미지 재사용, 날짜/슬롯/음량은 예시. HTML 새 게임/종료/저장/불러오기/설정은 fixture만 변화, 실제 OS/AudioServer/GameSettings/저장 파일 미연동. 순수 로직 22개 통과. 브라우저/Godot 미실행. 실제 슬라이더 drag, 스크롤, 키보드 focus 유지, 이미지 crop/한글 폰트, 1280×720 검수 미완료.
