package gc

import (
	"context"
	"reflect"
	"testing"
)

type recordingRunner struct {
	calls [][]string
}

func (r *recordingRunner) Command(_ context.Context, name string, args ...string) error {
	r.calls = append(r.calls, append([]string{name}, args...))
	return nil
}
func (*recordingRunner) Output(context.Context, string, ...string) (string, error) { return "", nil }
func (*recordingRunner) IsDryRun() bool                                            { return false }

func TestRunUsesSafeRetentionGC(t *testing.T) {
	runner := &recordingRunner{}
	if err := Run(context.Background(), Options{Runner: runner, Retention: "14d"}); err != nil {
		t.Fatal(err)
	}
	want := [][]string{
		{"nix-collect-garbage", "--delete-older-than", "14d", "--option", "keep-derivations", "true", "--option", "keep-outputs", "true"},
		{"sudo", "nix-collect-garbage", "--delete-older-than", "14d", "--option", "keep-derivations", "true", "--option", "keep-outputs", "true"},
		{"sudo", "nix-store", "--optimise"},
	}
	if !reflect.DeepEqual(runner.calls, want) {
		t.Fatalf("safe GC calls = %#v, want %#v", runner.calls, want)
	}
}

func TestRunFullGCDisablesOutputRetention(t *testing.T) {
	runner := &recordingRunner{}
	if err := Run(context.Background(), Options{Runner: runner, Full: true}); err != nil {
		t.Fatal(err)
	}
	want := [][]string{
		{"nix-collect-garbage", "--delete-old", "--option", "keep-derivations", "true", "--option", "keep-outputs", "false"},
		{"sudo", "nix-collect-garbage", "--delete-old", "--option", "keep-derivations", "true", "--option", "keep-outputs", "false"},
		{"sudo", "nix-store", "--optimise"},
	}
	if !reflect.DeepEqual(runner.calls, want) {
		t.Fatalf("full GC calls = %#v, want %#v", runner.calls, want)
	}
}
