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

func TestClassifyNomCommand(t *testing.T) {
	tests := []struct {
		name string
		args []string
		want nomRoute
	}{
		{name: "nix", args: []string{"--extra-experimental-features", "nix-command flakes", "build", ".#wahrwelt"}, want: nomRouteBuild},
		{name: "nix", args: []string{"build", ".#wahrwelt"}, want: nomRouteBuild},
		{name: "nixos-rebuild", args: []string{"switch", "--flake", "path:/etc/nixos#host"}, want: nomRouteRebuild},
		{name: "sudo", args: []string{"nixos-rebuild", "switch", "--flake", "path:/etc/nixos#host"}, want: nomRouteRebuild},
		{name: "sudo", args: []string{"--preserve-env=SSH_AUTH_SOCK", "--", "/nix/store/example-wahrwelt/bin/wahrwelt", "update", "--dest", "/etc/nixos"}, want: nomRouteRebuild},
		{name: "nix", args: []string{"flake", "metadata", "."}, want: nomRouteNone},
		{name: "sudo", args: []string{"cp", "-a", "source", "dest"}, want: nomRouteNone},
	}
	for _, tt := range tests {
		t.Run(tt.name+" "+strings.Join(tt.args, " "), func(t *testing.T) {
			if got := classifyNomCommand(tt.name, tt.args); got != tt.want {
				t.Fatalf("classifyNomCommand(%q, %q) = %v, want %v", tt.name, tt.args, got, tt.want)
			}
		})
	}
}

func TestNixBuildUsesNomDropInAndPreservesExitStatus(t *testing.T) {
	dir := t.TempDir()
	argsPath := filepath.Join(dir, "args")
	nom := filepath.Join(dir, "nom")
	if err := os.WriteFile(nom, []byte("#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$NOM_ARGS\"\nprintf 'nom build output\\n'\nexit 23\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	t.Setenv("NOM_ARGS", argsPath)

	var stdout, stderr bytes.Buffer
	runner := Runner{Stdout: &stdout, Stderr: &stderr, forceInteractive: true}
	err := runner.Command(context.Background(), "nix", "--extra-experimental-features", "nix-command flakes", "build", ".#wahrwelt")
	if err == nil {
		t.Fatal("expected nom failure")
	}
	if !strings.Contains(err.Error(), "nix failed: exit status 23") {
		t.Fatalf("expected original exit status in error, got %v", err)
	}
	if !strings.Contains(err.Error(), "nom build output") {
		t.Fatalf("expected nom output in error, got %v", err)
	}
	args, readErr := os.ReadFile(argsPath)
	if readErr != nil {
		t.Fatal(readErr)
	}
	if got, want := string(args), "build\n--extra-experimental-features\nnix-command flakes\n.#wahrwelt\n"; got != want {
		t.Fatalf("nom did not receive subcommand-first argv: %q, want %q", got, want)
	}
}

func TestNomRouteDoesNotStartLegacyProgressDisplay(t *testing.T) {
	dir := t.TempDir()
	nom := filepath.Join(dir, "nom")
	if err := os.WriteFile(nom, []byte("#!/bin/sh\nprintf 'nom output\n'\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)

	var stdout, stderr bytes.Buffer
	runner := Runner{Stdout: &stdout, Stderr: &stderr, forceInteractive: true}
	if err := runner.Command(context.Background(), "nix", "build", ".#wahrwelt"); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(stdout.String(), "phase: starting") {
		t.Fatalf("legacy Wahrwelt progress renderer competed with nom:\n%s", stdout.String())
	}
	if !strings.Contains(stdout.String(), "nom output") {
		t.Fatalf("nom output was not forwarded:\n%s", stdout.String())
	}
}

func TestOutputNixBuildUsesNomDropIn(t *testing.T) {
	dir := t.TempDir()
	argsPath := filepath.Join(dir, "args")
	nom := filepath.Join(dir, "nom")
	if err := os.WriteFile(nom, []byte("#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$NOM_ARGS\"\nprintf 'build progress\\n' >&2\nprintf '/nix/store/result\\n'\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	t.Setenv("NOM_ARGS", argsPath)

	var stdout, stderr bytes.Buffer
	runner := Runner{Stdout: &stdout, Stderr: &stderr, forceInteractive: true}
	out, err := runner.Output(context.Background(), "nix", "build", "--print-out-paths", ".#wahrwelt")
	if err != nil {
		t.Fatal(err)
	}
	if out != "/nix/store/result" {
		t.Fatalf("expected machine-readable build output, got %q", out)
	}
	if !strings.Contains(stdout.String(), "build progress") {
		t.Fatalf("expected nom progress output, got %q", stdout.String())
	}
	args, readErr := os.ReadFile(argsPath)
	if readErr != nil {
		t.Fatalf("read nom args: %v", readErr)
	}
	if got, want := string(args), "build\n--print-out-paths\n.#wahrwelt\n"; got != want {
		t.Fatalf("nom did not receive drop-in argv: %q, want %q", got, want)
	}
}

func TestNixosRebuildFeedsCombinedOutputToNomAndPreservesChildFailure(t *testing.T) {
	dir := t.TempDir()
	inputPath := filepath.Join(dir, "nom-input")
	child := filepath.Join(dir, "nixos-rebuild")
	if err := os.WriteFile(child, []byte("#!/bin/sh\nprintf 'child stdout\\n'; printf 'child stderr\\n' >&2; exit 29\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	nom := filepath.Join(dir, "nom")
	if err := os.WriteFile(nom, []byte("#!/bin/sh\n: > \"$NOM_INPUT\"\nwhile IFS= read -r line; do printf '%s\\n' \"$line\" >> \"$NOM_INPUT\"; done\nprintf 'nom rendered output\\n'\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	t.Setenv("NOM_INPUT", inputPath)

	var stdout, stderr bytes.Buffer
	runner := Runner{Stdout: &stdout, Stderr: &stderr, forceInteractive: true}
	err := runner.Command(context.Background(), "nixos-rebuild", "switch", "--flake", "path:/etc/nixos#host")
	if err == nil {
		t.Fatal("expected child failure")
	}
	if !strings.Contains(err.Error(), "nixos-rebuild failed: exit status 29") {
		t.Fatalf("expected child exit status in error, got %v", err)
	}
	for _, want := range []string{"child stdout", "child stderr"} {
		if !strings.Contains(err.Error(), want) {
			t.Fatalf("expected child failure output %q, got %v", want, err)
		}
	}
	input, readErr := os.ReadFile(inputPath)
	if readErr != nil {
		t.Fatalf("read nom input: %v", readErr)
	}
	for _, want := range []string{"child stdout", "child stderr"} {
		if !strings.Contains(string(input), want) {
			t.Fatalf("nom input missing %q: %q", want, input)
		}
	}
	if !strings.Contains(stdout.String(), "nom rendered output") {
		t.Fatalf("nom output was not forwarded: %q", stdout.String())
	}
}

func TestPlainModeBypassesNomRouting(t *testing.T) {
	dir := t.TempDir()
	child := filepath.Join(dir, "nix")
	if err := os.WriteFile(child, []byte("#!/bin/sh\nprintf 'raw nix output\\n'\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)

	var stdout, stderr bytes.Buffer
	runner := Runner{Plain: true, Stdout: &stdout, Stderr: &stderr, forceInteractive: true}
	if err := runner.Command(context.Background(), "nix", "build", ".#wahrwelt"); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(stdout.String(), "raw nix output") {
		t.Fatalf("plain mode did not forward raw output: %q", stdout.String())
	}
	if strings.Contains(stdout.String(), "\x1b[") {
		t.Fatalf("plain mode emitted renderer control sequences: %q", stdout.String())
	}
}

func TestNomUnavailableReturnsSetupError(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("PATH", dir)

	var stdout bytes.Buffer
	err := (Runner{Stdout: &stdout, forceInteractive: true}).Command(context.Background(), "nix", "build", ".#wahrwelt")
	if err == nil {
		t.Fatal("expected missing nom error")
	}
	if !strings.Contains(err.Error(), "nom") || !strings.Contains(err.Error(), "unavailable") {
		t.Fatalf("expected clear nom setup error, got %v", err)
	}
}

func TestNomStartFailureReturnsSetupError(t *testing.T) {
	dir := t.TempDir()
	nom := filepath.Join(dir, "nom")
	if err := os.WriteFile(nom, []byte("#!/nonexistent/nom-shell\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)

	var stdout bytes.Buffer
	err := (Runner{Stdout: &stdout, forceInteractive: true}).Command(context.Background(), "nix", "build", ".#wahrwelt")
	if err == nil {
		t.Fatal("expected nom start error")
	}
	if !strings.Contains(err.Error(), "start nom renderer") {
		t.Fatalf("expected clear nom start error, got %v", err)
	}
}
