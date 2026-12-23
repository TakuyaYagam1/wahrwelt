package run

import (
	"bytes"
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestCommandIncludesCapturedOutputOnFailure(t *testing.T) {
	var stdout bytes.Buffer
	var stderr bytes.Buffer

	err := Runner{Stdout: &stdout, Stderr: &stderr}.Command(
		context.Background(),
		"sh",
		"-c",
		"printf 'out\\n'; printf 'err\\n' >&2; exit 42",
	)
	if err == nil {
		t.Fatal("expected command failure")
	}

	text := err.Error()
	for _, want := range []string{
		"sh failed: exit status 42",
		"stdout:\nout",
		"stderr:\nerr",
	} {
		if !strings.Contains(text, want) {
			t.Fatalf("expected error to contain %q, got:\n%s", want, text)
		}
	}
}

func TestOutputHonorsDryRun(t *testing.T) {
	var stdout bytes.Buffer
	var stderr bytes.Buffer

	out, err := Runner{DryRun: true, Stdout: &stdout, Stderr: &stderr}.Output(
		context.Background(),
		"sh",
		"-c",
		"printf real-output",
	)
	if err != nil {
		t.Fatalf("dry-run output should not fail: %v", err)
	}
	if out != "" {
		t.Fatalf("dry-run output should be empty, got %q", out)
	}
	if got := stdout.String(); !strings.Contains(got, "$ sh -c 'printf real-output'") {
		t.Fatalf("expected dry-run command log, got %q", got)
	}
}

func TestResolveCommandNamePrefersNixOSSudoWrapper(t *testing.T) {
	const sudoWrapper = "/run/wrappers/bin/sudo"

	got := resolveCommandName("sudo")
	path, _ := exec.LookPath("sudo")
	if isExecutableFile(sudoWrapper) && shouldUseSudoWrapper(path) {
		if got != sudoWrapper {
			t.Fatalf("expected sudo wrapper %q, got %q", sudoWrapper, got)
		}
		return
	}
	if got != "sudo" {
		t.Fatalf("expected fallback sudo, got %q", got)
	}
}

func TestShouldUseSudoWrapperForNixOSNonSetuidSudo(t *testing.T) {
	for _, path := range []string{
		"",
		"/run/current-system/sw/bin/sudo",
		"/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-sudo-1.9.17p2/bin/sudo",
	} {
		if !shouldUseSudoWrapper(path) {
			t.Fatalf("expected sudo wrapper for %q", path)
		}
	}
	for _, path := range []string{
		"/run/wrappers/bin/sudo",
		"/usr/bin/sudo",
		"/tmp/TestResolveCommandName/bin/sudo",
	} {
		if shouldUseSudoWrapper(path) {
			t.Fatalf("did not expect sudo wrapper for %q", path)
		}
	}
}

func TestResolveCommandNameLeavesNonSudoCommandsUntouched(t *testing.T) {
	if got := resolveCommandName("nixos-rebuild"); got != "nixos-rebuild" {
		t.Fatalf("expected non-sudo command unchanged, got %q", got)
	}
}

func TestCommandLogQuotesAndRedacts(t *testing.T) {
	var stdout bytes.Buffer

	err := Runner{
		DryRun: true,
		Stdout: &stdout,
		Redact: func(text string) string {
			return strings.ReplaceAll(text, "secret", "REDACTED")
		},
	}.Command(context.Background(), "printf", "hello world", "secret")
	if err != nil {
		t.Fatal(err)
	}

	got := stdout.String()
	for _, want := range []string{
		"$ printf 'hello world' REDACTED",
	} {
		if !strings.Contains(got, want) {
			t.Fatalf("expected quoted/redacted log %q, got %q", want, got)
		}
	}
}

func TestCommandLogSummarizesMultilineArgument(t *testing.T) {
	var stdout bytes.Buffer

	err := Runner{DryRun: true, Stdout: &stdout}.Command(
		context.Background(),
		"python3",
		"-c",
		"import os\nraise RuntimeError('this is source, not an error')\n",
		"/proc/123/fd/4",
	)
	if err != nil {
		t.Fatal(err)
	}

	got := strings.TrimSpace(stdout.String())
	if strings.Contains(got, "import os") || strings.Contains(got, "RuntimeError") {
		t.Fatalf("multiline source leaked into command log: %q", got)
	}
	if strings.Count(got, "\n") != 0 {
		t.Fatalf("one command produced a multiline log: %q", got)
	}
	if !strings.Contains(got, "'<multiline argument omitted>'") {
		t.Fatalf("multiline argument omission was not visible: %q", got)
	}
}
func TestCommandLogQuotesApostrophes(t *testing.T) {
	var stdout bytes.Buffer

	err := Runner{DryRun: true, Stdout: &stdout}.Command(
		context.Background(),
		"printf",
		"it's ready",
	)
	if err != nil {
		t.Fatal(err)
	}

	got := strings.TrimSpace(stdout.String())
	if !strings.Contains(got, `$ printf 'it'\''s ready'`) {
		t.Fatalf("apostrophe was not POSIX-escaped: %q", got)
	}
}

func TestOutputIncludesCapturedStderrOnFailure(t *testing.T) {
	var stdout bytes.Buffer
	var stderr bytes.Buffer

	_, err := Runner{Stdout: &stdout, Stderr: &stderr}.Output(
		context.Background(),
		"sh",
		"-c",
		"printf 'out\\n'; printf 'err\\n' >&2; exit 42",
	)
	if err == nil {
		t.Fatal("expected output failure")
	}

	text := err.Error()
	for _, want := range []string{
		"sh failed: exit status 42",
		"stdout:\nout",
		"stderr:\nerr",
	} {
		if !strings.Contains(text, want) {
			t.Fatalf("expected error to contain %q, got:\n%s", want, text)
		}
	}
}

func TestFailureOutputPreservesCompleteText(t *testing.T) {
	output := formatCommandFailureOutput("first\nsecond\nthird", "stderr")
	for _, want := range []string{"first", "second", "third", "stderr"} {
		if !strings.Contains(output, want) {
			t.Fatalf("failure output lost %q: %q", want, output)
		}
	}
}
func TestCommandFailurePreservesCompleteOutput(t *testing.T) {
	var stdout, stderr bytes.Buffer
	err := Runner{Stdout: &stdout, Stderr: &stderr, forceInteractive: true}.Command(
		context.Background(),
		"sh",
		"-c",
		"printf 'first\\n'; printf 'middle\\n'; printf 'last\\n' >&2; exit 42",
	)
	if err == nil {
		t.Fatal("expected command failure")
	}
	if !strings.Contains(stdout.String(), "\x1b[?25h\x1b[2J\x1b[H") {
		t.Fatalf("interactive display did not clear before returning: %q", stdout.String())
	}
	for _, want := range []string{"first", "middle", "last", "exit status 42"} {
		if !strings.Contains(err.Error(), want) {
			t.Fatalf("expected complete failure output to contain %q, got:\n%s", want, err)
		}
	}
}
func TestSudoAuthenticatesBeforeInteractiveProgress(t *testing.T) {
	dir := t.TempDir()
	sudo := filepath.Join(dir, "sudo")
	if err := os.WriteFile(sudo, []byte("#!/bin/sh\nif [ \"$1\" = \"-v\" ]; then printf 'Password: ' >&2; exit 0; fi\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)

	var stdout, stderr bytes.Buffer
	runner := New(false)
	runner.Stdout = &stdout
	runner.Stderr = &stderr
	runner.forceInteractive = true
	runner.SetHoldSuccess(true)
	if err := runner.Command(context.Background(), "sudo", "true"); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(stderr.String(), "Password:") {
		t.Fatalf("sudo prompt was not visible before progress UI: %q", stderr.String())
	}
	if !strings.Contains(stdout.String(), "\x1b[32mOperation successful\x1b[0m") {
		t.Fatalf("sudo authentication consumed the final success hold:\n%s", stdout.String())
	}
}

func TestCommandHoldsSuccessfulProgressScreen(t *testing.T) {
	var stdout, stderr bytes.Buffer
	runner := New(false)
	runner.Stdout = &stdout
	runner.Stderr = &stderr
	runner.forceInteractive = true
	runner.SetHoldSuccess(true)

	if err := runner.Command(context.Background(), "sh", "-c", "printf 'these 1 derivation will be built\n'; printf 'building /nix/store/example.drv\n'"); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(stdout.String(), "\x1b[32mOperation successful\x1b[0m") {
		t.Fatalf("successful progress screen was not rendered:\n%s", stdout.String())
	}
}
