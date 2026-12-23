package progress

import (
	"bufio"
	"fmt"
	"io"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/charmbracelet/x/term"
)

const logo = ` _    _   ___   _   _ ______  _    _  _____  _      _____
| |  | | / _ \ | | | || ___ \| |  | ||  ___|| |    |_   _|
| |  | |/ /_\ \| |_| || |_/ /| |  | || |__  | |      | |
| |/\| ||  _  ||  _  ||    / | |/\| ||  __| | |      | |
\  /\  /| | | || | | || |\ \ \  /\  /| |___ | |____  | |
 \/  \/ \_| |_/\_| |_/\_| \_| \/  \/ \____/ \_____/  \_/`

var spinnerFrames = [...]string{"◐", "◓", "◑", "◒"}

type Display struct {
	out io.Writer

	mu      sync.Mutex
	started time.Time
	command string
	phase   string
	frame   int
	running bool
	done    chan struct{}
	wait    sync.WaitGroup
}

func New(out io.Writer) *Display {
	return &Display{out: out}
}

func (d *Display) Start(command string) {
	d.StartWithElapsed(command, 0)
}

func (d *Display) StartWithElapsed(command string, elapsed time.Duration) {
	if d == nil || d.out == nil {
		return
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.running {
		return
	}
	d.started = time.Now().Add(-elapsed)
	d.command = command
	d.phase = "starting"
	d.frame = 0
	d.running = true
	d.done = make(chan struct{})
	_, _ = fmt.Fprint(d.out, "\x1b[?25l\x1b[2J\x1b[H")
	d.renderLocked(time.Since(d.started))
	d.wait.Add(1)
	go d.refresh()
}

func (d *Display) refresh() {
	defer d.wait.Done()
	ticker := time.NewTicker(250 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-ticker.C:
			d.mu.Lock()
			if d.running {
				d.renderLocked(time.Since(d.started))
			}
			d.mu.Unlock()
		case <-d.done:
			return
		}
	}
}

func (d *Display) renderLocked(elapsed time.Duration) {
	if d.out == nil {
		return
	}
	spinner := spinnerFrames[d.frame%len(spinnerFrames)]
	d.frame++
	if isCleanupCommand(d.command) {
		_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[%s] phase: %s\ncommand: %s\noperation: cleanup\nelapsed: %s\n",
			logo, spinner, d.phase, d.command, formatDuration(elapsed))
		return
	}
	_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[%s] phase: %s\ncommand: %s\nelapsed: %s\n",
		logo, spinner, d.phase, d.command, formatDuration(elapsed))
}

func (d *Display) renderFinalLocked(elapsed time.Duration) {
	if isCleanupCommand(d.command) {
		_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[done] phase: completed\ncommand: %s\noperation: cleanup\nelapsed: %s\n",
			logo, d.command, formatDuration(elapsed))
		return
	}
	_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[done] phase: completed\ncommand: %s\nelapsed: %s\n",
		logo, d.command, formatDuration(elapsed))
}

func (d *Display) Stop(_ error) {
	if d == nil || d.out == nil {
		return
	}
	d.mu.Lock()
	if !d.running {
		d.mu.Unlock()
		return
	}
	d.running = false
	close(d.done)
	d.mu.Unlock()
	d.wait.Wait()
	d.mu.Lock()
	defer d.mu.Unlock()
	_, _ = fmt.Fprint(d.out, "\x1b[?25h\x1b[2J\x1b[H")
}

func (d *Display) FinishSuccessAndWait() {
	if d == nil || d.out == nil {
		return
	}
	d.mu.Lock()
	if !d.running {
		d.mu.Unlock()
		return
	}
	d.running = false
	close(d.done)
	d.mu.Unlock()
	d.wait.Wait()

	d.mu.Lock()
	d.renderFinalLocked(time.Since(d.started))
	_, _ = fmt.Fprintf(d.out, "\x1b[32m%s\x1b[0m\nPress Enter to close...\n\x1b[?25h", successLabel(d.command))
	d.mu.Unlock()

	if !term.IsTerminal(os.Stdin.Fd()) {
		return
	}
	_, _ = bufio.NewReader(os.Stdin).ReadString('\n')
	d.mu.Lock()
	defer d.mu.Unlock()
	_, _ = fmt.Fprint(d.out, "\x1b[2J\x1b[H")
}

func formatDuration(value time.Duration) string {
	if value < time.Second {
		return "0s"
	}
	value = value.Round(time.Second)
	minutes := value / time.Minute
	seconds := (value % time.Minute) / time.Second
	if minutes > 0 {
		return fmt.Sprintf("%dm%02ds", minutes, seconds)
	}
	return fmt.Sprintf("%ds", seconds)
}

func isCleanupCommand(command string) bool {
	lower := strings.ToLower(command)
	return strings.Contains(lower, "nix-collect-garbage") ||
		strings.Contains(lower, "nix-store") ||
		strings.Contains(lower, "wahrwelt gc")
}

func successLabel(command string) string {
	if isCleanupCommand(command) {
		return "Cleanup successful"
	}
	lower := strings.ToLower(command)
	switch {
	case strings.Contains(lower, "nixos-rebuild"),
		strings.Contains(lower, "switch-to-configuration"),
		strings.Contains(lower, "nix build"),
		strings.Contains(lower, "wahrwelt update"),
		strings.Contains(lower, "wahrwelt apply"):
		return "Rebuild successful"
	default:
		return "Operation successful"
	}
}
