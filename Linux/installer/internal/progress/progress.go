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

var spinnerFrames = [...]string{"◐", "◓", "◑", "◒"}

var gcResultPattern = regexp.MustCompile(`(?i)([0-9]+)\s+paths?\s+deleted.*?([0-9]+(?:\.[0-9]+)?)\s*(B|KiB|MiB|GiB|TiB)\s+freed`)

type LogSnapshot struct {
	Logs         []string
	DeletedItems int
	Reclaimed    string
}

type LogStore struct {
	mu           sync.Mutex
	logs         []string
	deletedItems int
	reclaimed    string
}

func NewLogStore() *LogStore {
	return &LogStore{}
}

func (s *LogStore) Add(line string, deletedItems int, reclaimed string) {
	if s == nil {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.logs = append(s.logs, line)
	if len(s.logs) > 5 {
		s.logs = s.logs[len(s.logs)-5:]
	}
	if deletedItems > 0 {
		s.deletedItems = deletedItems
	}
	if reclaimed != "" {
		s.reclaimed = reclaimed
	}
}

func (s *LogStore) Snapshot() LogSnapshot {
	if s == nil {
		return LogSnapshot{}
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	return LogSnapshot{
		Logs:         append([]string(nil), s.logs...),
		DeletedItems: s.deletedItems,
		Reclaimed:    s.reclaimed,
	}
}

type Display struct {
	out io.Writer

	mu           sync.Mutex
	started      time.Time
	command      string
	phase        string
	frame        int
	logs         []string
	pending      string
	deletedItems int
	reclaimed    string
	store        *LogStore
	running      bool
	done         chan struct{}
	wait         sync.WaitGroup
}

func New(out io.Writer) *Display {
	return NewWithLogStore(out, NewLogStore())
}

func NewWithLogStore(out io.Writer, store *LogStore) *Display {
	return &Display{out: out, store: store}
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
	d.logs = nil
	d.pending = ""
	d.deletedItems = 0
	d.reclaimed = ""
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
		index := strings.IndexAny(d.pending, "\r\n")
		if index < 0 {
			break
		}
		d.observeLogLocked(d.pending[:index])
		d.pending = d.pending[index+1:]
	}
	if len(d.pending) > 64*1024 {
		d.pending = d.pending[len(d.pending)-64*1024:]
	}
	d.renderLocked(time.Since(d.started))
}

func (d *Display) observeLogLocked(line string) {
	line = strings.TrimSpace(line)
	if line == "" {
		return
	}
	d.logs = append(d.logs, line)
	if len(d.logs) > 5 {
		d.logs = d.logs[len(d.logs)-5:]
	}
	lower := strings.ToLower(line)
	switch {
	case strings.Contains(lower, "optim"):
		d.phase = "optimising"
	case strings.Contains(lower, "delet") || strings.Contains(lower, "garbage"):
		d.phase = "collecting"
	default:
		d.phase = "working"
	}
	lineDeleted := 0
	lineReclaimed := ""
	if match := gcResultPattern.FindStringSubmatch(line); len(match) == 4 {
		if count, err := strconv.Atoi(match[1]); err == nil {
			d.deletedItems = count
			lineDeleted = count
		}
		d.reclaimed = match[2] + " " + match[3]
		lineReclaimed = d.reclaimed
	}
	if d.store != nil {
		d.store.Add(line, lineDeleted, lineReclaimed)
	}
}

func candyBar(frame int) string {
	const width = 28
	var bar strings.Builder
	bar.Grow(width + 2)
	bar.WriteByte('[')
	for index := range width {
		if index == frame%width {
			bar.WriteRune('●')
		} else {
			bar.WriteRune('·')
		}
	}
	bar.WriteByte(']')
	return bar.String()
}

func (d *Display) renderCleanupLocked(spinner string, elapsed time.Duration, final bool) {
	status := "phase: " + d.phase
	if final {
		status = "phase: completed"
	}
	logs := d.logs
	deletedItems := d.deletedItems
	reclaimed := d.reclaimed
	if d.store != nil {
		snapshot := d.store.Snapshot()
		logs = snapshot.Logs
		deletedItems = snapshot.DeletedItems
		reclaimed = snapshot.Reclaimed
	}
	_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[%s] %s\ncommand: %s\noperation: cleanup\n%s\n",
		logo, spinner, status, d.command, candyBar(d.frame))
	if len(logs) > 0 {
		_, _ = fmt.Fprint(d.out, "logs:\n")
		for _, line := range logs {
			_, _ = fmt.Fprintf(d.out, "  %s\n", line)
		}
	}
	if deletedItems > 0 {
		_, _ = fmt.Fprintf(d.out, "deleted: %d\n", deletedItems)
	}
	if reclaimed != "" {
		_, _ = fmt.Fprintf(d.out, "reclaimed: %s\n", reclaimed)
	}
	_, _ = fmt.Fprintf(d.out, "elapsed: %s\n", formatDuration(elapsed))
}

func (d *Display) renderLocked(elapsed time.Duration) {
	if d.out == nil {
		return
	}
	spinner := spinnerFrames[d.frame%len(spinnerFrames)]
	d.frame++
	if isCleanupCommand(d.command) {
		d.renderCleanupLocked(spinner, elapsed, false)
		return
	}
	_, _ = fmt.Fprintf(d.out, "\x1b[H\x1b[2J%s\n\n[%s] phase: %s\ncommand: %s\nelapsed: %s\n",
		logo, spinner, d.phase, d.command, formatDuration(elapsed))
}

func (d *Display) renderFinalLocked(elapsed time.Duration) {
	if isCleanupCommand(d.command) {
		d.renderCleanupLocked("", elapsed, true)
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
