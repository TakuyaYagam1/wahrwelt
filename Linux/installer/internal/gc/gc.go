package gc

import (
	"context"
	"fmt"

	"github.com/TakuyaYagam1/wahrwelt/Linux/installer/internal/run"
)

type Options struct {
	Full      bool
	Retention string
	DryRun    bool
	Plain     bool
	Runner    run.CommandRunner
}

func Run(ctx context.Context, opts Options) error {
	runner := opts.Runner
	if runner == nil {
		configured := run.New(opts.DryRun)
		configured.Plain = opts.Plain
		runner = configured
	}
	if opts.Full {
		return runGC(ctx, runner, "--delete-old", "", "false")
	}
	retention := opts.Retention
	if retention == "" {
		retention = "14d"
	}
	if retention == "0" {
		return fmt.Errorf("GC retention must be positive")
	}
	return runGC(ctx, runner, "--delete-older-than", retention, "true")
}

func runGC(ctx context.Context, runner run.CommandRunner, action, value, keepOutputs string) error {
	args := []string{action}
	if value != "" {
		args = append(args, value)
	}
	args = append(args, "--option", "keep-derivations", "true", "--option", "keep-outputs", keepOutputs)
	if err := runner.Command(ctx, "nix-collect-garbage", args...); err != nil {
		return fmt.Errorf("collect user Nix garbage: %w", err)
	}
	if err := runner.Command(ctx, "sudo", append([]string{"nix-collect-garbage"}, args...)...); err != nil {
		return fmt.Errorf("collect system Nix garbage: %w", err)
	}
	run.HoldSuccess(runner)
	if err := runner.Command(ctx, "sudo", "nix-store", "--optimise"); err != nil {
		return fmt.Errorf("optimise Nix store: %w", err)
	}
	return nil
}
