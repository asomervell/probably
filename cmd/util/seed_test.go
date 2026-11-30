package main

import (
	"strings"
	"testing"
)

func TestValidateDevSeed(t *testing.T) {
	strong := "explicit-test-password-123456789"
	for _, environment := range []string{"", "production", "staging", "Development"} {
		if err := validateDevSeed(environment, strong); err == nil {
			t.Fatalf("seeding allowed in environment %q", environment)
		}
	}
	for _, password := range []string{"", "short", strings.Repeat("x", 73), "op://Probably/Dev/DEV_SEED_PASSWORD", " " + strong} {
		if err := validateDevSeed("development", password); err == nil {
			t.Fatal("invalid development password accepted")
		}
	}
	if err := validateDevSeed("development", strong); err != nil {
		t.Fatalf("explicit development setup rejected: %v", err)
	}
}
