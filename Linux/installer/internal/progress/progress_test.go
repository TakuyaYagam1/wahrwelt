package progress

import (
	"bytes"
	"strings"
	"testing"
)

func TestDisplayRendersExactLogoAndObservedProgress(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build --print-out-paths")
	d.Observe([]byte("building '/nix/store/example.drv'\ncopying path '/nix/store/input'\n"))
	d.Stop(nil)

	text := out.String()
	for _, want := range []string{
		" _    _   ___   _   _ ______  _    _  _____  _      _____",
		"| |  | | / _ \\ | | | || ___ \\| |  | ||  ___|| |    |_   _|",
		"builds observed: 1",
		"downloads: 1",
		"$ nix build --print-out-paths",
	} {
		if !strings.Contains(text, want) {
			t.Fatalf("display missing %q in:\n%s", want, text)
		}
	}
}

func TestDisplayDoesNotInventETAWithoutTotal(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.Observe([]byte("building '/nix/store/example.drv'\n"))
	d.Stop(nil)
	if strings.Contains(out.String(), "ETA") {
		t.Fatalf("display invented ETA without a known total:\n%s", out.String())
	}
}
func TestDisplayShowsSpinnerAndPercentageWhenTotalIsKnown(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.Observe([]byte("these 4 derivations will be built\nbuilding '/nix/store/example.drv'\n"))
	d.Stop(nil)

	text := out.String()
	if !strings.Contains(text, "[") || !strings.Contains(text, "] phase: building") {
		t.Fatalf("display missing spinner frame:\n%s", text)
	}
	if !strings.Contains(text, "builds observed: 1/4 (25%)") {
		t.Fatalf("display missing percentage:\n%s", text)
	}
}

func TestDisplaySummaryOnlySetsTotal(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.Observe([]byte("these 4 derivations will be built\nbuilding '/nix/store/example.drv'\n"))
	d.Stop(nil)

	text := out.String()
	if !strings.Contains(text, "builds observed: 1") {
		t.Fatalf("summary line counted as a build:\n%s", text)
	}
	if strings.Contains(text, "builds observed: 2") {
		t.Fatalf("summary line incremented observed builds:\n%s", text)
	}
}

func TestDisplayParsesCarriageReturnAndANSIStatusLines(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.Observe([]byte("\x1b[2Kthese 2 derivations will be built\r\x1b[2Kbuilding '/nix/store/example.drv'\r\x1b[2Kcopying path '/nix/store/input'\n"))
	d.Stop(nil)

	text := out.String()
	if !strings.Contains(text, "builds observed: 1") {
		t.Fatalf("carriage-return build line was not parsed:\n%s", text)
	}
	if !strings.Contains(text, "downloads: 1") {
		t.Fatalf("carriage-return copy line was not parsed:\n%s", text)
	}
	if !strings.Contains(text, "builds observed: 1/2 (50%)") {
		t.Fatalf("ANSI-stripped total was not parsed:\n%s", text)
	}
}

func TestDisplayStartResetsCountersAndSpinner(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.Observe([]byte("building '/nix/store/first.drv'\ncopying path '/nix/store/input'\n"))
	d.Stop(nil)

	d.Start("$ nix build again")
	if d.derivations != 0 || d.downloads != 0 || d.totalDerivations != 0 || d.pending != "" || d.frame != 1 {
		t.Fatalf("display state was not reset: derivations=%d downloads=%d total=%d pending=%q frame=%d", d.derivations, d.downloads, d.totalDerivations, d.pending, d.frame)
	}
	d.Stop(nil)
}
func TestDisplaySuccessLeavesFinalFrameVisible(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ nix build")
	d.Observe([]byte("these 2 derivations will be built\nbuilding '/nix/store/example.drv'\ncopying path '/nix/store/input'\n"))
	d.FinishSuccessAndWait()

	text := out.String()
	if !strings.Contains(text, "\x1b[32mRebuild successful\x1b[0m") {
		t.Fatalf("success status is not green:\n%s", text)
	}
	if !strings.Contains(text, "builds observed: 1/2 (50%)") || !strings.Contains(text, "downloads: 1") {
		t.Fatalf("final statistics missing:\n%s", text)
	}
	success := strings.LastIndex(text, "\x1b[32mRebuild successful\x1b[0m")
	if clearIndex := strings.LastIndex(text, "\x1b[2J\x1b[H"); clearIndex > success {
		t.Fatalf("final success screen was cleared immediately:\n%s", text)
	}
}
func TestDisplayCleanupUsesCleanupSuccessLabel(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ sudo nix-store --optimise")
	d.FinishSuccessAndWait()

	text := out.String()
	if !strings.Contains(text, "\x1b[32mCleanup successful\x1b[0m") {
		t.Fatalf("cleanup success label is wrong:\n%s", text)
	}
	if strings.Contains(text, "Rebuild successful") {
		t.Fatalf("cleanup was mislabeled as a rebuild:\n%s", text)
	}
}
func TestDisplayCleanupHidesBuildMetrics(t *testing.T) {
	var out bytes.Buffer
	d := New(&out)
	d.Start("$ sudo nix-store --optimise")
	d.Observe([]byte("optimising store\n"))
	d.FinishSuccessAndWait()

	text := out.String()
	if strings.Contains(text, "builds observed") || strings.Contains(text, "downloads:") {
		t.Fatalf("cleanup UI showed rebuild-only metrics:\n%s", text)
	}
	if !strings.Contains(text, "operation: cleanup") {
		t.Fatalf("cleanup UI omitted operation label:\n%s", text)
	}
}
func TestDisplaySuccessUsesCumulativeStats(t *testing.T) {
	var out bytes.Buffer
	aggregate := NewAggregator()

	first := NewWithAggregator(&out, aggregate)
	first.Start("$ nix build")
	first.Observe([]byte("these 2 derivations will be built\nbuilding '/nix/store/first.drv'\ncopying path '/nix/store/input'\n"))
	first.Stop(nil)

	final := NewWithAggregator(&out, aggregate)
	final.Start("$ nixos-rebuild switch")
	final.FinishSuccessAndWait()

	text := out.String()
	if !strings.Contains(text, "builds observed: 1/2 (50%)") || !strings.Contains(text, "downloads: 1") {
		t.Fatalf("final screen did not include cumulative stats:\n%s", text)
	}
}
