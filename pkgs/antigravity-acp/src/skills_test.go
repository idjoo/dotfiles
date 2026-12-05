package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeSkillFile(t *testing.T, root, dirName, content string) string {
	t.Helper()
	dir := filepath.Join(root, dirName)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	p := filepath.Join(dir, "SKILL.md")
	if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestShouldExecDirectlyAndExtractGeminiDir(t *testing.T) {
	cases := []struct {
		argv0 string
		args  []string
		want  bool
	}{
		{"/home/idjo/.local/lib/antigravity-acp/agy", []string{"acp", "--gemini-dir", "/tmp/g", "--app-data-dir", "antigravity-acp"}, false},
		{"/home/idjo/.local/lib/antigravity-acp/agy", []string{"acp", "--gemini-dir", "/tmp/g", "--login"}, true},
		{"/home/idjo/.local/lib/antigravity-acp/agy", []string{"--version"}, true},
		{"/home/idjo/.local/lib/antigravity-acp/agy", nil, true},
		{"/nix/store/x/localharness_external", []string{"acp"}, true},
		{"/nix/store/x/agy_acp_server.par", []string{"--uid", "1000"}, false},
	}
	for _, tc := range cases {
		if got := shouldExecDirectly(tc.argv0, tc.args); got != tc.want {
			t.Fatalf("shouldExecDirectly(%q, %v) = %v, want %v", tc.argv0, tc.args, got, tc.want)
		}
	}

	if got := extractGeminiDirArg([]string{"acp", "--gemini-dir", "/a/b", "--app-data-dir", "x"}); got != "/a/b" {
		t.Fatalf("extractGeminiDirArg space form = %q", got)
	}
	if got := extractGeminiDirArg([]string{"acp", "--gemini-dir=/c/d"}); got != "/c/d" {
		t.Fatalf("extractGeminiDirArg equals form = %q", got)
	}
}

func TestExtractSkillMentions(t *testing.T) {
	input := strings.Join([]string{
		"Please run $implement and then $code-review and $implement again.",
		"Skip $100, $1_000, foo$implement, $implement.md, `$ignored-inline`.",
		"```sh",
		"$ignored-in-fence",
		"```",
		"Also $plugin:implement_2",
	}, "\n")

	got := extractSkillMentions(input)
	want := []string{"implement", "code-review", "plugin:implement_2"}
	if len(got) != len(want) {
		t.Fatalf("got %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("at %d: got %q, want %q", i, got[i], want[i])
		}
	}
}

func TestExtractUserPromptSlice(t *testing.T) {
	wrapped := "<t3_code_instructions>\nDo not expand $fake-system-skill\n</t3_code_instructions>\n\n" +
		"<user_request>\nPrevious Claude turn mentioned $old-skill.\n\nUser message:\n$implement MAMAS-42\n</user_request>"

	slice := extractUserPromptSlice(wrapped)
	got := extractSkillMentions(slice)
	if len(got) != 1 || got[0] != "implement" {
		t.Fatalf("expected only [implement] from user message slice, got %v (slice=%q)", got, slice)
	}

	if got := extractUserPromptSlice("<runtime_info>running as $implement</runtime_info>"); got != "" {
		t.Fatalf("expected empty slice for runtime_info, got %q", got)
	}
}

func TestResolveSkillsPrecedenceAndSymlinks(t *testing.T) {
	tmp := t.TempDir()
	userHome := filepath.Join(tmp, "home")
	geminiHome := filepath.Join(tmp, "t3-profile")
	cwd := filepath.Join(tmp, "worktree")

	userSkillsDir := filepath.Join(userHome, ".gemini", "config", "skills")
	writeSkillFile(t, userSkillsDir, "implement", "---\nname: implement\ndescription: global\ndisable-model-invocation: true\n---\nGlobal implement instructions.\n")
	writeSkillFile(t, userSkillsDir, "custom-dir", "---\nname: aliased-skill\ndescription: diff name\n---\nAliased body.\n")

	// Symlink profile config/skills -> userHome/.gemini/config/skills just like T3 Code does.
	if err := os.MkdirAll(filepath.Join(geminiHome, "config"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(userSkillsDir, filepath.Join(geminiHome, "config", "skills")); err != nil {
		t.Fatal(err)
	}

	// Project-level override in <cwd>/.agents/skills/implement.
	projSkillsDir := filepath.Join(cwd, ".agents", "skills")
	writeSkillFile(t, projSkillsDir, "implement", "---\nname: implement\ndescription: project\n---\nProject implement instructions.\n")

	resolved := resolveSkills([]string{"implement", "aliased-skill", "missing"}, cwd, geminiHome, userHome)
	if len(resolved) != 2 {
		t.Fatalf("expected 2 skills, got %d: %+v", len(resolved), resolved)
	}
	if resolved[0].Name != "implement" || resolved[0].Body != "Project implement instructions." {
		t.Fatalf("expected project override for implement, got %+v", resolved[0])
	}
	if resolved[1].Name != "aliased-skill" || resolved[1].Body != "Aliased body." {
		t.Fatalf("expected aliased-skill resolved via scan, got %+v", resolved[1])
	}
}

func TestNativeBridgeExpandsPromptSkillsAndPreservesProtocol(t *testing.T) {
	tmp := t.TempDir()
	userHome := filepath.Join(tmp, "home")
	geminiHome := filepath.Join(tmp, "t3-profile")
	cwd := filepath.Join(tmp, "repo")

	writeSkillFile(t, filepath.Join(userHome, ".gemini", "config", "skills"), "implement",
		"---\nname: implement\ndescription: \"Implement work\"\ndisable-model-invocation: true\n---\n\nFollow the spec and commit.\n")

	var stdout, childStdin bytes.Buffer
	b := newNativeBridge(userHome, geminiHome, "", &stdout)

	// 1. initialize response passes through verbatim (keeps "Antigravity ACP Server").
	initResp := `{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":1,"agentInfo":{"name":"Antigravity ACP Server","version":"1.5.20"}}}`
	if err := b.handleAgentLine([]byte(initResp)); err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(stdout.String()) != initResp {
		t.Fatalf("initialize response mutated in native mode:\ngot:  %s\nwant: %s", stdout.String(), initResp)
	}
	stdout.Reset()

	// 2. authenticate forwards straight to child in native mode (no short-circuit).
	authReq := `{"jsonrpc":"2.0","id":2,"method":"authenticate","params":{"methodId":"oauth-business"}}`
	if err := b.handleClientLine([]byte(authReq), &childStdin); err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(childStdin.String()) != authReq || stdout.Len() != 0 {
		t.Fatalf("expected authenticate forwarded in native mode, stdin=%q stdout=%q", childStdin.String(), stdout.String())
	}
	childStdin.Reset()

	// 3. session/new records cwd and binds it to sessionId from agent response.
	newReq, _ := json.Marshal(map[string]any{
		"jsonrpc": "2.0",
		"id":      3,
		"method":  "session/new",
		"params":  map[string]any{"cwd": cwd},
	})
	if err := b.handleClientLine(newReq, &childStdin); err != nil {
		t.Fatal(err)
	}
	childStdin.Reset()
	if err := b.handleAgentLine([]byte(`{"jsonrpc":"2.0","id":3,"result":{"sessionId":"sess-1"}}`)); err != nil {
		t.Fatal(err)
	}
	stdout.Reset()

	// 4. session/prompt with T3 Code wrapper + handoff + $implement injects skill inside </user_request>.
	wrappedText := "<t3_code_instructions>\nMode: default\n</t3_code_instructions>\n\n" +
		"<user_request>\nSummary from Claude.\n\nUser message:\n$implement\n</user_request>"
	promptReq, _ := encodeJSONLine(map[string]any{
		"jsonrpc": "2.0",
		"id":      4,
		"method":  "session/prompt",
		"params": map[string]any{
			"sessionId": "sess-1",
			"prompt": []any{
				map[string]any{"type": "text", "text": wrappedText},
				map[string]any{"type": "text", "text": "<runtime_info>info</runtime_info>"},
			},
		},
	})
	if err := b.handleClientLine(promptReq, &childStdin); err != nil {
		t.Fatal(err)
	}
	var forwarded map[string]any
	if err := json.Unmarshal(bytes.TrimSpace(childStdin.Bytes()), &forwarded); err != nil {
		t.Fatalf("failed to decode forwarded prompt: %v", err)
	}
	blocks := forwarded["params"].(map[string]any)["prompt"].([]any)
	gotText := blocks[0].(map[string]any)["text"].(string)
	if !strings.Contains(gotText, `<skill name="implement"`) || !strings.Contains(gotText, "Follow the spec and commit.") {
		t.Fatalf("expected skill instructions injected, got:\n%s", gotText)
	}
	if !strings.HasSuffix(gotText, "\n</user_request>") {
		t.Fatalf("expected skill injected before </user_request>, got:\n%s", gotText)
	}
	childStdin.Reset()

	// 5. Native leading slash command /implement passes through unmodified.
	slashReq := `{"jsonrpc":"2.0","id":5,"method":"session/prompt","params":{"sessionId":"sess-1","prompt":[{"type":"text","text":"/implement"}]}}`
	if err := b.handleClientLine([]byte(slashReq), &childStdin); err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(childStdin.String()) != slashReq {
		t.Fatalf("expected /implement passed untouched, got: %s", childStdin.String())
	}
	childStdin.Reset()

	// 6. Unknown $HOME passes through unmodified.
	envReq := `{"jsonrpc":"2.0","id":6,"method":"session/prompt","params":{"sessionId":"sess-1","prompt":[{"type":"text","text":"echo $HOME"}]}}`
	if err := b.handleClientLine([]byte(envReq), &childStdin); err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(childStdin.String()) != envReq {
		t.Fatalf("expected unknown $HOME passed untouched, got: %s", childStdin.String())
	}
}
