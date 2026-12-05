package main

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"unicode"
	"unicode/utf8"
)

const maxSkillFileBytes = 1_000_000

type discoveredSkill struct {
	Name    string
	Path    string
	BaseDir string
	Body    string
}

// extractUserPromptSlice isolates the user's actual turn message from T3 Code's
// ACP wrappers (<t3_code_instructions>...</t3_code_instructions> + <user_request>
// and mid-thread provider-handoff prefixes ending in "\n\nUser message:\n") so
// skill mentions inside system instructions or earlier conversation summaries are
// never falsely expanded.
func extractUserPromptSlice(text string) string {
	trimmed := strings.TrimSpace(text)
	if strings.HasPrefix(trimmed, "<runtime_info>") {
		return ""
	}
	userPart := text
	if strings.Contains(text, "<t3_code_instructions>") {
		const openTag = "<user_request>"
		const closeTag = "</user_request>"
		if start := strings.Index(text, openTag); start != -1 {
			afterOpen := text[start+len(openTag):]
			if end := strings.LastIndex(afterOpen, closeTag); end != -1 {
				userPart = afterOpen[:end]
			} else {
				userPart = afterOpen
			}
		}
	}
	const handoffMarker = "\n\nUser message:\n"
	if idx := strings.LastIndex(userPart, handoffMarker); idx != -1 {
		userPart = userPart[idx+len(handoffMarker):]
	}
	return userPart
}

// extractSkillMentions returns unique `$name` skill mentions in order of
// appearance, matching T3 Code's inline skill token rules while skipping fenced
// code blocks and inline code spans.
func extractSkillMentions(text string) []string {
	var mentions []string
	seen := make(map[string]struct{})

	lines := strings.Split(text, "\n")
	inFence := false
	for _, line := range lines {
		if strings.HasPrefix(strings.TrimSpace(line), "```") {
			inFence = !inFence
			continue
		}
		if inFence {
			continue
		}
		scanLineForSkillMentions(line, seen, &mentions)
	}
	return mentions
}

func scanLineForSkillMentions(line string, seen map[string]struct{}, out *[]string) {
	inInlineCode := false
	n := len(line)
	for i := 0; i < n; i++ {
		if line[i] == '`' {
			inInlineCode = !inInlineCode
			continue
		}
		if inInlineCode || line[i] != '$' {
			continue
		}
		if i > 0 {
			prev, _ := utf8.DecodeLastRuneInString(line[:i])
			if !unicode.IsSpace(prev) {
				continue
			}
		}
		j := i + 1
		if j >= n || !isSkillFirstByte(line[j]) {
			continue
		}
		hasLetter := false
		for j < n && isSkillBodyByte(line[j]) {
			if isASCIIAlpha(line[j]) {
				hasLetter = true
			}
			j++
		}
		if !hasLetter {
			i = j - 1
			continue
		}
		if j < n {
			next, _ := utf8.DecodeRuneInString(line[j:])
			if !unicode.IsSpace(next) {
				i = j - 1
				continue
			}
		}
		name := line[i+1 : j]
		if _, dup := seen[name]; !dup {
			seen[name] = struct{}{}
			*out = append(*out, name)
		}
		i = j - 1
	}
}

func isASCIIAlpha(b byte) bool {
	return (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z')
}

func isSkillFirstByte(b byte) bool {
	return isASCIIAlpha(b) || (b >= '0' && b <= '9')
}

func isSkillBodyByte(b byte) bool {
	return isSkillFirstByte(b) || b == ':' || b == '_' || b == '-'
}

func skillRoots(cwd, geminiHome, userHome string) []string {
	var raw []string
	if cwd != "" {
		raw = append(raw,
			filepath.Join(cwd, ".agents", "skills"),
			filepath.Join(cwd, ".agent", "skills"),
			filepath.Join(cwd, ".gemini", "skills"),
		)
	}
	if geminiHome != "" {
		raw = append(raw,
			filepath.Join(geminiHome, "config", "skills"),
			filepath.Join(geminiHome, "antigravity-cli", "skills"),
		)
	}
	if userHome != "" {
		raw = append(raw,
			filepath.Join(userHome, ".gemini", "config", "skills"),
			filepath.Join(userHome, ".gemini", "antigravity-cli", "skills"),
		)
	}
	for _, base := range []string{geminiHome, filepath.Join(userHome, ".gemini")} {
		if base == "" {
			continue
		}
		pluginsDir := filepath.Join(base, "config", "plugins")
		entries, err := os.ReadDir(pluginsDir)
		if err != nil {
			continue
		}
		sort.Slice(entries, func(i, j int) bool { return entries[i].Name() < entries[j].Name() })
		for _, entry := range entries {
			raw = append(raw, filepath.Join(pluginsDir, entry.Name(), "skills"))
		}
	}

	var roots []string
	seen := make(map[string]struct{}, len(raw))
	for _, r := range raw {
		clean := filepath.Clean(r)
		resolved, err := filepath.EvalSymlinks(clean)
		key := clean
		if err == nil {
			key = resolved
		}
		if _, dup := seen[key]; dup {
			continue
		}
		seen[key] = struct{}{}
		roots = append(roots, key)
	}
	return roots
}

func parseSkillDocument(contents, fallbackName string) (name, body string, ok bool) {
	normalized := strings.ReplaceAll(contents, "\r\n", "\n")
	lines := strings.Split(normalized, "\n")
	if len(lines) < 3 || strings.TrimSpace(lines[0]) != "---" {
		return "", "", false
	}
	endLine := -1
	for i := 1; i < len(lines); i++ {
		if strings.TrimSpace(lines[i]) == "---" {
			endLine = i
			break
		}
	}
	if endLine == -1 {
		return "", "", false
	}

	parsedName := ""
	for _, line := range lines[1:endLine] {
		trimmed := strings.TrimSpace(line)
		if after, found := strings.CutPrefix(trimmed, "name:"); found {
			val := strings.TrimSpace(after)
			val = strings.Trim(val, `"'`)
			parsedName = strings.TrimSpace(val)
			break
		}
	}
	if parsedName == "" {
		parsedName = fallbackName
	}
	if parsedName == "" {
		return "", "", false
	}
	body = strings.TrimSpace(strings.Join(lines[endLine+1:], "\n"))
	return parsedName, body, true
}

func readSkillFromDir(dir string) (discoveredSkill, bool) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return discoveredSkill{}, false
	}
	var skillFile string
	for _, entry := range entries {
		if strings.EqualFold(entry.Name(), "skill.md") && strings.HasSuffix(entry.Name(), ".md") {
			skillFile = entry.Name()
			break
		}
	}
	if skillFile == "" {
		return discoveredSkill{}, false
	}
	skillPath := filepath.Join(dir, skillFile)
	info, err := os.Stat(skillPath)
	if err != nil || info.IsDir() || info.Size() > maxSkillFileBytes {
		return discoveredSkill{}, false
	}
	data, err := os.ReadFile(skillPath)
	if err != nil {
		return discoveredSkill{}, false
	}
	name, body, ok := parseSkillDocument(string(data), filepath.Base(dir))
	if !ok || body == "" {
		return discoveredSkill{}, false
	}
	return discoveredSkill{
		Name:    name,
		Path:    skillPath,
		BaseDir: dir,
		Body:    body,
	}, true
}

func resolveSkills(names []string, cwd, geminiHome, userHome string) []discoveredSkill {
	if len(names) == 0 {
		return nil
	}
	wanted := make(map[string]struct{}, len(names))
	for _, n := range names {
		wanted[n] = struct{}{}
	}
	found := make(map[string]discoveredSkill, len(names))

	for _, root := range skillRoots(cwd, geminiHome, userHome) {
		if len(found) == len(wanted) {
			break
		}
		// Fast path: direct <root>/<name>/SKILL.md lookup.
		for name := range wanted {
			if _, ok := found[name]; ok {
				continue
			}
			if skill, ok := readSkillFromDir(filepath.Join(root, name)); ok && skill.Name == name {
				found[name] = skill
			}
		}
		if len(found) == len(wanted) {
			break
		}
		// Slow path: scan child directories in case frontmatter name differs from dir name.
		entries, err := os.ReadDir(root)
		if err != nil {
			continue
		}
		sort.Slice(entries, func(i, j int) bool { return entries[i].Name() < entries[j].Name() })
		for _, entry := range entries {
			if len(found) == len(wanted) {
				break
			}
			childDir := filepath.Join(root, entry.Name())
			info, err := os.Stat(childDir)
			if err != nil || !info.IsDir() {
				continue
			}
			if skill, ok := readSkillFromDir(childDir); ok {
				if _, need := wanted[skill.Name]; need {
					if _, already := found[skill.Name]; !already {
						found[skill.Name] = skill
					}
				}
			}
		}
	}

	resolved := make([]discoveredSkill, 0, len(found))
	for _, name := range names {
		if skill, ok := found[name]; ok {
			resolved = append(resolved, skill)
		}
	}
	return resolved
}

func formatInvokedSkillsBlock(skills []discoveredSkill) string {
	var sb strings.Builder
	sb.WriteString("The user explicitly invoked these Antigravity skills via `$name`. Follow their instructions:\n")
	for _, skill := range skills {
		fmt.Fprintf(&sb, "\n<skill name=%q path=%q base_dir=%q>\n%s\n</skill>\n",
			skill.Name, skill.Path, skill.BaseDir, skill.Body)
	}
	return strings.TrimRight(sb.String(), "\n")
}

func appendInvokedSkillsToText(text string, skills []discoveredSkill) string {
	if len(skills) == 0 {
		return text
	}
	addition := formatInvokedSkillsBlock(skills)
	const closeTag = "</user_request>"
	if strings.Contains(text, "<t3_code_instructions>") {
		if idx := strings.LastIndex(text, closeTag); idx != -1 {
			prefix := strings.TrimRight(text[:idx], "\n")
			suffix := text[idx:]
			return prefix + "\n\n" + addition + "\n" + suffix
		}
	}
	return strings.TrimRight(text, "\n") + "\n\n" + addition
}

func expandPromptSkills(promptBlocks []any, cwd, geminiHome, userHome string) bool {
	if len(promptBlocks) == 0 {
		return false
	}

	var allNames []string
	seenNames := make(map[string]struct{})
	targetIdx := -1

	for i, raw := range promptBlocks {
		block, ok := raw.(map[string]any)
		if !ok || block["type"] != "text" {
			continue
		}
		text, ok := block["text"].(string)
		if !ok || text == "" {
			continue
		}
		userSlice := extractUserPromptSlice(text)
		if userSlice == "" {
			continue
		}
		names := extractSkillMentions(userSlice)
		if len(names) > 0 {
			if targetIdx == -1 {
				targetIdx = i
			}
			for _, name := range names {
				if _, dup := seenNames[name]; !dup {
					seenNames[name] = struct{}{}
					allNames = append(allNames, name)
				}
			}
		}
	}

	if targetIdx == -1 || len(allNames) == 0 {
		return false
	}
	skills := resolveSkills(allNames, cwd, geminiHome, userHome)
	if len(skills) == 0 {
		return false
	}

	targetBlock := promptBlocks[targetIdx].(map[string]any)
	targetBlock["text"] = appendInvokedSkillsToText(targetBlock["text"].(string), skills)
	return true
}
