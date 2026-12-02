# 오디오 출처·라이선스 장부

파일마다 출처·작가·라이선스·URL·받은 날짜를 적는다. 정식 음원으로 바꾸면 해당 줄을 고친다.

| 파일 | 출처 | 작가 | 라이선스 | URL | 날짜 |
|---|---|---|---|---|---|
| `ui/*.wav`, `sfx/*.wav`, `ambient/*.wav` (P1-A 임시음 33개) | `tools/audio/synth_placeholder_sfx.py`로 직접 합성 | 프로젝트 자체 제작(Claude) | 프로젝트 소유, 외부 소재 없음 | — | 2026-11-16 |
| `sfx/merc_sword_swing_01`, `merc_bow_shot_01~02`, `merc_magic_cast_01~02`, `skill_fireball_01`, `hit_flesh_01`, `enemy_death_small_01`, `merc_death_01`, `work_chop_01`, `work_mine_01`, `event_wave_horn_01`, `event_night_bell_01`, `build_place_01`, `merc_hammer_swing_01`, `merc_spear_thrust_01`, `hit_palisade_01~03`, `hit_wall_01~03`, `hit_gate_01~03`, `ambient/amb_portal_01` | ElevenLabs Text to Sound Effects (eleven_text_to_sound_v2), mp3 → wav 변환 | AI 생성 | **무료 요금제 생성 — 상업 이용 불가. 출시 전 유료 요금제로 같은 프롬프트 재생성 필수.** 프롬프트: D:\game-audio-test\elevenlabs (gen_sfx.py, regen.py, gen_batch2.py, keep/KEEP.md) | https://elevenlabs.io/sound-effects | 2026-11-24 |
| `sfx/gate_breach_01`, `event_dawn_bell_01`, `building_collapse_01`, `troll_roar_01`, `hire_merc_01`, `ui/ui_open_01`, `ui_close_01`, `ui_confirm_01`, `ambient/amb_night_01` | ElevenLabs Text to Sound Effects (eleven_text_to_sound_v2), 후보 중 선택(hire_merc·amb_night v2, 나머지 v1), UI는 최고점 -3dB로 키움, 효과음은 -1dB 제한 | AI 생성 | **무료 요금제 생성 — 상업 이용 불가. 출시 전 유료 요금제로 재생성 필수.** 프롬프트: D:\game-audio-testlevenlabs\gen_batch3.py | https://elevenlabs.io/sound-effects | 2026-11-30 |
