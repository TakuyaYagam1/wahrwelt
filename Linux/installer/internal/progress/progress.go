package progress

import (
	"bufio"
	"fmt"
	"io"
	"os"
	"regexp"
	"strconv"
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

var (
	totalDerivationsPattern = regexp.MustCompile(`these ([0-9]+) derivations? will be built`)
	buildingPattern         = regexp.MustCompile(`building\s+'[^']+\.drv'`)
	ansiPattern             = regexp.MustCompile(`\x1b\[[0-?]*[ -/]*[@-~]`)
)

const maxPending = 64 * 1024

var spinnerFrames = [...]string{"◐", "◓", "◑", "◒"}

type Display struct {
	out io.Writer

	mu               sync.Mutex
	started          time.Time
	command          string
	phase            string
	derivations      int
	downloads        int
	totalDerivations int
	pending          string
	frame            int
	running          bool
	done             chan struct{}
	wait             sync.WaitGroup
}

func New(out io.Writer) *Display {
	return &Display{out: out}
}

func (d *Display) Start(command string) {
	if d == nil || d.out == nil {
		return
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.running {
		return
	}
	d.started = time.Now()
	d.command = command
	d.phase = "starting"
	d.derivations = 0
	d.downloads = 0
	d.totalDerivations = 0
	d.pending = ""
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

func (d *Display) Observe(data []byte) {
	if d == nil || len(data) == 0 {
		return
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	if !d.running {
		return
	}
	d.pending += string(data)
	for {
		idx := strings.IndexAny(d.pending, "\r\n")
		if idx < 0 {
			break
		}
		d.observeLineLocked(d.pending[:idx])
		delimiter := d.pending[idx]
		d.pending = d.pending[idx+1:]
		if delimiter == '\r' && strings.HasPrefix(d.pending, "\n") {
			d.pending = d.pending[1:]
		}
	}
	if len(d.pending) > maxPending {
		d.pending = d.pending[len(d.pending)-maxPending:]
	}
	d.renderLocked(time.Since(d.started))
}

func (d *Display) observeLineLocked(line string) {
	line = strings.TrimSpace(ansiPattern.ReplaceAllString(line, ""))
	if line == "" {
		return
	}
	lower := strings.ToLower(line)
	if matches := totalDerivationsPattern.FindStringSubmatch(lower); len(matches) == 2 {
		if total, err := strconv.Atoi(matches[1]); err == nil {
			d.totalDerivations = total
		}
	}
	switch {
	case strings.Contains(lower, "copying path"):
		d.phase = "downloading"
		d.downloads++
	case buildingPattern.MatchString(lower):
		d.phase = "building"
		d.derivations++
	case totalDerivationsPattern.MatchString(lower):
		d.phase = "building"
	default:
		d.phase = "working"
	}
}

func (d *Display) renderLocked(elapsed time.Duration) {
	if d.out == nil {
		return
	}
	spinner := spinnerFrames[d.frame%len(spinnerFrames)]
	d.frame++
	_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[%s] phase: %s\ncommand: %s\nbuilds observed: %d\ndownloads: %d\nelapsed: %s",
		logo, spinner, d.phase, d.command, d.derivations, d.downloads, formatDuration(elapsed))
	if d.totalDerivations > 0 {
		progress := d.derivations
		if progress > d.totalDerivations {
			progress = d.totalDerivations
		}
		percent := progress * 100 / d.totalDerivations
		_, _ = fmt.Fprintf(d.out, "\nbuilds observed: %d/%d (%d%%)", progress, d.totalDerivations, percent)
		if d.derivations > 0 && d.derivations < d.totalDerivations {
			eta := elapsed * time.Duration(d.totalDerivations-d.derivations) / time.Duration(d.derivations)
			_, _ = fmt.Fprintf(d.out, "\nETA (estimate): ~%s", formatDuration(eta))
		}
	}
	_, _ = fmt.Fprint(d.out, "\n")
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
	// Clear the rendered frame and restore the cursor before callers print an
	// error or continue with another command.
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
	d.renderLocked(time.Since(d.started))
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
func successLabel(command string) string {
	lower := strings.ToLower(command)
	switch {
	case strings.Contains(lower, "nix-collect-garbage"),
		strings.Contains(lower, "nix-store"),
		strings.Contains(lower, "wahrwelt gc"):
		return "Cleanup successful"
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
