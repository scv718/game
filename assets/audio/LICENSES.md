# 황혼의 성채 음원 장부

2026-12-20 KST 기준으로 이 폴더에 들어 있는 게임 음원은 104개 ID, 164개 파일이다. 동일한 이름을 재사용한 파일도 전부 새로 만들었다.

## 출처와 이용 기록

| 대상 | 개수 | 제작자와 방식 | 원본 | 제작일 |
|---|---:|---|---|---|
| `music/bgm_*.ogg` | 7 | 프로젝트용 신규 작곡 및 합성 · Codex | [악보와 편곡](../../tools/audio/score.py) | 2026-12-20 |
| `music/jingle_*.wav` | 3 | 프로젝트용 신규 작곡 및 합성 · Codex | [사건별 짧은 곡](../../tools/audio/foley.py) | 2026-12-20 |
| `ambient/*.ogg` | 7 | 프로젝트용 환경음 합성 · Codex | [환경음 구성](../../tools/audio/landscape.py) | 2026-12-20 |
| `sfx/*.wav` | 132 | 프로젝트용 효과음 합성 · Codex | [장면](../../tools/audio/foley.py)과 [재질별 소리](../../tools/audio/materials.py) | 2026-12-20 |
| `ui/*.wav` | 15 | 프로젝트용 조작음 합성 · Codex | [조작음 구성](../../tools/audio/foley.py) | 2026-12-20 |

모든 원음은 [오프라인 제작 코드](../../tools/audio/README.md)에서 생성한다. 직접 작성한 음표와 리듬, 공명 모델, 필터를 거친 잡음, 합성 잔향을 사용했다. 외부 녹음, 악기 샘플 팩, 다른 게임의 음원, 유료 생성 서비스의 출력물을 포함하지 않는다. 따라서 이 장부에 별도로 기재할 외부 원음의 다운로드 주소나 라이선스는 없다. 도구 자체의 라이선스는 각 도구의 배포 조건을 따른다.

이전 107개 음원은 게임 자산에서 제외했다. 과거 무료 요금제 음원의 이용 조건은 이전 버전에 해당한다. 과거 커밋·백업에서 같은 이름의 음원을 복구할 때에는 해당 버전의 장부도 확인한다.

## 설계 참고 자료

- [Manor Lords 제작진의 음악 제작기](https://pressurecookerstudios.co.za/manor-lords-original-soundtrack/)에서 시대에 어울리는 악기 구성에 주목했다. 낮에는 류트와 피리가 소박한 주제를 주고받고, 밤에는 저음 현과 북이 같은 음형을 이어 간다.
- [Kingdom Come: Deliverance 작곡가 인터뷰](https://gamemusic.net/jan-valta-and-adam-sporka-we-decided-to-sit-down-and-implement-our-own-technology-for-adaptive-music/)의 상황별 음악 전환을 참고했다. 이 게임에서는 아침에도 살아남은 적이 있으면 전투곡을 유지한다.
- [Anno 1800 오디오 제작기](https://www.anno-union.com/one-sound-devblog/)에서 도시를 살아 있게 만드는 환경음의 역할을 살폈다. 카메라가 숲·강가·오염 지대로 이동하면 해당 장소의 소리가 커진다.

## 파일별 목록

아래의 변형은 같은 사건에 번갈아 쓰인다. 파일의 디렉터리와 재생 버스는 별도로 관리한다. 예를 들어 주점은 게임을 잠시 멈추므로 `hire_merc`는 UI 버스로 보낸다.

| 이름 | 파일 | 재생 버스 |
|---|---|---|
| 황혼의 성채 | `music/bgm_title_01.ogg` | Music |
| 나무통 장인과 종달새 | `music/bgm_day_01.ogg` | Music |
| 동쪽 여울로 가는 길 | `music/bgm_day_road_01.ogg` | Music |
| 성벽 위의 등불 | `music/bgm_night_calm_01.ogg` | Music |
| 서쪽에서 오는 발소리 | `music/bgm_night_wave_01.ogg` | Music |
| 죽은 자들의 빚 | `music/bgm_boss_01.ogg` | Music |
| 물에 잠긴 서고 | `music/bgm_dungeon_01.ogg` | Music |
| 새벽의 첫 불빛 | `music/jingle_dawn_01.wav` | Music |
| 다시 열린 성문 | `music/jingle_victory_01.wav` | Music |
| 꺼진 봉화 | `music/jingle_defeat_01.wav` | Music |
| 낮의 마을 | `ambient/amb_day_village_01.ogg` | Ambient |
| 숲 안쪽 | `ambient/amb_forest_01.ogg` | Ambient |
| 여울 | `ambient/amb_river_01.ogg` | Ambient |
| 성벽의 밤 | `ambient/amb_night_01.ogg` | Ambient |
| 오염 지대 | `ambient/amb_corruption_01.ogg` | Ambient |
| 서쪽 균열 | `ambient/amb_portal_01.ogg` | Ambient |
| 지하 회랑 | `ambient/amb_dungeon_01.ogg` | Ambient |
| 해질녘의 종 | `sfx/event_night_bell_01.wav` | SFX |
| 균열 개방 | `sfx/event_portal_surge_01.wav` | Ambient |
| 습격 나팔 | `sfx/event_wave_horn_01.wav` | SFX |
| 아침 종 | `sfx/event_dawn_bell_01.wav` | SFX |
| 위협 상승 | `sfx/event_threat_up_01.wav` | SFX |
| 정찰대 귀환 | `sfx/event_scout_return_01.wav` | SFX |
| 원정 출발 | `sfx/expedition_depart_01.wav` | SFX |
| 원정 귀환 | `sfx/expedition_return_01.wav` | SFX |
| 식량 부족 | `sfx/food_shortage_01.wav` | SFX |
| 망령의 귀환 | `sfx/ghost_return_01.wav` | SFX |
| 검 휘두르기 | `sfx/merc_sword_swing_01.wav`<br>`sfx/merc_sword_swing_02.wav`<br>`sfx/merc_sword_swing_03.wav` | SFX |
| 활시위 놓기 | `sfx/merc_bow_shot_01.wav`<br>`sfx/merc_bow_shot_02.wav`<br>`sfx/merc_bow_shot_03.wav` | SFX |
| 창 찌르기 | `sfx/merc_spear_thrust_01.wav`<br>`sfx/merc_spear_thrust_02.wav` | SFX |
| 망치 휘두르기 | `sfx/merc_hammer_swing_01.wav`<br>`sfx/merc_hammer_swing_02.wav` | SFX |
| 단검 베기 | `sfx/merc_dagger_01.wav`<br>`sfx/merc_dagger_02.wav`<br>`sfx/merc_dagger_03.wav` | SFX |
| 마법 시전 | `sfx/merc_magic_cast_01.wav`<br>`sfx/merc_magic_cast_02.wav` | SFX |
| 갑옷 타격 | `sfx/hit_armor_01.wav`<br>`sfx/hit_armor_02.wav`<br>`sfx/hit_armor_03.wav` | SFX |
| 살갗 타격 | `sfx/hit_flesh_01.wav`<br>`sfx/hit_flesh_02.wav`<br>`sfx/hit_flesh_03.wav` | SFX |
| 용병 피격 | `sfx/merc_hurt_01.wav`<br>`sfx/merc_hurt_02.wav`<br>`sfx/merc_hurt_03.wav` | SFX |
| 물약 마시기 | `sfx/potion_drink_01.wav`<br>`sfx/potion_drink_02.wav` | SFX |
| 병사 전사 | `sfx/soldier_death_01.wav`<br>`sfx/soldier_death_02.wav` | SFX |
| 용병의 죽음을 알리는 종 | `sfx/merc_death_01.wav`<br>`sfx/merc_death_02.wav` | SFX |
| 발리스타 발사 | `sfx/ballista_shot_01.wav`<br>`sfx/ballista_shot_02.wav` | SFX |
| 화승총 발사 | `sfx/musket_shot_01.wav`<br>`sfx/musket_shot_02.wav`<br>`sfx/musket_shot_03.wav` | SFX |
| 화염구 | `sfx/skill_fireball_01.wav`<br>`sfx/skill_fireball_02.wav` | SFX |
| 화염 장벽 | `sfx/skill_fire_wall_01.wav` | SFX |
| 낙뢰 | `sfx/skill_lightning_01.wav`<br>`sfx/skill_lightning_02.wav` | SFX |
| 번개 폭풍 | `sfx/skill_storm_01.wav` | SFX |
| 얼음 파열 | `sfx/skill_ice_01.wav`<br>`sfx/skill_ice_02.wav` | SFX |
| 서리 지대 | `sfx/skill_frost_field_01.wav` | SFX |
| 물줄기 | `sfx/skill_water_01.wav`<br>`sfx/skill_water_02.wav` | SFX |
| 해일과 소용돌이 | `sfx/skill_tide_01.wav` | SFX |
| 대지 균열 | `sfx/skill_earth_01.wav`<br>`sfx/skill_earth_02.wav` | SFX |
| 돌풍 | `sfx/skill_wind_01.wav`<br>`sfx/skill_wind_02.wav` | SFX |
| 공허 | `sfx/skill_void_01.wav` | SFX |
| 공허 붕괴 | `sfx/skill_void_collapse_01.wav` | SFX |
| 비전 표식 | `sfx/skill_arcane_mark_01.wav` | SFX |
| 그림자 분신 | `sfx/skill_shadow_decoy_01.wav` | SFX |
| 화살 일제 사격 | `sfx/skill_arrow_volley_01.wav`<br>`sfx/skill_arrow_volley_02.wav` | SFX |
| 검기 | `sfx/skill_blade_wave_01.wav`<br>`sfx/skill_blade_wave_02.wav`<br>`sfx/skill_blade_wave_03.wav` | SFX |
| 결정타 | `sfx/skill_execute_01.wav`<br>`sfx/skill_execute_02.wav` | SFX |
| 기사 강타 | `sfx/skill_knight_smash_01.wav` | SFX |
| 불굴 | `sfx/skill_knight_undying_01.wav` | SFX |
| 도끼 기술 | `sfx/skill_axe_01.wav`<br>`sfx/skill_axe_02.wav` | SFX |
| 방패 밀치기 | `sfx/skill_shield_01.wav`<br>`sfx/skill_shield_02.wav` | SFX |
| 단검 기술 | `sfx/skill_dagger_01.wav`<br>`sfx/skill_dagger_02.wav` | SFX |
| 보스 포효 | `sfx/troll_roar_01.wav` | SFX |
| 장례 종지기의 종 | `sfx/enemy_dread_bell_01.wav` | SFX |
| 떠도는 망령 | `sfx/enemy_wraith_wail_01.wav` | SFX |
| 주시자의 눈길 | `sfx/enemy_gaze_01.wav` | SFX |
| 고블린의 외침 | `sfx/goblin_shout_01.wav`<br>`sfx/goblin_shout_02.wav` | SFX |
| 해골 마찰음 | `sfx/skeleton_rattle_01.wav`<br>`sfx/skeleton_rattle_02.wav` | SFX |
| 구울의 신음 | `sfx/ghoul_moan_01.wav` | SFX |
| 늑대의 울음 | `sfx/wolf_howl_01.wav` | SFX |
| 슬라임 | `sfx/slime_squish_01.wav`<br>`sfx/slime_squish_02.wav` | SFX |
| 거미의 위협음 | `sfx/spider_hiss_01.wav` | SFX |
| 적의 화살 | `sfx/enemy_arrow_01.wav`<br>`sfx/enemy_arrow_02.wav` | SFX |
| 일반 적 처치 | `sfx/enemy_death_small_01.wav`<br>`sfx/enemy_death_small_02.wav`<br>`sfx/enemy_death_small_03.wav` | SFX |
| 정예와 보스 처치 | `sfx/enemy_death_big_01.wav`<br>`sfx/enemy_death_big_02.wav` | SFX |
| 건설 완료 | `sfx/build_place_01.wav`<br>`sfx/build_place_02.wav` | SFX |
| 나무 찍기 | `sfx/work_chop_01.wav`<br>`sfx/work_chop_02.wav`<br>`sfx/work_chop_03.wav` | SFX |
| 나무 쓰러짐 | `sfx/work_tree_fall_01.wav` | SFX |
| 밭일 | `sfx/work_farm_01.wav`<br>`sfx/work_farm_02.wav` | SFX |
| 곡괭이질 | `sfx/work_mine_01.wav`<br>`sfx/work_mine_02.wav`<br>`sfx/work_mine_03.wav` | SFX |
| 자원 내려놓기 | `sfx/resource_drop_01.wav`<br>`sfx/resource_drop_02.wav` | SFX |
| 성문 열기 | `sfx/gate_open_01.wav` | SFX |
| 성문 닫기 | `sfx/gate_close_01.wav` | SFX |
| 목책 피격 | `sfx/hit_palisade_01.wav`<br>`sfx/hit_palisade_02.wav`<br>`sfx/hit_palisade_03.wav` | SFX |
| 성문 피격 | `sfx/hit_gate_01.wav`<br>`sfx/hit_gate_02.wav`<br>`sfx/hit_gate_03.wav` | SFX |
| 돌 성벽 피격 | `sfx/hit_wall_01.wav`<br>`sfx/hit_wall_02.wav`<br>`sfx/hit_wall_03.wav` | SFX |
| 성문 돌파 | `sfx/gate_breach_01.wav` | SFX |
| 건물 피격 | `sfx/building_hit_01.wav`<br>`sfx/building_hit_02.wav`<br>`sfx/building_hit_03.wav` | SFX |
| 건물 붕괴 | `sfx/building_collapse_01.wav` | SFX |
| 횃불 꺼짐 | `sfx/torch_snuff_01.wav` | SFX |
| 버튼 누르기 | `ui/ui_click_01.wav`<br>`ui/ui_click_02.wav` | UI |
| 버튼 위로 이동 | `ui/ui_hover_01.wav` | UI |
| 창 열기 | `ui/ui_open_01.wav` | UI |
| 창 닫기 | `ui/ui_close_01.wav` | UI |
| 확인 | `ui/ui_confirm_01.wav` | UI |
| 실행 불가 | `ui/ui_error_01.wav` | UI |
| 금화 | `ui/ui_coin_01.wav`<br>`ui/ui_coin_02.wav` | UI |
| 부대 명령 | `ui/ui_command_01.wav` | UI |
| 부대 선택 | `ui/ui_select_unit_01.wav`<br>`ui/ui_select_unit_02.wav` | UI |
| 시간 배율 | `ui/ui_time_speed_01.wav` | UI |
| 저장 | `ui/ui_save_01.wav` | UI |
| 일꾼 고용 | `ui/hire_worker_01.wav` | UI |
| 용병 고용 | `sfx/hire_merc_01.wav`<br>`sfx/hire_merc_02.wav` | UI |
