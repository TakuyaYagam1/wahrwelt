package progress

import (
	"bytes"
	"strings"
	"testing"
	"time"
)

func TestDisplayRendersExactLogoAndLiveFrame(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build --print-out-paths")
	d.Stop(nil)

	text := out.String()
	for _, want := range []string{
		" _    _   ___   _   _ ______  _    _  _____  _      _____",
		"| |  | | / _ \\ | | | || ___ \\| |  | ||  ___|| |    |_   _|",
		"phase: starting",
		"command: $ nix build --print-out-paths",
		"elapsed:",
	} {
		if !strings.Contains(text, want) {
			t.Fatalf("display missing %q in:\n%s", want, text)
		}
	}
}

func TestDisplaySuccessLeavesFinalFrameVisible(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.FinishSuccessAndWait()

	text := out.String()
	if !strings.Contains(text, "\x1b[32mRebuild successful\x1b[0m") {
		t.Fatalf("success status is not green:\n%s", text)
	}
	if !strings.Contains(text, "elapsed:") {
		t.Fatalf("final statistics missing:\n%s", text)
	}
	success := strings.LastIndex(text, "\x1b[32mRebuild successful\x1b[0m")
	if clearIndex := strings.LastIndex(text, "\x1b[2J\x1b[H"); clearIndex > success {
		t.Fatalf("final success screen was cleared immediately:\n%s", text)
	}
}

func TestDisplayNomSuccessPreservesElapsedTime(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.StartWithElapsed("$ nix build", 28*time.Second)
	d.FinishSuccessAndWait()

	if !strings.Contains(out.String(), "elapsed: 28s") {
		t.Fatalf("nom final screen reset elapsed time:\n%s", out.String())
	}
}

func TestDisplayCleanupHidesBuildMetrics(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ sudo nix-store --optimise")
	d.Observe([]byte("deleted /nix/store/example\noptimised 12 paths\n3 paths deleted, 1.50 MiB freed\n"))
	d.FinishSuccessAndWait()

	text := out.String()
	if strings.Contains(text, "builds observed") || strings.Contains(text, "downloads:") {
		t.Fatalf("cleanup UI showed rebuild-only metrics:\n%s", text)
	}
	for _, want := range []string{"operation: cleanup", "logs:", "deleted /nix/store/example", "optimised 12 paths", "deleted: 3", "reclaimed: 1.50 MiB", "●"} {
		if !strings.Contains(text, want) {
			t.Fatalf("cleanup UI missing %q:\n%s", want, text)
		}
	}
	if !strings.Contains(text, "\x1b[32mCleanup successful\x1b[0m") {
		t.Fatalf("cleanup success label is wrong:\n%s", text)
	}
}
