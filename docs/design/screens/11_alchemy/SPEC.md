# 11 · 연금술 길드 / UI-UX v0.2

상태: 검토용 초안. 분석 기준 integration/v3-combat-village. DESIGN_SYSTEM.md / WORKFLOW.md / 09_cooking / 10_market 연계.

## 책임과 동선
ShopInteriorUI의 svc_alchemy 기존 alchemy.png, alchemy.json 및 점원/조합 플라스크 위치, ambience shader 유지. 플라스크 → open_section("alchemy", ["제조"]), 점원 → ["물약 판매","길드 성장"]. 전체 물자창의 기존 경로 유지. 내부 시간 정지/복원은 ShopInteriorUI 단일 소유; 상세 닫기→내부, Esc/나가기→마을. 화면간 전환에서 시간 깜박임 금지. 제조에서 점원 기능으로 전환하는 실제 동선은 내부 복귀 후 점원 클릭; HTML의 전체 탭은 검수 편의. 재료 거래는 시장, 장착은 용병/원정 준비. 자동 생산, 대량 제작, 물약 구매, 신규 포션, 등급 가챠, 쿨다운/밸런스 변경 추가 금지.

## 레이아웃
1600×900 전체화면, 공통 헤더 52px/하단 57px. 좌측 W520 기존 배경 512×288 nearest 및 플라스크/점원 클릭 영역(정규화 JSON), 자원 보관함(약초, 달빛버섯, 비전 가루, 유령 정수, 석재, 골드) 및 현재 길드 상태. 우측 W1020 제작/판매/성장 패널. 제조: 회복/강화 실제 분류만(전체 필터 신규 편의), 아이콘+이름+재고+필요 레벨+잠김 사유 목록; 상세 현재/필요 재료, 효과 기준값→현재값, 자동 사용 조건/대상, 결과 재고 +1, 하단 실행 버튼. 잠긴 포션도 선택해 내용 조회. 판매: 동일 품목 목록과 개당 매입 가격(플레이어 판매), 보유→감소, 골드→증가; 1개 판매만. 구매 버튼 없음(buy=0). 성장: Lv1~3 단계 표, 해금 대상, 효과 배율, 다음 단계 비용과 보유량, 성장 전후 효과 및 확인. 레벨을 포션 희귀도로 부르지 않음. 1280×720 이상 본문 독립 스크롤, 실행 버튼 하단 고정, 1px 테두리, PC 키보드 포커스. 실제 PNG/SVG 아이콘 및 기존 배경 내장, 점원 그림/애니메이션은 엔진 유지, 시안 라벨만.

## 실제 포션 정의
PotionData.DEFINITIONS / AlchemyGuild3D.SHOP. 전부 1회 제조 1병, max_stack=3은 개인 슬롯의 정의값(마을 저장 한도나 전투당 사용 횟수가 아님).
| 포션 | 분류 | 해금 | 재료 | 기본 효과 | 발동 | 플레이어 판매가 |
|---|---|---|---|---|---|---:|
| 치유 포션 | 회복 | Lv.1 | 약초 2 | 30 HP | HP 30% 이하 | 10 G |
| 상급 치유 포션 | 회복 | Lv.2 | 약초 2, 비전 가루 1, 유령 정수 1 | 50 HP | HP 30% 이하 | 22 G |
| 힘의 물약 | 강화 | Lv.2 | 약초 3, 달빛버섯 1 | 20% | 원정 전투 시작 | 18 G |
| 철갑 물약 | 강화 | Lv.3 | 약초 3, 석재 2, 비전 가루 1 | 20% | 원정 전투 시작 | 26 G |
시장 가격표의 약초/달빛버섯/비전 가루/석재 사용. 유령 정수는 던전 전용. 판매 가격 고정. 길드 레벨은 가격에 영향 없음. 제조와 판매 모두 해당 포션 레벨 필요. 상급 포션이 잠긴 경우 예상 효과를 '해금 시'로만 표기. 상급 치유/달빛버섯 아이콘은 실제 SVG 경로 확인하여 사용.

## 효과 및 실제 사용
AlchemyGuild3D.EFFECT_MULT 1.0/1.15/1.3. MercenaryPotionService.effect_amount = roundi(base×mult); 소비 시점 현재 길드 배율 적용, 생산 시 레벨을 포션에 저장하지 않는다. 예: 치유 30/35/39 HP, 상급 Lv2 58/Lv3 65 HP, 힘 Lv2 +23%/Lv3 +26%, 철갑 Lv3 피해 −26%. 회복은 최대 HP 초과 금지. 개인 auto_consume은 생존/슬롯 보유/재고/HP≤30%/미소비 조건, 한 Actor의 consumed flag로 1회 제한, 실제 차감 성공 후 적용. 이 경로는 BATTLE_START 포션을 거부함. BATTLE_START는 consume_battle_start 및 Actor.apply_potion_buff에 별도 함수 확인. 힘/철갑은 정의상 원정 전투 시작, 야간 방어에서 자동 발동한다고 표기 금지. DungeonExpedition.POTION_SLOTS=2, draft_cycle_potion 및 보유/예약 검사 확인; 실제 원정 전투 루프에서 적용·지속·재사용 조건의 전체 연결은 미검증. 상세에 '원정 시작용 · 실제 적용 경로 추가 검증' 표시. 기존 target_of의 정예 표기는 UI 안내이며 전체 일반병 버프 아님. 포션 장착/자동 사용을 이 제조창에서 제공하지 않는다.

## 성장 및 파괴
Lv1 치유, Lv2 상급 치유/힘, Lv3 철갑. Lv2 골드40+약초10; Lv3 골드80+약초20+석재20. AlchemyGuild3D.find/level_of/guild_level/effect_mult/next_cost/upgrade_block/upgrade. 파괴된 길드는 upgrade_block의 '먼저 고치세요', 기존 레벨 해금 및 제조/판매 제한에는 파괴 체크 없음. 길드 노드가 아예 없으면 guild_level=1. 성장 중 비용/레벨을 재검증, 다중 spend의 부분 차감 가능성을 QA에 기록. 현재 upgrade_block에 주야 제한 없음; HUD 접근 정책 유지, 새로운 야간 제한 임의 추가 금지. 실제 UI의 성장/판매는 _action_busy 미적용 및 실패 피드백 부족, 공통 busy/실패 사유/원장 재조회 적용 제안. 판매에서 shop_block은 골드 보관 한도를 사전 검사하지 않지만 apply_transaction은 검사하므로 UI에서 사유를 미리 표시.

## 구현 계약
제조 _on_potion → PotionCraftService.craft → VillageResources.apply_transaction(data.ingredients, {"potion:"+id:1}); 실제 _can_exchange/보관 한도와 길드 조건. 판매 _on_guild_shop → AlchemyGuild3D.shop_trade(entry,"sell") → apply_transaction. 성장 _on_guild_upgrade → upgrade. 모든 UI 선차감 금지, 성공 여부와 실제 재조회 우선. changed/capacity_changed 및 성장 후 전체 갱신. 포션 저장 키 potion: 접두 유지. 실제 저장 한도와 개인 max_stack 구분. 서비스 실패 시 재료/골드/재고 불변 검증.

## 시안 및 QA
예시 Lv1, 골드160, 약초36, 석재80, 달빛버섯2, 비전 가루4, 유령 정수1, 치유3. 실제 저장 데이터 아님. HTML은 플라스크/점원 진입, 탭/필터/선택, 1병 제조·판매, 성장, 반올림된 효과, 파괴/보관 한도/재고 부족/초기화 검수. 파괴 플래그는 QA용이며 실제 파괴/수리 조작 아님. SVG 정적 3종(제조/판매/성장). TESTS.md 순수 로직 14개, 브라우저 DOM/렌더링 및 Godot 미실행. 원정 실제 적용, 시간 복구, 파괴/길드 없음, 재료/저장 한도, 연속 클릭/실패/성장 트랜잭션, 1280×720/1920×1080 추가 검수. 개발 브랜치 수정 없음.
