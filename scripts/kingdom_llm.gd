extends Node
class_name KingdomLLM

## 왕국 서신용 로컬 LLM 연결 (2026-11-25, 사용자 "서신 기능 게임에 붙이고, 그건 영주 저택 기능으로").
## - 모델: Gemma 4 E4B Q4_0 (Apache 2.0), llama.cpp llama-server. 2026-11-25 비교에서 Qwen3.5-4B보다 한국어가 나았다.
## - 서버는 127.0.0.1에만 띄운다(외부 노출 없음). 이미 떠 있으면 그것을 쓰고, 없으면 실행 파일·모델이 있을 때만 직접 띄운다.
##   직접 띄운 서버는 게임이 끝날 때 끈다.
## - 위치: 환경 변수 KINGDOM_LLM_DIR(기본 D:/game-llm) 아래 bin/llama-server.exe, models/<MODEL>.
##   출시용 배포 경로·모델 동봉은 아직 정하지 않았다(개발 PC 실험 단계).
## - LLM은 문장만 쓴다. 무엇을 줄지는 KingdomLetters(엔진)가 정한다. LLM이 없거나 실패하면 서신은 문장 틀로 답한다.

const HOST := "127.0.0.1"
const PORT := 8089
const MODEL := "gemma-4-E4B-it-Q4_0.gguf"
## 게임과 CPU를 나눠 쓰도록 스레드를 줄인다(6코어 기준 4).
const THREADS := 4
const START_WAIT := 120.0
const REQUEST_TIMEOUT := 240.0

var _pid := -1
var _starting := false
var _ready_cache := -1  # -1 모름, 0 없음, 1 있음


static func llm_dir() -> String:
	var d := OS.get_environment("KINGDOM_LLM_DIR")
	return d if d != "" else "D:/game-llm"


static func server_exe() -> String:
	return llm_dir().path_join("bin/llama-server.exe")


static func model_path() -> String:
	return llm_dir().path_join("models").path_join(MODEL)


## 이 PC에서 서버를 띄울 수 있는가(파일이 있는가).
static func installed() -> bool:
	return FileAccess.file_exists(server_exe()) and FileAccess.file_exists(model_path())


func _ready() -> void:
	name = "KingdomLLM"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		stop()


func stop() -> void:
	if _pid > 0:
		OS.kill(_pid)
		_pid = -1
		_ready_cache = -1


func _url(path: String) -> String:
	return "http://%s:%d%s" % [HOST, PORT, path]


func _http(method: int, path: String, body := "", timeout := 5.0) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout
	add_child(req)
	var err := req.request(_url(path), ["Content-Type: application/json"], method, body)
	if err != OK:
		req.queue_free()
		return {"ok": false, "code": 0, "body": ""}
	var res: Array = await req.request_completed
	req.queue_free()
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	return {"ok": int(res[0]) == HTTPRequest.RESULT_SUCCESS and int(res[1]) == 200, "code": int(res[1]), "body": text}


func is_up() -> bool:
	var r: Dictionary = await _http(HTTPClient.METHOD_GET, "/health", "", 2.0)
	return r.ok and str(r.body).contains("ok")


## 서버를 쓸 수 있게 한다. 떠 있으면 true, 없으면 띄우고 기다린다. 못 쓰면 false.
func ensure() -> bool:
	if await is_up():
		_ready_cache = 1
		return true
	if not installed():
		_ready_cache = 0
		return false
	if _pid <= 0 and not _starting:
		_starting = true
		var args := ["-m", ProjectSettings.globalize_path(model_path()), "--host", HOST, "--port", str(PORT),
			"-t", str(THREADS), "-ngl", "0", "-c", "8192", "--jinja"]
		_pid = OS.create_process(server_exe(), args, false)
		_starting = false
		if _pid <= 0:
			_ready_cache = 0
			return false
	var waited := 0.0
	while waited < START_WAIT:
		await get_tree().create_timer(2.0, true, false, true).timeout
		waited += 2.0
		if await is_up():
			_ready_cache = 1
			return true
	_ready_cache = 0
	return false


## 대화 한 번. schema가 있으면 JSON 스키마로 출력을 묶는다. 실패하면 "".
func chat(system: String, user: String, schema: Dictionary = {}, max_tokens := 400, temperature := 0.7) -> String:
	var body := {
		"messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
		"max_tokens": max_tokens, "temperature": temperature, "top_p": 0.8,
		"chat_template_kwargs": {"enable_thinking": false},
	}
	if not schema.is_empty():
		body["response_format"] = {"type": "json_schema", "json_schema": {"name": "r", "schema": schema}}
	var r: Dictionary = await _http(HTTPClient.METHOD_POST, "/v1/chat/completions", JSON.stringify(body), REQUEST_TIMEOUT)
	if not r.ok:
		return ""
	var data = JSON.parse_string(str(r.body))
	if typeof(data) != TYPE_DICTIONARY:
		return ""
	var choices: Array = data.get("choices", [])
	if choices.is_empty():
		return ""
	return str(choices[0].get("message", {}).get("content", "")).strip_edges()
