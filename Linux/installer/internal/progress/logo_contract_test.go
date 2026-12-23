package progress

import (
	"os"
	"strings"
	"testing"
)

func TestLogoMatchesFishGreeting(t *testing.T) {
	data, err := os.ReadFile("../../../NixOS/home/programs/fish.nix")
	if err != nil {
		t.Fatal(err)
	}
	const prefix = "printf '%s\\n' '"
	const suffix = "'"
	lines := strings.Split(string(data), "\n")
	start := -1
	for i, line := range lines {
		if strings.Contains(line, "fish_greeting =") {
			start = i
			break
		}
	}
	if start < 0 {
		t.Fatal("fish_greeting function not found")
	}
	var fishLines []string
	for _, line := range lines[start:] {
		line = strings.TrimLeft(line, " \t")
		if !strings.HasPrefix(line, prefix) || !strings.HasSuffix(line, suffix) {
			if len(fishLines) > 0 {
				break
			}
			continue
		}
		fishLines = append(fishLines, strings.TrimSuffix(strings.TrimPrefix(line, prefix), suffix))
		if len(fishLines) == 6 {
			break
		}
	}
	if len(fishLines) != 6 {
		t.Fatalf("expected six Fish logo lines, got %d", len(fishLines))
	}
	want := strings.Join(fishLines, "\n")
	if logo != want {
		t.Fatalf("progress logo drifted from Fish greeting: want=%q got=%q", want, logo)
	}
}
