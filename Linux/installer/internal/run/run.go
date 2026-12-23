package run

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"os"
	"os/exec"
	"runtime"
	"strings"

	"github.com/TakuyaYagam1/wahrwelt/Linux/installer/internal/progress"
	"github.com/charmbracelet/x/term"
)

type CommandRunner interface {
	Command(ctx context.Context, name string, args ...string) error
	Output(ctx context.Context, name string, args ...string) (string, error)
	IsDryRun() bool
}

type SuccessHolder interface {
	SetHoldSuccess(bool)
}

func HoldSuccess(runner CommandRunner) {
	if holder, ok := runner.(SuccessHolder); ok {
		holder.SetHoldSuccess(true)
	}
}

// PinnedDirectoryOutputRunner runs exact argv with cwd pinned by an inherited
// directory descriptor. It avoids converting a /proc/<pid>/fd path itself into
// command input when the command recursively archives its operand.
type PinnedDirectoryOutputRunner interface {
	OutputInPinnedDirectory(ctx context.Context, directory *os.File, name string, args ...string) (string, error)
}

type Runner struct {
	DryRun           bool
	Plain            bool
	forceInteractive bool
	Stdout           io.Writer
	Stderr           io.Writer
	Redact           func(string) string
	holdSuccess      *bool
	aggregator       *progress.Aggregator
}

func New(dryRun bool) Runner {
	holdSuccess := false
	return Runner{
		DryRun:      dryRun,
		Stdout:      os.Stdout,
		Stderr:      os.Stderr,
		holdSuccess: &holdSuccess,
		aggregator:  progress.NewAggregator(),
	}
}

func (r Runner) IsDryRun() bool {
	return r.DryRun
}

func (r Runner) SetHoldSuccess(value bool) {
	if r.holdSuccess != nil {
		*r.holdSuccess = value
	}
}

func (r Runner) consumeHoldSuccess() bool {
	if r.holdSuccess == nil {
		return false
	}
	value := *r.holdSuccess
	*r.holdSuccess = false
	return value
}
func (r Runner) authenticateSudo(ctx context.Context) error {
	auth := r
	auth.Plain = true
	return auth.Command(ctx, "sudo", "-v")
}

func (r Runner) prepareCommand(ctx context.Context, name string, args []string) (Runner, error) {
	if isSudoValidate(name, args) {
		r.Plain = true
		return r, nil
	}
	if !r.DryRun && name == "sudo" && r.interactiveProgressEnabled() {
		if err := r.authenticateSudo(ctx); err != nil {
			return r, fmt.Errorf("authenticate sudo: %w", err)
		}
	}
	return r, nil
}

func isSudoValidate(name string, args []string) bool {
	return name == "sudo" && len(args) == 1 && args[0] == "-v"
}

func (r Runner) Command(ctx context.Context, name string, args ...string) error {
	var err error
	r, err = r.prepareCommand(ctx, name, args)
	if err != nil {
		return err
	}
	stdout := writerOrDefault(r.Stdout, os.Stdout)
	stderr := writerOrDefault(r.Stderr, os.Stderr)
	commandLog := r.commandLog(name, args)
	display := r.startDisplay(stdout, commandLog)
	if display == nil {
		if _, err := fmt.Fprintln(stdout, commandLog); err != nil {
			return fmt.Errorf("write command log: %w", err)
		}
	}
	if r.DryRun {
		if display != nil {
			display.Stop(nil)
		}
		return nil
	}
	cmd := exec.CommandContext(ctx, resolveCommandName(name), args...)
	var stdoutBuf, stderrBuf bytes.Buffer
	if display != nil {
		cmd.Stdout = io.MultiWriter(&stdoutBuf, progressObserver{display: display})
		cmd.Stderr = io.MultiWriter(&stderrBuf, progressObserver{display: display})
	} else {
		cmd.Stdout = io.MultiWriter(stdout, &stdoutBuf)
		cmd.Stderr = io.MultiWriter(stderr, &stderrBuf)
	}
	cmd.Stdin = os.Stdin
	err = cmd.Run()
	if display != nil {
		if err == nil && r.consumeHoldSuccess() {
			display.FinishSuccessAndWait()
		} else {
			display.Stop(err)
		}
	} else if !isSudoValidate(name, args) {
		_ = r.consumeHoldSuccess()
	}
	if err != nil {
		return fmt.Errorf("%s failed: %w%s", name, commandError(ctx, err), formatCommandFailureOutput(stdoutBuf.String(), stderrBuf.String()))
	}
	return nil
}

func (r Runner) Output(ctx context.Context, name string, args ...string) (string, error) {
	stdout := writerOrDefault(r.Stdout, os.Stdout)
	commandLog := r.commandLog(name, args)
	display := r.startDisplay(stdout, commandLog)
	if display == nil {
		if _, err := fmt.Fprintln(stdout, commandLog); err != nil {
			return "", fmt.Errorf("write command log: %w", err)
		}
	}
	if r.DryRun {
		if display != nil {
			display.Stop(nil)
		}
		return "", nil
	}
	cmd := exec.CommandContext(ctx, resolveCommandName(name), args...)
	var out, stderrBuf bytes.Buffer
	if display != nil {
		cmd.Stdout = io.MultiWriter(&out, progressObserver{display: display})
	} else {
		cmd.Stdout = &out
	}
	if display != nil {
		cmd.Stderr = io.MultiWriter(&stderrBuf, progressObserver{display: display})
	} else {
		cmd.Stderr = io.MultiWriter(writerOrDefault(r.Stderr, os.Stderr), &stderrBuf)
	}
	err := cmd.Run()
	if display != nil {
		display.Stop(err)
	}
	if err != nil {
		return "", fmt.Errorf("%s failed: %w%s", name, commandError(ctx, err), formatCommandFailureOutput(out.String(), stderrBuf.String()))
	}
	return strings.TrimSpace(out.String()), nil
}

func (r Runner) OutputInPinnedDirectory(ctx context.Context, directory *os.File, name string, args ...string) (string, error) {
	if directory == nil {
		return "", fmt.Errorf("missing pinned command directory")
	}
	info, err := directory.Stat()
	if err != nil {
		return "", fmt.Errorf("inspect pinned command directory: %w", err)
	}
	if !info.IsDir() {
		return "", fmt.Errorf("pinned command cwd is not a directory")
	}
	stdout := writerOrDefault(r.Stdout, os.Stdout)
	commandLog := r.commandLog(name, args)
	display := r.startDisplay(stdout, commandLog)
	if display == nil {
		if _, err := fmt.Fprintln(stdout, commandLog); err != nil {
			return "", fmt.Errorf("write command log: %w", err)
		}
	}
	if r.DryRun {
		if display != nil {
			display.Stop(nil)
		}
		return "", nil
	}
	cmd := exec.CommandContext(ctx, resolveCommandName(name), args...)
	// Go changes cwd before exec. Resolve the caller's still-live pinned
	// descriptor here; the resulting child cwd remains the exact inode even if
	// its public name is concurrently renamed or replaced. Using /proc/self with
	// ExtraFiles is invalid because chdir precedes the child FD remap.
	cmd.Dir = fmt.Sprintf("/proc/%d/fd/%d", os.Getpid(), directory.Fd())
	var out, stderrBuf bytes.Buffer
	if display != nil {
		cmd.Stdout = io.MultiWriter(&out, progressObserver{display: display})
	} else {
		cmd.Stdout = &out
	}
	if display != nil {
		cmd.Stderr = io.MultiWriter(&stderrBuf, progressObserver{display: display})
	} else {
		cmd.Stderr = io.MultiWriter(writerOrDefault(r.Stderr, os.Stderr), &stderrBuf)
	}
	err = cmd.Run()
	runtime.KeepAlive(directory)
	if display != nil {
		display.Stop(err)
	}
	if err != nil {
		return "", fmt.Errorf("%s failed: %w%s", name, commandError(ctx, err), formatCommandFailureOutput(out.String(), stderrBuf.String()))
	}
	return strings.TrimSpace(out.String()), nil
}

func resolveCommandName(name string) string {
	if name != "sudo" {
		return name
	}
	const sudoWrapper = "/run/wrappers/bin/sudo"
	path, _ := exec.LookPath(name)
	if shouldUseSudoWrapper(path) && isExecutableFile(sudoWrapper) {
		return sudoWrapper
	}
	return name
}

func shouldUseSudoWrapper(path string) bool {
	return path == "" || path == "/run/current-system/sw/bin/sudo" || strings.HasPrefix(path, "/nix/store/")
}

func isExecutableFile(path string) bool {
	info, err := os.Stat(path)
	return err == nil && !info.IsDir() && info.Mode().Perm()&0o111 != 0
}

func (r Runner) commandLog(name string, args []string) string {
	parts := make([]string, 0, len(args)+1)
	parts = append(parts, shellQuote(name))
	for _, arg := range args {
		if strings.ContainsAny(arg, "\r\n") {
			arg = "<multiline argument omitted>"
		}
		parts = append(parts, shellQuote(arg))
	}
	line := "$ " + strings.Join(parts, " ")
	if r.Redact != nil {
		return r.Redact(line)
	}
	return line
}

func writerOrDefault(writer io.Writer, fallback io.Writer) io.Writer {
	if writer != nil {
		return writer
	}
	return fallback
}

func shellQuote(value string) string {
	if value == "" {
		return "''"
	}
	if isShellSafe(value) {
		return value
	}
	return "'" + strings.ReplaceAll(value, "'", "'\\''") + "'"
}

func isShellSafe(value string) bool {
	for _, r := range value {
		switch {
		case r >= 'a' && r <= 'z':
		case r >= 'A' && r <= 'Z':
		case r >= '0' && r <= '9':
		case strings.ContainsRune("_@%+=:,./-", r):
		default:
			return false
		}
	}
	return true
}

func commandError(ctx context.Context, commandErr error) error {
	if ctxErr := ctx.Err(); ctxErr != nil {
		return ctxErr
	}
	return commandErr
}

func formatCommandFailureOutput(stdout, stderr string) string {
	stdoutEmpty := strings.TrimSpace(stdout) == ""
	stderrEmpty := strings.TrimSpace(stderr) == ""
	switch {
	case stdoutEmpty && stderrEmpty:
		return ""
	case stdoutEmpty:
		return "\nstderr:\n" + stderr
	case stderrEmpty || stderr == stdout:
		return "\noutput:\n" + stdout
	default:
		return "\nstdout:\n" + stdout + "\nstderr:\n" + stderr
	}
}

type progressObserver struct {
	display *progress.Display
}

func (w progressObserver) Write(p []byte) (int, error) {
	w.display.Observe(p)
	return len(p), nil
}

func (r Runner) interactiveProgressEnabled() bool {
	if r.DryRun || r.Plain {
		return false
	}
	if r.forceInteractive {
		return true
	}
	file, ok := r.Stdout.(*os.File)
	return ok && term.IsTerminal(file.Fd())
}

func (r Runner) startDisplay(stdout io.Writer, command string) *progress.Display {
	if !r.interactiveProgressEnabled() {
		return nil
	}
	display := progress.NewWithAggregator(stdout, r.aggregator)
	display.Start(command)
	return display
}
